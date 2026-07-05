#if DEBUG
import Foundation
import SwiftData

enum SampleData {
    static func seed(context: ModelContext) {
        let cities: [(String, Double, Double)] = [
            ("San Francisco", 37.7749, -122.4194),
            ("New York", 40.7128, -74.0060),
            ("Seattle", 47.6062, -122.3321),
        ]

        for (index, city) in cities.enumerated() {
            let location = SavedLocation(
                name: city.0,
                latitude: city.1,
                longitude: city.2,
                sortOrder: index
            )
            context.insert(location)
        }
        try? context.save()
    }
}
#endif
