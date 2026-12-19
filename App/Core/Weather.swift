import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The weather and light where and when an outfit will be worn (Open-Meteo: free, no key, no account).
struct WeatherNote: Codable, Equatable {
    var place = ""
    /// The hour it is for.
    var time = Date()
    var tempC = 0.0
    var feelsC = 0.0
    var humidity = 0
    var rainChance = 0
    var code = 0
    var windKmh = 0.0
    var sunrise: Date?
    var sunset: Date?
    var zone = ""
    /// before sunrise, early morning light, daylight, midday sun, golden hour, after dark
    var light = ""

    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }
    var night: Bool { light == "after dark" || light == "before sunrise" }
    var condition: String { Weather.condition(code) }
    var symbol: String { Weather.symbol(code, night: night) }
    var temp: String { "\(Int(tempC.rounded()))°" }

    /// "21° · feels 23° · clear · 5% rain"
    var short: String {
        var parts = [temp]
        if abs(feelsC - tempC) >= 2 { parts.append("feels \(Int(feelsC.rounded()))°") }
        parts.append(condition.lowercased())
        if rainChance >= 20 { parts.append("\(rainChance)% rain") }
        return parts.joined(separator: " · ")
    }

    /// The light, said plainly: "After dark (sunset 6:02 PM)".
    var lightLine: String {
        guard !light.isEmpty else { return "" }
        var s = light.capitalizedFirst
        if let set = sunset, light == "after dark" || light == "golden hour" {
            s += " (sunset \(Clock.time(set, zone: timeZone)))"
        } else if let rise = sunrise, light == "before sunrise" || light == "early morning light" {
            s += " (sunrise \(Clock.time(rise, zone: timeZone)))"
        }
        return s
    }

    /// One paragraph for the stylist.
    var promptLine: String {
        var s = "Forecast for \(place.isEmpty ? "the area" : place) at \(Clock.long(time, zone: timeZone)): "
        s += "\(Int(tempC.rounded())) °C (feels like \(Int(feelsC.rounded())) °C), humidity \(humidity)%, \(condition.lowercased())"
        s += ", \(rainChance)% chance of rain, wind \(Int(windKmh.rounded())) km/h."
        if let rise = sunrise, let set = sunset {
            s += " Sunrise \(Clock.time(rise, zone: timeZone)), sunset \(Clock.time(set, zone: timeZone))."
        }
        if !light.isEmpty { s += " Light at that time: \(light)." }
        return s
    }
}

extension WeatherNote {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        place = c.v(.place, "")
        time = c.v(.time, Date())
        tempC = c.v(.tempC, 0.0)
        feelsC = c.v(.feelsC, 0.0)
        humidity = c.v(.humidity, 0)
        rainChance = c.v(.rainChance, 0)
        code = c.v(.code, 0)
        windKmh = c.v(.windKmh, 0.0)
        sunrise = c.v(.sunrise, nil as Date?)
        sunset = c.v(.sunset, nil as Date?)
        zone = c.v(.zone, "")
        light = c.v(.light, "")
    }
}

struct Place: Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var zone: String
}

struct Weather {
    var session: URLSession = .shared
    var geoBase = "https://geocoding-api.open-meteo.com"
    var base = "https://api.open-meteo.com"

    /// Where a city is. Only the city's name is sent (never anything about the owner).
    func locate(_ city: String) async -> Place? {
        let name = city.components(separatedBy: ",").first?.trimmed ?? ""
        guard !name.isEmpty, var c = URLComponents(string: geoBase + "/v1/search") else { return nil }
        c.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "count", value: "5"),
                        URLQueryItem(name: "language", value: "en"), URLQueryItem(name: "format", value: "json")]
        guard let url = c.url, let json = await get(url) else { return nil }
        let results = J.dicts(json["results"])
        // Prefer a place in India when the name is ambiguous (the app's owner lives there).
        guard let r = results.first(where: { J.str($0["country_code"]) == "IN" }) ?? results.first,
              let lat = J.num(r["latitude"]), let lon = J.num(r["longitude"]) else { return nil }
        return Place(name: J.str(r["name"]), latitude: lat, longitude: lon, zone: J.str(r["timezone"]))
    }

    /// The weather at a place and time, or nil when the time is beyond the forecast (16 days) or offline.
    func note(for place: Place, at when: Date) async -> WeatherNote? {
        guard var c = URLComponents(string: base + "/v1/forecast") else { return nil }
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", place.longitude)),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,relative_humidity_2m,precipitation_probability,weather_code,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "16"),
        ]
        guard let url = c.url, let json = await get(url) else { return nil }
        return Self.parse(json, at: when, place: place.name)
    }

    func note(city: String, at when: Date) async -> WeatherNote? {
        guard let p = await locate(city) else { return nil }
        return await note(for: p, at: when)
    }

    private func get(_ url: URL) async -> [String: Any]? {
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let got = try? await session.data(for: req),
              (got.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONSerialization.jsonObject(with: got.0)) as? [String: Any]
    }

    static func parse(_ json: [String: Any], at when: Date, place: String) -> WeatherNote? {
        let offset = J.int(json["utc_offset_seconds"]) ?? 0
        let zoneName = J.str(json["timezone"])
        let zone = TimeZone(identifier: zoneName) ?? TimeZone(secondsFromGMT: offset) ?? .current
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"

        let hourly = J.dict(json["hourly"])
        let times = (hourly["time"] as? [Any])?.map { J.str($0) } ?? []
        var best = -1
        var gap = Double.infinity
        for (i, s) in times.enumerated() {
            guard let d = f.date(from: s) else { continue }
            let g = abs(d.timeIntervalSince(when))
            if g < gap { gap = g; best = i }
        }
        guard best >= 0, gap <= 90 * 60 else { return nil }
        func value(_ key: String) -> Double? { (hourly[key] as? [Any])?[safe: best].flatMap { J.num($0) } }

        var note = WeatherNote()
        note.place = place
        note.time = f.date(from: times[best]) ?? when
        note.zone = zone.identifier
        note.tempC = value("temperature_2m") ?? 0
        note.feelsC = value("apparent_temperature") ?? note.tempC
        note.humidity = Int((value("relative_humidity_2m") ?? 0).rounded())
        note.rainChance = Int((value("precipitation_probability") ?? 0).rounded())
        note.code = Int((value("weather_code") ?? 0).rounded())
        note.windKmh = value("wind_speed_10m") ?? 0

        let daily = J.dict(json["daily"])
        let days = (daily["time"] as? [Any])?.map { J.str($0) } ?? []
        let day = String(times[best].prefix(10))
        if let d = days.firstIndex(of: day) {
            note.sunrise = ((daily["sunrise"] as? [Any])?[safe: d]).flatMap { f.date(from: J.str($0)) }
            note.sunset = ((daily["sunset"] as? [Any])?[safe: d]).flatMap { f.date(from: J.str($0)) }
        }
        note.light = light(at: when, sunrise: note.sunrise, sunset: note.sunset, zone: zone)
        return note
    }

    /// What the light is like at a time, from that day's sunrise and sunset.
    static func light(at t: Date, sunrise: Date?, sunset: Date?, zone: TimeZone = .current) -> String {
        guard let rise = sunrise, let set = sunset else { return "" }
        if t < rise { return "before sunrise" }
        if t >= set.addingTimeInterval(20 * 60) { return "after dark" }
        if t >= set.addingTimeInterval(-60 * 60) { return "golden hour" }
        if t < rise.addingTimeInterval(90 * 60) { return "early morning light" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let hour = cal.component(.hour, from: t)
        return (11..<15).contains(hour) ? "midday sun" : "daylight"
    }

    /// The light from the clock alone, when there is no forecast (a rough guess for India's latitudes).
    static func roughLight(at t: Date, zone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let h = Double(cal.component(.hour, from: t)) + Double(cal.component(.minute, from: t)) / 60
        switch h {
        case ..<6: return "before sunrise"
        case ..<7.5: return "early morning light"
        case 11..<15: return "midday sun"
        case 17..<18.3: return "golden hour"
        case 18.3...: return "after dark"
        default: return "daylight"
        }
    }

    /// WMO weather codes, as Open-Meteo gives them.
    static func condition(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mainly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing drizzle"
        case 61: return "Light rain"
        case 63: return "Rain"
        case 65: return "Heavy rain"
        case 66, 67: return "Freezing rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81: return "Rain showers"
        case 82: return "Heavy showers"
        case 85, 86: return "Snow showers"
        case 95: return "Thunderstorm"
        case 96, 99: return "Thunderstorm with hail"
        default: return "Fair"
        }
    }

    static func symbol(_ code: Int, night: Bool) -> String {
        switch code {
        case 0, 1: return night ? "moon.stars.fill" : "sun.max.fill"
        case 2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: return night ? "cloud.rain.fill" : "cloud.sun.rain.fill"
        case 65, 67, 82: return "cloud.heavyrain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return night ? "moon.fill" : "sun.max.fill"
        }
    }
}
