import SwiftData
import SwiftUI

struct LocationsPage: View {
    @Binding var locations: [SavedLocation]
    @Binding var selectedIndex: Int
    let onRefresh: () async -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(SyncCoordinator.self) private var syncCoordinator
    @State private var showAddLocation = false
    /// Scales the current-location marker with Dynamic Type instead of pinning
    /// it to a fixed 11 pt (M3): base 11 pt, tracking the `.caption` text style.
    @ScaledMetric(relativeTo: .caption) private var currentLocationIconSize: CGFloat = 11

    private let locationStore = LocationStore()

    var body: some View {
        List {
            ForEach(locations) { location in
                locationRow(location)
            }
            .onDelete(perform: deleteLocations)

            addButton
        }
        .listStyle(.plain)
        .navigationTitle("Locations")
        .sheet(isPresented: $showAddLocation) {
            AddLocationView { newLocation in
                do {
                    try locationStore.addLocation(newLocation, context: modelContext)
                    await onRefresh()
                    syncCoordinator.notifyLocalChange(context: modelContext)
                } catch {
                    // Location limit reached — handled in UI
                }
            }
        }
    }

    private func locationRow(_ location: SavedLocation) -> some View {
        Button {
            if let index = locations.firstIndex(where: { $0.id == location.id }) {
                selectedIndex = index
            }
        } label: {
            HStack(spacing: Spacing.sm) {
                if location.isCurrentLocation {
                    Image(systemName: "location.fill")
                        .font(.system(size: currentLocationIconSize))
                        .foregroundStyle(Palette.textTertiary)
                }

                Text(location.displayName)
                    .typeScale(.body)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityLabel(location.isCurrentLocation
            ? String(localized: "\(location.displayName), current location")
            : location.displayName)
        .accessibilityAddTraits(locations.firstIndex(where: { $0.id == location.id }) == selectedIndex ? .isSelected : [])
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !location.isCurrentLocation {
                Button(role: .destructive) {
                    deleteLocation(location)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .accessibilityAction(named: String(localized: "Delete")) {
            if !location.isCurrentLocation {
                deleteLocation(location)
            }
        }
    }

    @ViewBuilder
    private var addButton: some View {
        let canAdd = locationStore.canAddLocation(context: modelContext)
        Button {
            showAddLocation = true
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "plus.circle")
                    .foregroundStyle(canAdd ? Palette.textPrimary : Palette.textTertiary)
                Text("Add Location")
                    .typeScale(.body)
                    .foregroundStyle(canAdd ? Palette.textPrimary : Palette.textTertiary)
            }
        }
        .disabled(!canAdd)
        .accessibilityLabel(canAdd
            ? String(localized: "Add location")
            : String(localized: "Add location, free version supports up to \(Entitlements.maxFreeLocations) locations"))

        if !canAdd {
            Text("Free version: \(Entitlements.maxFreeLocations) locations max")
                .typeScale(.micro)
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func deleteLocations(at offsets: IndexSet) {
        let previouslySelectedID = locations.indices.contains(selectedIndex) ? locations[selectedIndex].id : nil
        for index in offsets {
            let location = locations[index]
            if !location.isCurrentLocation {
                locationStore.deleteLocation(location, context: modelContext)
            }
        }
        let removable = IndexSet(offsets.filter { !locations[$0].isCurrentLocation })
        locations.remove(atOffsets: removable)
        reconcileSelectedIndex(previouslySelectedID: previouslySelectedID)
        syncCoordinator.notifyLocalChange(context: modelContext)
    }

    private func deleteLocation(_ location: SavedLocation) {
        let previouslySelectedID = locations.indices.contains(selectedIndex) ? locations[selectedIndex].id : nil
        locationStore.deleteLocation(location, context: modelContext)
        locations.removeAll { $0.id == location.id }
        reconcileSelectedIndex(previouslySelectedID: previouslySelectedID)
        syncCoordinator.notifyLocalChange(context: modelContext)
    }

    /// Deletion shrinks `locations` (a binding shared with ContentView) but
    /// never touched `selectedIndex` on its own — an index pointing at or
    /// past the removed rows would either go out of bounds (currentLocation
    /// resolves to nil, wrongly showing the empty state with locations still
    /// present) or silently land on the wrong city. Re-anchor on the city the
    /// user was actually viewing when it survives, otherwise clamp into range.
    private func reconcileSelectedIndex(previouslySelectedID: UUID?) {
        guard !locations.isEmpty else {
            selectedIndex = 0
            return
        }
        if let id = previouslySelectedID, let newIndex = locations.firstIndex(where: { $0.id == id }) {
            selectedIndex = newIndex
        } else {
            selectedIndex = min(selectedIndex, locations.count - 1)
        }
    }
}
