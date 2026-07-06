import CoreLocation
import SwiftUI

struct AddLocationView: View {
    let onAdd: (SavedLocation) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false

    struct SearchResult: Identifiable {
        let id = UUID()
        let name: String
        let subtitle: String
        let latitude: Double
        let longitude: Double
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                TextField("Search city", text: $searchText)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, Spacing.pageLeading)
                    .accessibilityLabel(String(localized: "Search for a city"))

                if isSearching {
                    ProgressView()
                        .padding(.leading, Spacing.pageLeading)
                } else if searchResults.isEmpty && !searchText.isEmpty {
                    Text("No results")
                        .typeScale(.caption)
                        .foregroundStyle(Palette.textTertiary)
                        .padding(.leading, Spacing.pageLeading)
                } else {
                    List(searchResults) { result in
                        Button {
                            Task {
                                let location = SavedLocation(
                                    name: result.name,
                                    latitude: result.latitude,
                                    longitude: result.longitude
                                )
                                await onAdd(location)
                                dismiss()
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                    .typeScale(.body)
                                    .foregroundStyle(Palette.textPrimary)
                                Text(result.subtitle)
                                    .typeScale(.micro)
                                    .foregroundStyle(Palette.textTertiary)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Add Location")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onChange(of: searchText) {
            Task {
                await performSearch()
            }
        }
    }

    private func performSearch() async {
        guard searchText.count >= 2 else {
            searchResults = []
            return
        }

        isSearching = true
        defer { isSearching = false }

        let geocoder = CLGeocoder()
        do {
            let placemarks = try await geocoder.geocodeAddressString(searchText)
            searchResults = placemarks.compactMap { placemark in
                guard let location = placemark.location else { return nil }
                let name = placemark.locality ?? placemark.name ?? searchText
                let subtitle = [placemark.administrativeArea, placemark.country]
                    .compactMap { $0 }
                    .joined(separator: ", ")
                return SearchResult(
                    name: name,
                    subtitle: subtitle,
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                )
            }
        } catch {
            searchResults = []
        }
    }
}
