import Foundation

struct ScienceTransmission: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let summary: String
    let source: String
    let publishedAt: Date
    let url: URL
}

enum ScienceDataState: Equatable {
    case loading
    case live(Date)
    case cached(Date)
    case noNotableItem(Date)
    case failed(String)

    var isLoading: Bool {
        self == .loading
    }
}

struct ScienceTransmissionCacheEnvelope: Codable {
    let checkedAt: Date
    let transmission: ScienceTransmission?
    let seenIDs: [String]
}

struct ScienceTransmissionCacheStore {
    private let fileManager: FileManager
    private let overrideURL: URL?

    init(
        fileManager: FileManager = .default,
        overrideURL: URL? = nil
    ) {
        self.fileManager = fileManager
        self.overrideURL = overrideURL
    }

    func load() -> ScienceTransmissionCacheEnvelope? {
        guard let url = cacheURL(),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? Self.decoder.decode(
            ScienceTransmissionCacheEnvelope.self,
            from: data
        )
    }

    func save(_ envelope: ScienceTransmissionCacheEnvelope) {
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
            .appendingPathComponent("science-transmission-v2.json")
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

struct ScienceFeedSource: Equatable {
    let name: String
    let url: URL

    static let nasaScience = ScienceFeedSource(
        name: "NASA Science",
        url: URL(string: "https://science.nasa.gov/feed/")!
    )

    static let jpl = ScienceFeedSource(
        name: "NASA/JPL",
        url: URL(
            string: "https://www.nasa.gov/centers-and-facilities/jpl/feed/"
        )!
    )

    static let trusted = [nasaScience, jpl]
}

struct ScienceTransmissionService {
    var session: URLSession = .shared
    var sources = ScienceFeedSource.trusted

    func fetchNotableTransmission(
        now: Date = Date(),
        excludingIDs: Set<String> = []
    ) async throws -> ScienceTransmission? {
        var feedPayloads: [(ScienceFeedSource, Data)] = []

        for source in sources {
            var request = URLRequest(url: source.url)
            request.timeoutInterval = 20
            request.setValue(
                "Zorp/0.8 (personal macOS science companion)",
                forHTTPHeaderField: "User-Agent"
            )

            do {
                let (data, response) = try await session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse,
                      200..<300 ~= httpResponse.statusCode else {
                    continue
                }
                feedPayloads.append((source, data))
            } catch {
                continue
            }
        }

        guard !feedPayloads.isEmpty else {
            throw ScienceTransmissionError.allFeedsUnavailable
        }

        return try Self.selectTransmission(
            from: feedPayloads,
            now: now,
            excludingIDs: excludingIDs
        )
    }

    static func selectTransmission(
        from feedPayloads: [(ScienceFeedSource, Data)],
        now: Date,
        excludingIDs: Set<String> = []
    ) throws -> ScienceTransmission? {
        let cutoff = now.addingTimeInterval(-7 * 24 * 60 * 60)
        var candidates: [(transmission: ScienceTransmission, score: Int)] = []
        var parsedFeedCount = 0

        for (source, data) in feedPayloads {
            guard let items = try? RSSFeedParser.parse(data: data) else {
                continue
            }
            parsedFeedCount += 1
            for item in items {
                guard let publishedAt = item.publishedAt,
                      publishedAt >= cutoff,
                      publishedAt <= now.addingTimeInterval(6 * 60 * 60),
                      let url = URL(string: item.link),
                      isTrustedNASAURL(url) else {
                    continue
                }

                let id = item.guid.isEmpty ? url.absoluteString : item.guid
                guard !excludingIDs.contains(id),
                      let summary = makeSummary(item.description),
                      let score = relevanceScore(
                          title: item.title,
                          summary: summary,
                          source: source,
                          publishedAt: publishedAt,
                          now: now
                      ) else {
                    continue
                }

                candidates.append(
                    (
                        ScienceTransmission(
                            id: id,
                            title: cleanText(item.title),
                            summary: summary,
                            source: source.name,
                            publishedAt: publishedAt,
                            url: url
                        ),
                        score
                    )
                )
            }
        }

        guard parsedFeedCount > 0 else {
            throw ScienceTransmissionError.invalidFeed
        }

        return candidates
            .sorted {
                if $0.score == $1.score {
                    return $0.transmission.publishedAt
                        > $1.transmission.publishedAt
                }
                return $0.score > $1.score
            }
            .first?
            .transmission
    }

    private static func isTrustedNASAURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "nasa.gov" || host.hasSuffix(".nasa.gov")
    }

    private static func relevanceScore(
        title: String,
        summary: String,
        source: ScienceFeedSource,
        publishedAt: Date,
        now: Date
    ) -> Int? {
        let text = "\(title) \(summary)".lowercased()
        let excludedTerms = [
            "podcast", "webinar", "student challenge", "internship",
            "contract award", "media accreditation", "social media",
            "anniversary", "launch coverage", "invites media"
        ]
        guard !excludedTerms.contains(where: text.contains) else {
            return nil
        }

        let scienceTerms = [
            "planet", "mars", "jupiter", "saturn", "venus", "mercury",
            "neptune", "uranus", "pluto", "moon", "lunar", "asteroid",
            "comet", "exoplanet", "telescope", "galaxy", "black hole",
            "supernova", "star ", "stellar", "solar", "sun ", "cosmic",
            "universe", "astrobiology", "atmosphere", "ocean world",
            "perseverance", "curiosity", "juno", "webb", "hubble",
            "euclid", "roman", "clipper", "osiris-rex", "parker"
        ]
        let scienceMatches = scienceTerms.filter(text.contains).count
        guard scienceMatches > 0 else { return nil }

        let notableTerms = [
            "discover", "first ", "new evidence", "detect", "reveal",
            "unexpected", "mystery", "breakthrough", "observe",
            "finds ", "found ", "study", "research"
        ]
        let notableMatches = notableTerms.filter(text.contains).count
        let ageDays = max(
            0,
            Int(now.timeIntervalSince(publishedAt) / (24 * 60 * 60))
        )
        let recencyScore = max(0, 7 - ageDays)
        let sourceScore = source == .jpl ? 3 : 2

        return scienceMatches * 3
            + notableMatches * 2
            + recencyScore
            + sourceScore
    }

    private static func makeSummary(_ rawDescription: String) -> String? {
        let cleaned = cleanText(rawDescription)
        guard cleaned.count >= 45 else { return nil }

        let sentence: String
        if let end = cleaned.range(of: #"[.!?](?:\s|$)"#, options: .regularExpression) {
            sentence = String(cleaned[...end.lowerBound])
        } else {
            sentence = cleaned
        }

        if sentence.count <= 260 {
            return sentence
        }
        return String(sentence.prefix(257)).trimmingCharacters(
            in: .whitespacesAndNewlines
        ) + "…"
    }

    private static func cleanText(_ raw: String) -> String {
        var value = raw.replacingOccurrences(
            of: "<[^>]+>",
            with: " ",
            options: .regularExpression
        )
        value = decodeNumericEntities(value)
        let entities = [
            "&amp;": "&",
            "&quot;": "\"",
            "&#039;": "'",
            "&#8217;": "’",
            "&#8216;": "‘",
            "&#8220;": "“",
            "&#8221;": "”",
            "&lt;": "<",
            "&gt;": ">",
            "&nbsp;": " "
        ]
        for (entity, replacement) in entities {
            value = value.replacingOccurrences(
                of: entity,
                with: replacement
            )
        }
        value = value
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let boilerplatePrefixes = [
            "Lee esta historia en español aquí.",
            "Read this story in Spanish here."
        ]
        for prefix in boilerplatePrefixes where value.hasPrefix(prefix) {
            value = String(value.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return value
    }

    private static func decodeNumericEntities(_ value: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "&#(x?[0-9A-Fa-f]+);"
        ) else {
            return value
        }

        let mutable = NSMutableString(string: value)
        let matches = regex.matches(
            in: value,
            range: NSRange(location: 0, length: mutable.length)
        )
        for match in matches.reversed() {
            let digits = mutable.substring(with: match.range(at: 1))
            let radix = digits.lowercased().hasPrefix("x") ? 16 : 10
            let numberText = radix == 16 ? String(digits.dropFirst()) : digits
            guard let number = UInt32(numberText, radix: radix),
                  let scalar = UnicodeScalar(number) else {
                continue
            }
            mutable.replaceCharacters(
                in: match.range,
                with: String(Character(scalar))
            )
        }
        return mutable as String
    }
}

enum ScienceTransmissionError: LocalizedError {
    case allFeedsUnavailable
    case invalidFeed

    var errorDescription: String? {
        switch self {
        case .allFeedsUnavailable:
            return "NASA science feeds are temporarily unavailable."
        case .invalidFeed:
            return "A science feed returned an unexpected response."
        }
    }
}

private struct RSSFeedItem {
    var title = ""
    var link = ""
    var guid = ""
    var description = ""
    var publishedAt: Date?
}

private final class RSSFeedParser: NSObject, XMLParserDelegate {
    private var items: [RSSFeedItem] = []
    private var currentItem: RSSFeedItem?
    private var currentElement = ""
    private var currentText = ""

    static func parse(data: Data) throws -> [RSSFeedItem] {
        let delegate = RSSFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            throw ScienceTransmissionError.invalidFeed
        }
        return delegate.items
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let element = (qName ?? elementName).lowercased()
        if element == "item" || element == "entry" {
            currentItem = RSSFeedItem()
        }
        currentElement = element
        currentText = ""

        if element == "link",
           let href = attributeDict["href"],
           currentItem != nil {
            currentItem?.link = href
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard currentItem != nil else { return }
        currentText += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let element = (qName ?? elementName).lowercased()
        guard var item = currentItem else { return }
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        switch element {
        case "title":
            item.title += text
        case "link" where item.link.isEmpty:
            item.link = text
        case "guid", "id":
            item.guid = text
        case "description", "summary":
            if !text.isEmpty {
                item.description = text
            }
        case "content:encoded", "encoded", "content":
            if item.description.isEmpty {
                item.description = text
            }
        case "pubdate", "published", "updated", "dc:date", "date":
            item.publishedAt = Self.parseDate(text)
        case "item", "entry":
            items.append(item)
            currentItem = nil
        default:
            break
        }

        if currentItem != nil {
            currentItem = item
        }
        currentText = ""
    }

    private static func parseDate(_ value: String) -> Date? {
        if let isoDate = ISO8601DateFormatter().date(from: value) {
            return isoDate
        }

        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss Z",
            "dd MMM yyyy HH:mm:ss Z"
        ]
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if let date = formatter.date(from: value) {
                return date
            }
        }
        return nil
    }
}
