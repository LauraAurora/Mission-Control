import Foundation

enum LaunchDataState: Equatable {
    case loading
    case live(Date)
    case cached(Date)
    case failed(String)

    var isLoading: Bool {
        self == .loading
    }

    var shortLabel: String {
        switch self {
        case .loading:
            return "CONTACTING ORBIT"
        case .live:
            return "LIVE DATA"
        case .cached:
            return "CACHED DATA"
        case .failed:
            return "FEED OFFLINE"
        }
    }
}

struct LaunchCacheEnvelope: Codable {
    let fetchedAt: Date
    let missions: [Mission]
}

struct LaunchCacheStore {
    private let fileManager: FileManager
    private let overrideURL: URL?

    init(
        fileManager: FileManager = .default,
        overrideURL: URL? = nil
    ) {
        self.fileManager = fileManager
        self.overrideURL = overrideURL
    }

    func load() -> LaunchCacheEnvelope? {
        guard let url = cacheURL(),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? Self.decoder.decode(LaunchCacheEnvelope.self, from: data)
    }

    func save(_ envelope: LaunchCacheEnvelope) {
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
            .appendingPathComponent("launches-v1.json")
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

struct LaunchLibraryService {
    static let endpoint = URL(
        string: "https://ll.thespacedevs.com/2.3.0/launches/upcoming/"
    )!

    var session: URLSession = .shared

    func fetchToday(
        now: Date = Date(),
        calendar: Calendar = .current
    ) async throws -> [Mission] {
        var components = URLComponents(
            url: Self.endpoint,
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "ordering", value: "net"),
            URLQueryItem(name: "mode", value: "normal"),
            URLQueryItem(name: "format", value: "json")
        ]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue(
            "Zorp/0.8 (personal macOS desktop companion)",
            forHTTPHeaderField: "User-Agent"
        )

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              200..<300 ~= httpResponse.statusCode else {
            throw LaunchDataError.invalidResponse
        }

        return try Self.decodeToday(
            data: data,
            now: now,
            calendar: calendar
        )
    }

    static func decodeToday(
        data: Data,
        now: Date,
        calendar: Calendar
    ) throws -> [Mission] {
        let response = try JSONDecoder().decode(
            LaunchLibraryResponse.self,
            from: data
        )

        return response.results
            .compactMap { launch -> Mission? in
                guard let time = parseISO8601(launch.net),
                      calendar.isDate(time, inSameDayAs: now) else {
                    return nil
                }
                return launch.missionModel(time: time)
            }
            .sorted { $0.time < $1.time }
    }

    private static func parseISO8601(_ value: String) -> Date? {
        if let date = ISO8601DateFormatter.fractional.date(from: value) {
            return date
        }
        return ISO8601DateFormatter.standard.date(from: value)
    }
}

enum LaunchDataError: LocalizedError {
    case invalidResponse

    var errorDescription: String? {
        "Launch Library returned an unexpected response."
    }
}

enum ProviderLogoCatalog {
    private static let assetNames: [String: String] = [
        "blue origin": "BlueOrigin.png",
        "blue origin llc": "BlueOrigin.png",
        "blue origin, llc": "BlueOrigin.png",
        "boeing": "Boeing.png",
        "boeing defense, space & security": "Boeing.png",
        "china aerospace science and technology corporation": "CASC.png",
        "casc": "CASC.png",
        "nasa": "NASA.png",
        "national aeronautics and space administration": "NASA.png",
        "spacex": "SpaceX.png",
        "space exploration technologies corporation": "SpaceX.png",
        "the boeing company": "Boeing.png"
    ]

    static func assetName(for provider: String) -> String? {
        assetNames[
            provider
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
        ]
    }
}

private struct LaunchLibraryResponse: Decodable {
    let results: [LaunchLibraryLaunch]
}

private struct LaunchLibraryLaunch: Decodable {
    struct Status: Decodable {
        let name: String
        let abbrev: String?
    }

    struct Provider: Decodable {
        let name: String
    }

    struct Rocket: Decodable {
        struct Configuration: Decodable {
            let name: String
            let fullName: String?

            enum CodingKeys: String, CodingKey {
                case name
                case fullName = "full_name"
            }
        }
        let configuration: Configuration
    }

    struct APIMission: Decodable {
        let name: String
        let description: String?
    }

    struct Pad: Decodable {
        struct Location: Decodable {
            let name: String
        }
        let name: String
        let location: Location?
    }

    let id: String
    let name: String
    let net: String
    let status: Status
    let probability: Int?
    let weatherConcerns: String?
    let launchServiceProvider: Provider
    let rocket: Rocket
    let mission: APIMission?
    let pad: Pad?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case net
        case status
        case probability
        case weatherConcerns = "weather_concerns"
        case launchServiceProvider = "launch_service_provider"
        case rocket
        case mission
        case pad
    }

    func missionModel(time: Date) -> Mission {
        let location: String
        if let pad {
            if let site = pad.location?.name, !site.isEmpty {
                location = "\(pad.name), \(site)"
            } else {
                location = pad.name
            }
        } else {
            location = "Launch location not yet published"
        }

        let missionName = mission?.name.nonPlaceholder
            ?? name.components(separatedBy: " | ").last
            ?? name

        return Mission(
            id: id,
            time: time,
            provider: launchServiceProvider.name,
            providerLogoAssetName: ProviderLogoCatalog.assetName(
                for: launchServiceProvider.name
            ),
            rocket: rocket.configuration.fullName
                ?? rocket.configuration.name,
            name: missionName,
            location: location,
            summary: Self.summary(from: mission?.description),
            status: status.abbrev ?? status.name,
            weatherGoProbability: probability,
            weatherConcerns: weatherConcerns,
            isDemo: false
        )
    }

    private static func summary(from description: String?) -> String {
        guard let description = description?.nonPlaceholder else {
            return "Mission details have not been published yet."
        }

        let flattened = description
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let sentenceEnd = flattened.range(of: ". ")
        let firstSentence = sentenceEnd.map {
            String(flattened[...$0.lowerBound])
        } ?? flattened

        if firstSentence.count <= 210 {
            return firstSentence
        }
        return String(firstSentence.prefix(207)) + "…"
    }
}

private extension String {
    var nonPlaceholder: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.lowercased() != "details tbd.",
              trimmed.lowercased() != "tbd" else {
            return nil
        }
        return trimmed
    }
}

private extension ISO8601DateFormatter {
    static let standard: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]
        return formatter
    }()
}
