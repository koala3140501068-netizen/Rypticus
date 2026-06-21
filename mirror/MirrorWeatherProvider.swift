import CoreLocation
import Foundation

#if canImport(WeatherKit)
import WeatherKit
#endif

struct MirrorWeatherSnapshot {
    let temperatureText: String
    let symbolName: String

    static let placeholder = MirrorWeatherSnapshot(
        temperatureText: "--°",
        symbolName: "cloud.sun"
    )
}

@MainActor
final class MirrorWeatherProvider: NSObject, CLLocationManagerDelegate {
    private let locationManager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    func currentSnapshot() async -> MirrorWeatherSnapshot {
        do {
            let location = try await requestLocation()
            return try await fetchWeather(for: location)
        } catch {
            print("获取天气失败：\(error)")
            return .placeholder
        }
    }

    private func requestLocation() async throws -> CLLocation {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .restricted, .denied:
            throw CLError(.denied)
        case .authorizedAlways, .authorizedWhenInUse:
            break
        @unknown default:
            break
        }

        if let location = locationManager.location,
           abs(location.timestamp.timeIntervalSinceNow) < 60 * 20 {
            return location
        }

        return try await withCheckedThrowingContinuation { continuation in
            locationContinuation = continuation
            locationManager.requestLocation()
        }
    }

    private func fetchWeather(for location: CLLocation) async throws -> MirrorWeatherSnapshot {
        #if canImport(WeatherKit)
        do {
            let weather = try await WeatherService.shared.weather(for: location)
            let celsius = weather.currentWeather.temperature.converted(to: .celsius).value.rounded()

            return MirrorWeatherSnapshot(
                temperatureText: "\(Int(celsius))°",
                symbolName: weather.currentWeather.symbolName
            )
        } catch {
            print("WeatherKit 不可用，改用公开天气源：\(error)")
            return try await fetchOpenMeteoWeather(for: location)
        }
        #else
        return try await fetchOpenMeteoWeather(for: location)
        #endif
    }

    private func fetchOpenMeteoWeather(for location: CLLocation) async throws -> MirrorWeatherSnapshot {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(location.coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(location.coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "timezone", value: "auto")
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        let celsius = decoded.current.temperature2m.rounded()

        return MirrorWeatherSnapshot(
            temperatureText: "\(Int(celsius))°",
            symbolName: Self.symbolName(for: decoded.current.weatherCode, isDay: decoded.current.isDay == 1)
        )
    }

    private static func symbolName(for code: Int, isDay: Bool) -> String {
        switch code {
        case 0:
            return isDay ? "sun.max" : "moon.stars"
        case 1, 2:
            return isDay ? "cloud.sun" : "cloud.moon"
        case 3:
            return "cloud"
        case 45, 48:
            return "cloud.fog"
        case 51, 53, 55, 56, 57:
            return "cloud.drizzle"
        case 61, 63, 65, 66, 67, 80, 81, 82:
            return "cloud.rain"
        case 71, 73, 75, 77, 85, 86:
            return "cloud.snow"
        case 95, 96, 99:
            return "cloud.bolt.rain"
        default:
            return isDay ? "cloud.sun" : "cloud.moon"
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        locationContinuation?.resume(returning: location)
        locationContinuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationContinuation?.resume(throwing: error)
        locationContinuation = nil
    }
}

private struct OpenMeteoResponse: Decodable {
    let current: Current

    struct Current: Decodable {
        let temperature2m: Double
        let weatherCode: Int
        let isDay: Int

        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case isDay = "is_day"
        }
    }
}
