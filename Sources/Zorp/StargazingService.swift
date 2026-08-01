import AstronomyEngineC
import Foundation

struct StargazingNote: Equatable, Codable {
    let title: String
    let summary: String
    let eventTime: Date?
    let source: String
    let sourceURL: URL
    let cloudCoverPercent: Int?
    let precipitationChancePercent: Int?
    let visibilityKilometers: Double?

    var weatherSummary: String {
        guard let cloudCoverPercent else {
            return "Local cloud forecast unavailable."
        }

        let sky: String
        switch cloudCoverPercent {
        case ...25:
            sky = "mostly clear"
        case ...50:
            sky = "partly cloudy"
        case ...75:
            sky = "mostly cloudy"
        default:
            sky = "cloudy"
        }

        if let precipitationChancePercent,
           precipitationChancePercent >= 30 {
            return "\(cloudCoverPercent)% cloud cover (\(sky)); \(precipitationChancePercent)% precipitation chance."
        }
        return "\(cloudCoverPercent)% cloud cover (\(sky))."
    }
}

enum StargazingDataState: Equatable {
    case loading
    case live(Date)
    case cached(Date)
    case failed(String)

    var isLoading: Bool {
        self == .loading
    }
}

struct StargazingCacheEnvelope: Codable {
    let fetchedAt: Date
    let note: StargazingNote
}

struct StargazingCacheStore {
    private let fileManager: FileManager
    private let overrideURL: URL?

    init(
        fileManager: FileManager = .default,
        overrideURL: URL? = nil
    ) {
        self.fileManager = fileManager
        self.overrideURL = overrideURL
    }

    func load() -> StargazingCacheEnvelope? {
        guard let url = cacheURL(),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? Self.decoder.decode(
            StargazingCacheEnvelope.self,
            from: data
        )
    }

    func save(_ envelope: StargazingCacheEnvelope) {
        guard let url = cacheURL(),
              let data = try? Self.encoder.encode(envelope) else {
            return
        }
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }

    private func cacheURL() -> URL? {
        if let overrideURL {
            return overrideURL
        }
        guard let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }
        return applicationSupport
            .appendingPathComponent("Zorp", isDirectory: true)
            .appendingPathComponent("stargazing-v1.json")
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

struct StargazingService {
    static let martinsburgLatitude = 39.4562
    static let martinsburgLongitude = -77.9639
    static let martinsburgElevationMeters = 138.0

    var weatherService = NWSWeatherService()

    func fetchTonight(
        now: Date = Date(),
        calendar: Calendar = .current
    ) async throws -> StargazingNote {
        let window = Self.tonightWindow(now: now, calendar: calendar)
        async let weather = try? weatherService.fetch(
            latitude: Self.martinsburgLatitude,
            longitude: Self.martinsburgLongitude,
            window: window
        )

        let event = Self.bestAstronomicalEvent(
            now: now,
            window: window,
            calendar: calendar
        )
        let conditions = await weather

        return StargazingNote(
            title: event.title,
            summary: event.summary,
            eventTime: event.time,
            source: event.source,
            sourceURL: event.sourceURL,
            cloudCoverPercent: conditions?.cloudCoverPercent,
            precipitationChancePercent: conditions?.precipitationChancePercent,
            visibilityKilometers: conditions?.visibilityKilometers
        )
    }

    static func tonightWindow(
        now: Date,
        calendar: Calendar
    ) -> DateInterval {
        let startOfToday = calendar.startOfDay(for: now)
        let localHour = calendar.component(.hour, from: now)

        if localHour < 6 {
            return DateInterval(
                start: calendar.date(
                    byAdding: .hour,
                    value: -6,
                    to: startOfToday
                )!,
                end: calendar.date(
                    byAdding: .hour,
                    value: 6,
                    to: startOfToday
                )!
            )
        }

        return DateInterval(
            start: calendar.date(
                byAdding: .hour,
                value: 18,
                to: startOfToday
            )!,
            end: calendar.date(
                byAdding: .hour,
                value: 30,
                to: startOfToday
            )!
        )
    }

    static func bestAstronomicalEvent(
        now: Date,
        window: DateInterval,
        calendar: Calendar
    ) -> AstronomicalEvent {
        if let eclipse = nearbyEclipse(now: now) {
            return eclipse
        }
        if let meteor = nearbyMeteorShower(now: now, calendar: calendar) {
            return meteor
        }

        let samples = nightSamples(in: window)
        if let conjunction = bestConjunction(samples: samples) {
            return conjunction
        }
        if let planet = bestPlanet(samples: samples) {
            return planet
        }

        return moonEvent(at: window.start.addingTimeInterval(4 * 60 * 60))
    }

    private static func nightSamples(in window: DateInterval) -> [Date] {
        var dates: [Date] = []
        var date = window.start
        while date <= window.end {
            if let sun = bodyPosition(.sun, at: date),
               sun.altitude <= -6 {
                dates.append(date)
            }
            date = date.addingTimeInterval(30 * 60)
        }
        return dates
    }

    private static func bestConjunction(
        samples: [Date]
    ) -> AstronomicalEvent? {
        let bodies: [SkyBody] = [
            .moon, .mercury, .venus, .mars, .jupiter, .saturn
        ]
        var best: (
            first: SkyBody,
            second: SkyBody,
            time: Date,
            separation: Double,
            altitude: Double,
            azimuth: Double
        )?

        for time in samples {
            for firstIndex in bodies.indices {
                for secondIndex in bodies.indices
                    where secondIndex > firstIndex {
                    let first = bodies[firstIndex]
                    let second = bodies[secondIndex]
                    guard let firstPosition = bodyPosition(first, at: time),
                          let secondPosition = bodyPosition(second, at: time),
                          firstPosition.altitude >= 10,
                          secondPosition.altitude >= 10 else {
                        continue
                    }
                    let separation = ZorpAstronomyAngularSeparation(
                        first.rawValue,
                        second.rawValue,
                        time.timeIntervalSince1970
                    )
                    guard separation.isFinite, separation <= 5 else {
                        continue
                    }
                    if best == nil || separation < best!.separation {
                        best = (
                            first,
                            second,
                            time,
                            separation,
                            min(
                                firstPosition.altitude,
                                secondPosition.altitude
                            ),
                            (
                                firstPosition.azimuth
                                    + secondPosition.azimuth
                            ) / 2
                        )
                    }
                }
            }
        }

        guard let best else { return nil }
        let direction = compassDirection(best.azimuth)
        return AstronomicalEvent(
            title: "\(best.first.name) and \(best.second.name) appear close tonight",
            summary: "Look \(direction) around \(best.time.formatted(date: .omitted, time: .shortened)); they will be about \(String(format: "%.1f", best.separation))° apart and \(Int(best.altitude.rounded()))° above the horizon.",
            time: best.time,
            source: "Astronomy Engine",
            sourceURL: URL(
                string: "https://github.com/cosinekitty/astronomy"
            )!
        )
    }

    private static func bestPlanet(samples: [Date]) -> AstronomicalEvent? {
        let planets: [SkyBody] = [
            .mercury, .venus, .mars, .jupiter, .saturn
        ]
        var best: (
            body: SkyBody,
            time: Date,
            position: BodyObservation,
            score: Double
        )?

        for time in samples {
            for body in planets {
                guard let position = bodyPosition(body, at: time),
                      position.altitude >= 12,
                      position.magnitude <= body.nakedEyeMagnitudeLimit else {
                    continue
                }
                let score = -position.magnitude * 3
                    + min(position.altitude, 55) / 12
                if best == nil || score > best!.score {
                    best = (body, time, position, score)
                }
            }
        }

        guard let best else { return nil }
        let direction = compassDirection(best.position.azimuth)
        let altitude = Int(best.position.altitude.rounded())
        return AstronomicalEvent(
            title: "\(best.body.name) is Zorp’s pick tonight",
            summary: "Look \(direction) around \(best.time.formatted(date: .omitted, time: .shortened)); \(best.body.name) should be about \(altitude)° above the horizon and visible to the unaided eye.",
            time: best.time,
            source: "Astronomy Engine",
            sourceURL: URL(
                string: "https://github.com/cosinekitty/astronomy"
            )!
        )
    }

    private static func moonEvent(at time: Date) -> AstronomicalEvent {
        let fraction = bodyPosition(.moon, at: time)?
            .illuminatedFraction ?? 0
        let percent = Int((fraction * 100).rounded())
        let description: String
        if percent <= 15 {
            description = "The Moon is only \(percent)% illuminated, giving faint objects a darker backdrop."
        } else if percent >= 85 {
            description = "The Moon is \(percent)% illuminated and will brighten the sky, but it is an easy target with the unaided eye."
        } else {
            description = "The Moon is \(percent)% illuminated; binoculars can reveal detail along the shadow line."
        }
        return AstronomicalEvent(
            title: "Tonight’s Moon",
            summary: description,
            time: time,
            source: "Astronomy Engine",
            sourceURL: URL(
                string: "https://github.com/cosinekitty/astronomy"
            )!
        )
    }

    private static func nearbyEclipse(now: Date) -> AstronomicalEvent? {
        var solar = ZorpEclipseResult()
        let solarStatus = ZorpAstronomyNextLocalSolarEclipse(
            now.timeIntervalSince1970,
            martinsburgLatitude,
            martinsburgLongitude,
            martinsburgElevationMeters,
            &solar
        )
        if solarStatus == 0 {
            let date = Date(
                timeIntervalSince1970: solar.peak_unix_seconds
            )
            if date.timeIntervalSince(now) <= 14 * 24 * 60 * 60,
               solar.altitude > 0 {
                return AstronomicalEvent(
                    title: "\(eclipseName(solar.kind)) solar eclipse approaches",
                    summary: "From Martinsburg, the eclipse peaks \(date.formatted(date: .abbreviated, time: .shortened)) with about \(Int((solar.obscuration * 100).rounded()))% of the Sun’s disc obscured. Proper solar viewing protection is required.",
                    time: date,
                    source: "Astronomy Engine",
                    sourceURL: URL(
                        string: "https://github.com/cosinekitty/astronomy"
                    )!
                )
            }
        }

        var lunar = ZorpEclipseResult()
        let lunarStatus = ZorpAstronomyNextLunarEclipse(
            now.timeIntervalSince1970,
            martinsburgLatitude,
            martinsburgLongitude,
            martinsburgElevationMeters,
            &lunar
        )
        if lunarStatus == 0 {
            let date = Date(
                timeIntervalSince1970: lunar.peak_unix_seconds
            )
            if date.timeIntervalSince(now) <= 14 * 24 * 60 * 60,
               lunar.altitude > 0 {
                return AstronomicalEvent(
                    title: "\(eclipseName(lunar.kind)) lunar eclipse approaches",
                    summary: "It peaks over Martinsburg \(date.formatted(date: .abbreviated, time: .shortened)); the Moon should be \(Int(lunar.altitude.rounded()))° above the horizon.",
                    time: date,
                    source: "Astronomy Engine",
                    sourceURL: URL(
                        string: "https://github.com/cosinekitty/astronomy"
                    )!
                )
            }
        }
        return nil
    }

    private static func nearbyMeteorShower(
        now: Date,
        calendar: Calendar
    ) -> AstronomicalEvent? {
        let year = calendar.component(.year, from: now)
        guard year == 2026 else { return nil }

        return meteorShowers2026
            .compactMap { shower -> (MeteorShower, Date, TimeInterval)? in
                guard let peak = calendar.date(
                    from: DateComponents(
                        year: year,
                        month: shower.month,
                        day: shower.day,
                        hour: 23
                    )
                ) else {
                    return nil
                }
                let distance = abs(peak.timeIntervalSince(now))
                guard distance <= 4 * 24 * 60 * 60 else {
                    return nil
                }
                return (shower, peak, distance)
            }
            .min { $0.2 < $1.2 }
            .map { shower, peak, _ in
                AstronomicalEvent(
                    title: "\(shower.name) meteor shower",
                    summary: "The 2026 peak is near \(peak.formatted(date: .abbreviated, time: .omitted)). From a dark location, the ideal rate is about \(shower.zhr) meteors per hour; actual Martinsburg counts depend on clouds, moonlight, and light pollution.",
                    time: peak,
                    source: "International Meteor Organization",
                    sourceURL: URL(
                        string: "https://imo.net/files/meteor-shower/cal2026.pdf"
                    )!
                )
            }
    }

    private static func bodyPosition(
        _ body: SkyBody,
        at time: Date
    ) -> BodyObservation? {
        var raw = ZorpBodyPosition()
        let status = ZorpAstronomyBodyPosition(
            body.rawValue,
            time.timeIntervalSince1970,
            martinsburgLatitude,
            martinsburgLongitude,
            martinsburgElevationMeters,
            &raw
        )
        guard status == 0 else { return nil }
        return BodyObservation(
            altitude: raw.altitude,
            azimuth: raw.azimuth,
            magnitude: raw.magnitude,
            illuminatedFraction: raw.illuminated_fraction
        )
    }

    private static func compassDirection(_ azimuth: Double) -> String {
        let directions = [
            "north", "northeast", "east", "southeast",
            "south", "southwest", "west", "northwest"
        ]
        let normalized = (azimuth.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        let index = Int((normalized + 22.5) / 45) % directions.count
        return directions[index]
    }

    private static func eclipseName(_ rawKind: Int32) -> String {
        switch rawKind {
        case 2:
            return "Partial"
        case 3:
            return "Annular"
        case 4:
            return "Total"
        default:
            return "Penumbral"
        }
    }

    private static let meteorShowers2026: [MeteorShower] = [
        .init(name: "Quadrantids", month: 1, day: 3, zhr: 80),
        .init(name: "Lyrids", month: 4, day: 22, zhr: 18),
        .init(name: "Eta Aquariids", month: 5, day: 6, zhr: 50),
        .init(name: "Southern Delta Aquariids", month: 7, day: 31, zhr: 25),
        .init(name: "Perseids", month: 8, day: 12, zhr: 100),
        .init(name: "Orionids", month: 10, day: 21, zhr: 20),
        .init(name: "Leonids", month: 11, day: 17, zhr: 15),
        .init(name: "Geminids", month: 12, day: 14, zhr: 120),
        .init(name: "Ursids", month: 12, day: 22, zhr: 10)
    ]
}

struct AstronomicalEvent: Equatable {
    let title: String
    let summary: String
    let time: Date?
    let source: String
    let sourceURL: URL
}

private struct BodyObservation {
    let altitude: Double
    let azimuth: Double
    let magnitude: Double
    let illuminatedFraction: Double
}

private enum SkyBody: Int32, CaseIterable {
    case mercury = 0
    case venus = 1
    case mars = 2
    case jupiter = 3
    case saturn = 4
    case moon = 5
    case sun = 6

    var name: String {
        switch self {
        case .mercury: return "Mercury"
        case .venus: return "Venus"
        case .mars: return "Mars"
        case .jupiter: return "Jupiter"
        case .saturn: return "Saturn"
        case .moon: return "the Moon"
        case .sun: return "the Sun"
        }
    }

    var nakedEyeMagnitudeLimit: Double {
        switch self {
        case .mercury, .mars, .saturn:
            return 1.5
        case .venus:
            return -2.5
        case .jupiter:
            return 0
        default:
            return 6
        }
    }
}

private struct MeteorShower {
    let name: String
    let month: Int
    let day: Int
    let zhr: Int
}

struct NightWeather: Equatable {
    let cloudCoverPercent: Int?
    let precipitationChancePercent: Int?
    let visibilityKilometers: Double?
}

struct NWSWeatherService {
    var session: URLSession = .shared

    func fetch(
        latitude: Double,
        longitude: Double,
        window: DateInterval
    ) async throws -> NightWeather {
        let pointURL = URL(
            string: "https://api.weather.gov/points/\(latitude),\(longitude)"
        )!
        let pointData = try await request(pointURL)
        let point = try JSONDecoder().decode(
            NWSPointResponse.self,
            from: pointData
        )
        guard let gridURL = URL(
            string: point.properties.forecastGridData
        ) else {
            throw StargazingError.invalidWeatherResponse
        }

        let gridData = try await request(gridURL)
        return try Self.decodeWeather(
            data: gridData,
            window: window
        )
    }

    static func decodeWeather(
        data: Data,
        window: DateInterval
    ) throws -> NightWeather {
        let response = try JSONDecoder().decode(
            NWSGridResponse.self,
            from: data
        )
        return NightWeather(
            cloudCoverPercent: average(
                response.properties.skyCover?.values,
                window: window
            ),
            precipitationChancePercent: average(
                response.properties.probabilityOfPrecipitation?.values,
                window: window
            ),
            visibilityKilometers: averageDouble(
                response.properties.visibility?.values,
                window: window
            ).map { $0 / 1_000 }
        )
    }

    private func request(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(
            "Zorp/0.8 (personal Martinsburg skywatching companion)",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("application/geo+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              200..<300 ~= http.statusCode else {
            throw StargazingError.invalidWeatherResponse
        }
        return data
    }

    private static func average(
        _ values: [NWSGridValue]?,
        window: DateInterval
    ) -> Int? {
        averageDouble(values, window: window).map {
            Int($0.rounded())
        }
    }

    private static func averageDouble(
        _ values: [NWSGridValue]?,
        window: DateInterval
    ) -> Double? {
        let matching = values?
            .compactMap { value -> Double? in
                guard let number = value.value,
                      let interval = parseInterval(value.validTime),
                      interval.intersects(window) else {
                    return nil
                }
                return number
            } ?? []
        guard !matching.isEmpty else { return nil }
        return matching.reduce(0, +) / Double(matching.count)
    }

    private static func parseInterval(_ value: String) -> DateInterval? {
        let parts = value.split(separator: "/", maxSplits: 1)
        guard parts.count == 2,
              let start = ISO8601DateFormatter.flexible.date(
                from: String(parts[0])
              ) ?? ISO8601DateFormatter.flexibleFractional.date(
                from: String(parts[0])
              ),
              let duration = parseDuration(String(parts[1])) else {
            return nil
        }
        return DateInterval(
            start: start,
            duration: duration
        )
    }

    private static func parseDuration(_ value: String) -> TimeInterval? {
        let pattern = #"^PT(?:(\d+)H)?(?:(\d+)M)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: value,
                range: NSRange(value.startIndex..., in: value)
              ) else {
            return nil
        }

        func number(at index: Int) -> Double {
            let range = match.range(at: index)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: value) else {
                return 0
            }
            return Double(value[swiftRange]) ?? 0
        }
        return number(at: 1) * 3_600 + number(at: 2) * 60
    }
}

enum StargazingError: LocalizedError {
    case invalidWeatherResponse

    var errorDescription: String? {
        "The local sky forecast is temporarily unavailable."
    }
}

private struct NWSPointResponse: Decodable {
    struct Properties: Decodable {
        let forecastGridData: String
    }
    let properties: Properties
}

private struct NWSGridResponse: Decodable {
    struct Properties: Decodable {
        let skyCover: NWSGridSeries?
        let probabilityOfPrecipitation: NWSGridSeries?
        let visibility: NWSGridSeries?
    }
    let properties: Properties
}

private struct NWSGridSeries: Decodable {
    let values: [NWSGridValue]
}

private struct NWSGridValue: Decodable {
    let validTime: String
    let value: Double?
}

private extension ISO8601DateFormatter {
    static let flexible: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static let flexibleFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]
        return formatter
    }()
}
