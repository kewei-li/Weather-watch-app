import Foundation

enum WeatherCondition: String, Codable, Sendable {
    case clear
    case partlyCloudy
    case cloudy
    case rain
    case heavyRain
    case snow
    case heavySnow
    case thunderstorm
    case fog
    case haze
    case windy
    case sleet

    var description: String {
        switch self {
        case .clear: return String(localized: "Clear")
        case .partlyCloudy: return String(localized: "Partly Cloudy")
        case .cloudy: return String(localized: "Cloudy")
        case .rain: return String(localized: "Rain")
        case .heavyRain: return String(localized: "Heavy Rain")
        case .snow: return String(localized: "Snow")
        case .heavySnow: return String(localized: "Heavy Snow")
        case .thunderstorm: return String(localized: "Thunderstorm")
        case .fog: return String(localized: "Fog")
        case .haze: return String(localized: "Haze")
        case .windy: return String(localized: "Windy")
        case .sleet: return String(localized: "Sleet")
        }
    }

    /// Daytime icon (sun-based where applicable). Use `nightSFSymbol` for
    /// night periods so no sun ever appears after dark.
    var sfSymbol: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .snow: return "cloud.snow.fill"
        case .heavySnow: return "cloud.snow.fill"
        case .thunderstorm: return "cloud.bolt.fill"
        case .fog: return "cloud.fog.fill"
        case .haze: return "sun.haze.fill"
        case .windy: return "wind"
        case .sleet: return "cloud.sleet.fill"
        }
    }

    /// Night icon: the sun-bearing conditions swap to moon-based SF Symbols so
    /// nothing shows a sun after dark; conditions with no celestial element
    /// (cloudy, heavy precip, fog, wind, sleet) keep their neutral icon.
    var nightSFSymbol: String {
        switch self {
        case .clear: return "moon.stars.fill"
        case .partlyCloudy: return "cloud.moon.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.moon.rain.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .snow: return "cloud.snow.fill"
        case .heavySnow: return "cloud.snow.fill"
        case .thunderstorm: return "cloud.moon.bolt.fill"
        case .fog: return "cloud.fog.fill"
        case .haze: return "moon.haze.fill"
        case .windy: return "wind"
        case .sleet: return "cloud.sleet.fill"
        }
    }

    var particleState: ParticleState {
        switch self {
        case .clear: return .clear
        case .partlyCloudy, .cloudy, .fog, .haze: return .cloudy
        case .rain, .heavyRain: return .rain
        case .snow, .heavySnow, .sleet: return .snow
        case .thunderstorm: return .thunderstorm
        case .windy: return .clear
        }
    }
}

enum ParticleState: String, Sendable {
    case clear
    case cloudy
    case rain
    case snow
    case thunderstorm
}

struct HourlyForecast: Identifiable, Sendable, Codable {
    let id: UUID
    let date: Date
    let temperatureCelsius: Double
    let feelsLikeCelsius: Double
    let condition: WeatherCondition
    let precipitationProbability: Double
    let precipitationAmountMM: Double
    let windSpeedMPS: Double
    let windDirection: Double
    let gustSpeedMPS: Double?
    let uvIndex: Int
    let humidity: Double
    let isSunrise: Bool
    let isSunset: Bool

    init(
        id: UUID = UUID(),
        date: Date,
        temperatureCelsius: Double,
        feelsLikeCelsius: Double,
        condition: WeatherCondition,
        precipitationProbability: Double = 0,
        precipitationAmountMM: Double = 0,
        windSpeedMPS: Double = 0,
        windDirection: Double = 0,
        gustSpeedMPS: Double? = nil,
        uvIndex: Int = 0,
        humidity: Double = 0,
        isSunrise: Bool = false,
        isSunset: Bool = false
    ) {
        self.id = id
        self.date = date
        self.temperatureCelsius = temperatureCelsius
        self.feelsLikeCelsius = feelsLikeCelsius
        self.condition = condition
        self.precipitationProbability = precipitationProbability
        self.precipitationAmountMM = precipitationAmountMM
        self.windSpeedMPS = windSpeedMPS
        self.windDirection = windDirection
        self.gustSpeedMPS = gustSpeedMPS
        self.uvIndex = uvIndex
        self.humidity = humidity
        self.isSunrise = isSunrise
        self.isSunset = isSunset
    }
}

struct DailyForecast: Identifiable, Sendable, Codable {
    let id: UUID
    let date: Date
    let highTemperatureCelsius: Double
    let lowTemperatureCelsius: Double
    let dayCondition: WeatherCondition
    let nightCondition: WeatherCondition
    let precipitationProbability: Double
    let dayPrecipProbability: Double
    let nightPrecipProbability: Double
    let dayWindSpeedMPS: Double
    let nightWindSpeedMPS: Double

    init(
        id: UUID = UUID(),
        date: Date,
        highTemperatureCelsius: Double,
        lowTemperatureCelsius: Double,
        dayCondition: WeatherCondition,
        nightCondition: WeatherCondition,
        precipitationProbability: Double = 0,
        dayPrecipProbability: Double = 0,
        nightPrecipProbability: Double = 0,
        dayWindSpeedMPS: Double = 0,
        nightWindSpeedMPS: Double = 0
    ) {
        self.id = id
        self.date = date
        self.highTemperatureCelsius = highTemperatureCelsius
        self.lowTemperatureCelsius = lowTemperatureCelsius
        self.dayCondition = dayCondition
        self.nightCondition = nightCondition
        self.precipitationProbability = precipitationProbability
        self.dayPrecipProbability = dayPrecipProbability
        self.nightPrecipProbability = nightPrecipProbability
        self.dayWindSpeedMPS = dayWindSpeedMPS
        self.nightWindSpeedMPS = nightWindSpeedMPS
    }
}

struct CurrentWeather: Sendable, Codable {
    let temperatureCelsius: Double
    let feelsLikeCelsius: Double
    let condition: WeatherCondition
    let highTemperatureCelsius: Double
    let lowTemperatureCelsius: Double
    let humidity: Double
    let windSpeedMPS: Double
    let windDirection: Double
    let uvIndex: Int
    let fetchedAt: Date
}

struct LocationWeather: Sendable, Codable {
    let locationId: UUID
    let current: CurrentWeather
    let hourly: [HourlyForecast]
    let daily: [DailyForecast]
}
