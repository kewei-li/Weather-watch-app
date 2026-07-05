import SwiftData
import SwiftUI

struct LocationsPage: View {
    @Binding var locations: [SavedLocation]
    @Binding var selectedIndex: Int
    let onRefresh: () async -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var showAddLocation = false

    private let locationStore = LocationStore()

    var body: some View {
        NavigationStack {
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
                    } catch {
                        // Location limit reached — handled in UI
                    }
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
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                }

                Text(location.displayName)
                    .typeScale(.body)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityLabel("\(location.displayName)\(location.isCurrentLocation ? ", current location" : "")")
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
        .accessibilityAction(named: "Delete") {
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
        .accessibilityLabel(canAdd ? "Add location" : "Add location, free version supports up to \(Entitlements.maxFreeLocations) locations")

        if !canAdd {
            Text("Free version: \(Entitlements.maxFreeLocations) locations max")
                .typeScale(.micro)
                .foregroundStyle(Palette.textTertiary)
        }
    }

    private func deleteLocations(at offsets: IndexSet) {
        for index in offsets {
            let location = locations[index]
            if !location.isCurrentLocation {
                locationStore.deleteLocation(location, context: modelContext)
            }
        }
        let removable = IndexSet(offsets.filter { !locations[$0].isCurrentLocation })
        locations.remove(atOffsets: removable)
    }

    private func deleteLocation(_ location: SavedLocation) {
        locationStore.deleteLocation(location, context: modelContext)
        locations.removeAll { $0.id == location.id }
    }
}
