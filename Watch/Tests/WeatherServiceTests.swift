import Foundation
import Testing
@testable import Watch

@Suite("WeatherService cache")
struct WeatherServiceTests {
    private func makeDescriptor() -> LocationDescriptor {
        LocationDescriptor(id: UUID(), latitude: 37.77, longitude: -122.42)
    }

    @Test("LocationWeather survives a Codable round-trip losslessly")
    func codableRoundTrip() throws {
        let original = WeatherService.mockWeather(for: makeDescriptor())
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(LocationWeather.self, from: data)

        #expect(decoded.locationId == original.locationId)
        #expect(decoded.hourly.count == original.hourly.count)
        #expect(decoded.daily.count == original.daily.count)
        #expect(decoded.current.temperatureCelsius == original.current.temperatureCelsius)
        #expect(decoded.current.condition == original.current.condition)
        #expect(decoded.hourly.first?.date == original.hourly.first?.date)
    }

    @Test("cachedWeather returns nil before any fetch, then the fetched snapshot")
    func cachedWeatherLifecycle() async throws {
        let service = WeatherService()
        let desc = makeDescriptor()

        // Nothing fetched or persisted for this fresh UUID yet.
        let before = await service.cachedWeather(for: desc)
        #expect(before == nil)

        let fetched = try await service.fetchWeather(for: desc)
        let after = await service.cachedWeather(for: desc)
        #expect(after != nil)
        #expect(after?.locationId == fetched.locationId)
        #expect(after?.current.temperatureCelsius == fetched.current.temperatureCelsius)
    }
}
