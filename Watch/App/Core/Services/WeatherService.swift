import Foundation

struct LocationDescriptor: Sendable {
    let id: UUID
    let latitude: Double
    let longitude: Double
}

extension SavedLocation {
    var descriptor: LocationDescriptor {
        LocationDescriptor(id: id, latitude: latitude, longitude: longitude)
    }
}

protocol WeatherServiceProtocol: Sendable {
    func fetchWeather(for location: LocationDescriptor) async throws -> LocationWeather
    func fetchHourlyForecast(for location: LocationDescriptor, hours: Int) async throws -> [HourlyForecast]
    func fetchDailyForecast(for location: LocationDescriptor) async throws -> [DailyForecast]
    /// Last-known weather for a location without a network round-trip: the
    /// in-memory cache, else the on-disk snapshot from a previous launch.
    /// Used to render cached-first on cold start instead of a bare spinner
    /// (PRD §7.2 "先展示缓存后刷新"). `nil` if nothing has ever been fetched.
    func cachedWeather(for location: LocationDescriptor) async -> LocationWeather?
}

actor WeatherService: WeatherServiceProtocol {
    private var cache: [UUID: (weather: LocationWeather, fetchedAt: Date)] = [:]
    private let cacheDuration: TimeInterval = 600

    /// Directory for cross-launch weather snapshots (one JSON file per
    /// location). In Caches so the system can evict it under pressure.
    private let diskCacheURL: URL? = {
        let fm = FileManager.default
        guard let base = try? fm.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ) else { return nil }
        let dir = base.appendingPathComponent("WeatherCache", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    func fetchWeather(for location: LocationDescriptor) async throws -> LocationWeather {
        if let cached = cache[location.id],
           Date().timeIntervalSince(cached.fetchedAt) < cacheDuration {
            return cached.weather
        }

        let weather = try await performFetch(for: location)
        cache[location.id] = (weather, Date())
        persist(weather)
        return weather
    }

    func cachedWeather(for location: LocationDescriptor) -> LocationWeather? {
        if let cached = cache[location.id] {
            return cached.weather
        }
        guard let url = fileURL(for: location.id),
              let data = try? Data(contentsOf: url),
              let weather = try? JSONDecoder().decode(LocationWeather.self, from: data) else {
            return nil
        }
        cache[location.id] = (weather, weather.current.fetchedAt)
        return weather
    }

    private func fileURL(for id: UUID) -> URL? {
        diskCacheURL?.appendingPathComponent("\(id.uuidString).json")
    }

    private func persist(_ weather: LocationWeather) {
        guard let url = fileURL(for: weather.locationId),
              let data = try? JSONEncoder().encode(weather) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func fetchHourlyForecast(for location: LocationDescriptor, hours: Int) async throws -> [HourlyForecast] {
        let weather = try await fetchWeather(for: location)
        return Array(weather.hourly.prefix(hours))
    }

    func fetchDailyForecast(for location: LocationDescriptor) async throws -> [DailyForecast] {
        let weather = try await fetchWeather(for: location)
        return weather.daily
    }

    private func performFetch(for location: LocationDescriptor) async throws -> LocationWeather {
        return Self.mockWeather(for: location)
    }

    static func mockWeather(for location: LocationDescriptor) -> LocationWeather {
        let now = Date()
        let calendar = Calendar.current

        let conditions: [WeatherCondition] = [
            .clear, .partlyCloudy, .cloudy, .rain, .clear, .partlyCloudy,
            .clear, .cloudy, .rain, .partlyCloudy, .clear, .clear,
        ]

        let hourly = (0..<48).map { hour in
            let date = calendar.date(byAdding: .hour, value: hour, to: now) ?? now
            let hourOfDay = calendar.component(.hour, from: date)
            let baseTemp = 22.0 + 8.0 * sin(Double(hourOfDay - 6) * .pi / 12)
            let condition = conditions[hour % conditions.count]
            let precipProb = condition == .rain ? 0.7 : (condition == .cloudy ? 0.3 : 0.05)

            return HourlyForecast(
                date: date,
                temperatureCelsius: baseTemp + Double.random(in: -2...2),
                feelsLikeCelsius: baseTemp + Double.random(in: -3...1),
                condition: condition,
                precipitationProbability: precipProb,
                precipitationAmountMM: precipProb > 0.5 ? Double.random(in: 0.5...5.0) : 0,
                windSpeedMPS: Double.random(in: 1...8),
                windDirection: Double.random(in: 0...360),
                gustSpeedMPS: Double.random(in: 5...15),
                uvIndex: max(0, min(11, hourOfDay > 6 && hourOfDay < 18 ? hourOfDay - 6 : 0)),
                humidity: Double.random(in: 0.3...0.9),
                isSunrise: hourOfDay == 6 && hour < 24,
                isSunset: hourOfDay == 20 && hour < 24
            )
        }

        let daily = (0..<7).map { day in
            let date = calendar.date(byAdding: .day, value: day, to: now) ?? now
            let baseHigh = 28.0 + Double.random(in: -5...5)
            let baseLow = baseHigh - Double.random(in: 8...14)
            let dayCondition = conditions[(day * 2) % conditions.count]
            let nightCondition = conditions[(day * 2 + 1) % conditions.count]

            return DailyForecast(
                date: date,
                highTemperatureCelsius: baseHigh,
                lowTemperatureCelsius: baseLow,
                dayCondition: dayCondition,
                nightCondition: nightCondition,
                precipitationProbability: max(
                    dayCondition == .rain ? 0.7 : 0.1,
                    nightCondition == .rain ? 0.6 : 0.05
                ),
                dayPrecipProbability: dayCondition == .rain ? 0.7 : 0.1,
                nightPrecipProbability: nightCondition == .rain ? 0.6 : 0.05,
                dayWindSpeedMPS: Double.random(in: 2...10),
                nightWindSpeedMPS: Double.random(in: 1...6)
            )
        }

        let current = CurrentWeather(
            temperatureCelsius: hourly[0].temperatureCelsius,
            feelsLikeCelsius: hourly[0].feelsLikeCelsius,
            condition: hourly[0].condition,
            highTemperatureCelsius: daily[0].highTemperatureCelsius,
            lowTemperatureCelsius: daily[0].lowTemperatureCelsius,
            humidity: hourly[0].humidity,
            windSpeedMPS: hourly[0].windSpeedMPS,
            windDirection: hourly[0].windDirection,
            uvIndex: hourly[0].uvIndex,
            fetchedAt: now
        )

        return LocationWeather(
            locationId: location.id,
            current: current,
            hourly: hourly,
            daily: daily
        )
    }
}
