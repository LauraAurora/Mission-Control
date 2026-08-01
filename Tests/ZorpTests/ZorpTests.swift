import XCTest
import SwiftUI
@testable import Zorp

final class ZorpTests: XCTestCase {
    @MainActor
    func testLaunchCountAppearsInInitialBubble() {
        let missions = [
            sampleMission(id: "one"),
            sampleMission(id: "two")
        ]
        let model = PetModel(
            initialMissions: missions,
            startsAutomatically: false
        )

        XCTAssertEqual(model.missions.count, 2)
        XCTAssertTrue(model.speech.contains("2 launches today"))
        XCTAssertTrue(model.speech.contains("ambitious"))
    }

    @MainActor
    func testSleepPersistsUntilPetIsTapped() {
        let now = Date(timeIntervalSince1970: 1_000)
        let model = PetModel(
            now: now,
            sleepAfter: 60,
            startsAutomatically: false
        )

        model.evaluateInactivity(at: now.addingTimeInterval(61))

        XCTAssertTrue(model.isSleeping)
        XCTAssertEqual(model.mood, .sleepy)
        XCTAssertTrue(model.speech.isEmpty)

        model.evaluateInactivity(at: now.addingTimeInterval(600))
        XCTAssertTrue(model.isSleeping)

        model.handlePetTap()

        XCTAssertFalse(model.isSleeping)
        XCTAssertFalse(model.isMissionPanelVisible)
        XCTAssertEqual(model.mood, .curious)
    }

    @MainActor
    func testSleepingZorpWakesInsideLaunchWindow() {
        let now = Date(timeIntervalSince1970: 1_000)
        let mission = sampleMission(
            id: "wake-window",
            time: now.addingTimeInterval(20 * 60)
        )
        let model = PetModel(
            now: now,
            initialMissions: [mission],
            sleepAfter: 60,
            startsAutomatically: false
        )

        model.evaluateInactivity(at: now.addingTimeInterval(61))
        XCTAssertTrue(model.isSleeping)

        model.evaluateInactivity(at: now.addingTimeInterval(13 * 60))

        XCTAssertFalse(model.isSleeping)
        XCTAssertEqual(model.mood, .launchImminent)
        XCTAssertTrue(model.speech.contains("Launch in 7 minutes"))
    }

    @MainActor
    func testQuietModeSuppressesLaunchWindowWake() {
        let now = Date(timeIntervalSince1970: 1_000)
        let mission = sampleMission(
            id: "quiet-wake-window",
            time: now.addingTimeInterval(20 * 60)
        )
        let model = PetModel(
            now: now,
            initialMissions: [mission],
            sleepAfter: 60,
            startsAutomatically: false
        )
        model.isQuietMode = true

        model.evaluateInactivity(at: now.addingTimeInterval(61))
        XCTAssertTrue(model.isSleeping)

        model.evaluateInactivity(at: now.addingTimeInterval(13 * 60))

        XCTAssertTrue(model.isSleeping)
        XCTAssertEqual(model.mood, .sleepy)
        XCTAssertTrue(model.speech.isEmpty)
    }

    @MainActor
    func testZorpDoesNotFallAsleepDuringImmediateLaunchWindow() {
        let now = Date(timeIntervalSince1970: 1_000)
        let mission = sampleMission(
            id: "stay-awake-window",
            time: now.addingTimeInterval(7 * 60)
        )
        let model = PetModel(
            now: now,
            initialMissions: [mission],
            sleepAfter: 60,
            startsAutomatically: false
        )

        model.evaluateInactivity(at: now.addingTimeInterval(61))

        XCTAssertFalse(model.isSleeping)
        XCTAssertEqual(model.mood, .launchImminent)
    }

    @MainActor
    func testQuietModeChangesMood() {
        let model = PetModel(startsAutomatically: false)

        model.toggleQuietMode()

        XCTAssertTrue(model.isQuietMode)
        XCTAssertEqual(model.mood, .quiet)
    }

    @MainActor
    func testLaunchProximityDrivesCharacterMood() {
        let now = Date(timeIntervalSince1970: 10_000)

        let today = PetModel(
            now: now,
            initialMissions: [
                sampleMission(
                    id: "today",
                    time: now.addingTimeInterval(4 * 60 * 60)
                )
            ],
            startsAutomatically: false
        )
        XCTAssertEqual(today.mood, .launchToday)

        let soon = PetModel(
            now: now,
            initialMissions: [
                sampleMission(
                    id: "soon",
                    time: now.addingTimeInterval(45 * 60)
                )
            ],
            startsAutomatically: false
        )
        XCTAssertEqual(soon.mood, .launchSoon)

        let imminent = PetModel(
            now: now,
            initialMissions: [
                sampleMission(
                    id: "imminent",
                    time: now.addingTimeInterval(5 * 60)
                )
            ],
            startsAutomatically: false
        )
        XCTAssertEqual(imminent.mood, .launchImminent)
    }

    @MainActor
    func testLaunchRemarksFollowCountdownPhases() {
        let now = Date(timeIntervalSince1970: 10_000)
        let checkpoints: [(minutes: Int, expectedText: String)] = [
            (60, "Fuel top-off"),
            (30, "Final go/no-go"),
            (10, "Terminal count"),
            (5, "Sound suppression")
        ]

        for checkpoint in checkpoints {
            let model = PetModel(
                now: now,
                initialMissions: [
                    sampleMission(
                        id: "launch-\(checkpoint.minutes)",
                        time: now.addingTimeInterval(
                            TimeInterval(checkpoint.minutes * 60)
                        )
                    )
                ],
                startsAutomatically: false
            )

            XCTAssertTrue(
                model.launchRemarks(at: now)?.first?.contains(
                    checkpoint.expectedText
                ) == true
            )
        }
    }

    @MainActor
    func testLaunchHoldCreatesConcernedMood() {
        let now = Date(timeIntervalSince1970: 10_000)
        let mission = Mission(
            id: "hold",
            time: now.addingTimeInterval(30 * 60),
            provider: "Test Provider",
            rocket: "Test Rocket",
            name: "Test Mission",
            location: "Test Pad",
            summary: "Test summary",
            status: "Hold"
        )
        let model = PetModel(
            now: now,
            initialMissions: [mission],
            startsAutomatically: false
        )

        XCTAssertEqual(model.mood, .concerned)
    }

    @MainActor
    func testMissionPanelCanClose() {
        let model = PetModel(startsAutomatically: false)
        model.toggleMissionPanel()
        XCTAssertTrue(model.isMissionPanelVisible)

        model.closePanel()

        XCTAssertFalse(model.isMissionPanelVisible)
    }

    func testWeatherProbabilityIsClamped() {
        let mission = sampleMission(
            id: "weather",
            weatherGoProbability: 140
        )

        XCTAssertEqual(mission.weatherGoProbability, 100)
    }

    func testLaunchLibraryDecoderMapsLiveMissionFields() throws {
        let json = """
        {
          "results": [
            {
              "id": "launch-123",
              "name": "Falcon 9 Block 5 | Example Mission",
              "net": "2026-07-28T18:30:00Z",
              "status": {
                "name": "Go for Launch",
                "abbrev": "Go"
              },
              "probability": 80,
              "weather_concerns": "Cloud cover is the primary concern.",
              "launch_service_provider": {
                "name": "SpaceX"
              },
              "rocket": {
                "configuration": {
                  "name": "Falcon 9",
                  "full_name": "Falcon 9 Block 5"
                }
              },
              "mission": {
                "name": "Example Mission",
                "description": "A demonstration payload for Earth observation. A second sentence should be omitted."
              },
              "pad": {
                "name": "SLC-40",
                "location": {
                  "name": "Cape Canaveral SFS, FL, USA"
                }
              }
            },
            {
              "id": "tomorrow",
              "name": "Another Rocket | Tomorrow",
              "net": "2026-07-29T18:30:00Z",
              "status": {
                "name": "To Be Determined",
                "abbrev": "TBD"
              },
              "probability": null,
              "weather_concerns": null,
              "launch_service_provider": {
                "name": "Another Provider"
              },
              "rocket": {
                "configuration": {
                  "name": "Another Rocket",
                  "full_name": null
                }
              },
              "mission": null,
              "pad": null
            }
          ]
        }
        """

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = ISO8601DateFormatter().date(
            from: "2026-07-28T12:00:00Z"
        )!

        let missions = try LaunchLibraryService.decodeToday(
            data: Data(json.utf8),
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(missions.count, 1)
        XCTAssertEqual(missions[0].id, "launch-123")
        XCTAssertEqual(missions[0].provider, "SpaceX")
        XCTAssertEqual(missions[0].rocket, "Falcon 9 Block 5")
        XCTAssertEqual(missions[0].name, "Example Mission")
        XCTAssertEqual(
            missions[0].location,
            "SLC-40, Cape Canaveral SFS, FL, USA"
        )
        XCTAssertEqual(
            missions[0].summary,
            "A demonstration payload for Earth observation."
        )
        XCTAssertEqual(missions[0].status, "Go")
        XCTAssertEqual(missions[0].weatherGoProbability, 80)
        XCTAssertEqual(
            missions[0].weatherConcerns,
            "Cloud cover is the primary concern."
        )
        XCTAssertFalse(missions[0].isDemo)
    }

    @MainActor
    func testLaunchRefreshUsesNinetyMinuteCadence() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 100_000)

        XCTAssertEqual(
            PetModel.nextLaunchRefreshDelay(
                lastRefreshDate: now.addingTimeInterval(-89 * 60),
                now: now,
                calendar: calendar
            ),
            60,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PetModel.nextLaunchRefreshDelay(
                lastRefreshDate: now.addingTimeInterval(-90 * 60),
                now: now,
                calendar: calendar
            ),
            1,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PetModel.nextLaunchRefreshDelay(
                lastRefreshDate: nil,
                now: now,
                calendar: calendar
            ),
            1,
            accuracy: 0.001
        )
    }

    func testCASCProviderUsesOfficialLogoAsset() {
        XCTAssertEqual(
            ProviderLogoCatalog.assetName(
                for: "China Aerospace Science and Technology Corporation"
            ),
            "CASC.png"
        )
        XCTAssertNil(
            ProviderLogoCatalog.assetName(for: "Unmapped Launch Provider")
        )
    }

    func testSpaceXProviderUsesOfficialLogoAsset() {
        XCTAssertEqual(
            ProviderLogoCatalog.assetName(for: "SpaceX"),
            "SpaceX.png"
        )
        XCTAssertEqual(
            ProviderLogoCatalog.assetName(
                for: "Space Exploration Technologies Corporation"
            ),
            "SpaceX.png"
        )

        let cachedMissionWithoutLogo = Mission(
            id: "cached-spacex",
            time: Date(),
            provider: "SpaceX",
            providerLogoAssetName: nil,
            rocket: "Falcon 9",
            name: "Cached mission",
            location: "Test Pad",
            summary: "Cached before the SpaceX logo was added."
        )
        XCTAssertEqual(
            cachedMissionWithoutLogo.resolvedProviderLogoAssetName,
            "SpaceX.png"
        )
    }

    func testAdditionalProvidersUseCachedLogoAssets() {
        let expectedAssets = [
            "Boeing": "Boeing.png",
            "Boeing Defense, Space & Security": "Boeing.png",
            "The Boeing Company": "Boeing.png",
            "NASA": "NASA.png",
            "National Aeronautics and Space Administration": "NASA.png",
            "Blue Origin": "BlueOrigin.png",
            "Blue Origin, LLC": "BlueOrigin.png"
        ]

        for (provider, expectedAsset) in expectedAssets {
            XCTAssertEqual(
                ProviderLogoCatalog.assetName(for: provider),
                expectedAsset
            )
        }
    }

    func testCommandCenterExpandsInwardFromEveryScreenCorner() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1_440, height: 900)
        let compactSize = PetWindowMetrics.compactSize
        let cases: [(compactOrigin: NSPoint, expandedOrigin: NSPoint)] = [
            (NSPoint(x: 22, y: 22), NSPoint(x: 22, y: 22)),
            (NSPoint(x: 1_198, y: 22), NSPoint(x: 1_008, y: 22)),
            (NSPoint(x: 22, y: 658), NSPoint(x: 22, y: 238)),
            (NSPoint(x: 1_198, y: 658), NSPoint(x: 1_008, y: 238))
        ]

        for testCase in cases {
            let compactFrame = NSRect(
                origin: testCase.compactOrigin,
                size: compactSize
            )
            let expandedFrame = PetWindowMetrics.expandedFrame(
                from: compactFrame,
                within: visibleFrame
            )

            XCTAssertEqual(expandedFrame.origin.x, testCase.expandedOrigin.x)
            XCTAssertEqual(expandedFrame.origin.y, testCase.expandedOrigin.y)
            XCTAssertEqual(expandedFrame.size, PetWindowMetrics.expandedSize)
            XCTAssertTrue(
                visibleFrame.insetBy(dx: 8, dy: 8).contains(expandedFrame)
            )
        }
    }

    func testCommandCenterFitsOnASmallScreen() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 390, height: 560)
        let compactFrame = NSRect(
            x: 162,
            y: 18,
            width: PetWindowMetrics.compactSize.width,
            height: PetWindowMetrics.compactSize.height
        )

        let expandedFrame = PetWindowMetrics.expandedFrame(
            from: compactFrame,
            within: visibleFrame
        )

        XCTAssertEqual(expandedFrame.size, NSSize(width: 374, height: 544))
        XCTAssertTrue(
            visibleFrame.insetBy(dx: 8, dy: 8).contains(expandedFrame)
        )
    }

    func testScienceFeedSelectsRecentNotableNASAStory() throws {
        let feed = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0">
          <channel>
            <title>NASA/JPL</title>
            <item>
              <title>NASA’s Juno Reveals New Evidence at Jupiter’s Moon Io</title>
              <link>https://www.nasa.gov/missions/juno/example-discovery/</link>
              <guid>juno-discovery-1</guid>
              <pubDate>Mon, 27 Jul 2026 15:00:00 +0000</pubDate>
              <description><![CDATA[
                Lee esta historia en español aquí. &#160;NASA’s Juno spacecraft
                found new evidence that helps scientists understand volcanic
                activity on Jupiter’s moon Io. Additional technical details
                follow in the full report.
              ]]></description>
            </item>
            <item>
              <title>NASA Invites Media to Upcoming Launch Coverage</title>
              <link>https://www.nasa.gov/news-release/media-event/</link>
              <guid>media-event-1</guid>
              <pubDate>Tue, 28 Jul 2026 10:00:00 +0000</pubDate>
              <description>
                NASA invites media to attend an upcoming launch event and
                associated briefing at the agency.
              </description>
            </item>
          </channel>
        </rss>
        """
        let now = ISO8601DateFormatter().date(
            from: "2026-07-28T12:00:00Z"
        )!

        let transmission = try ScienceTransmissionService.selectTransmission(
            from: [(.jpl, Data(feed.utf8))],
            now: now
        )

        XCTAssertEqual(transmission?.id, "juno-discovery-1")
        XCTAssertEqual(transmission?.source, "NASA/JPL")
        XCTAssertEqual(
            transmission?.summary,
            "NASA’s Juno spacecraft found new evidence that helps scientists understand volcanic activity on Jupiter’s moon Io."
        )
    }

    func testScienceFeedPrefersExcerptOverContaminatedFullPageContent() throws {
        let feed = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0"
             xmlns:content="http://purl.org/rss/1.0/modules/content/">
          <channel>
            <item>
              <title>NASA’s Juno Takes Temperature of Jupiter’s Moon Io</title>
              <link>https://www.nasa.gov/missions/juno/io-temperature/</link>
              <guid>juno-io-temperature</guid>
              <pubDate>Wed, 22 Jul 2026 14:54:35 +0000</pubDate>
              <description><![CDATA[
                NASA’s Juno mission provided the first measurements of the
                temperature below the surface of Jupiter’s moon Io.
              ]]></description>
              <content:encoded><![CDATA[
                <p>5 min read</p>
                <h1>Preparations for Next Moonwalk Simulations Underway
                (and Underwater)</h1>
                <figcaption>TThe north polar region of Jupiter’s volcanic moon
                Io was captured by NASA’s Juno during a close pass.</figcaption>
                <p>NASA’s Juno mission provided the first measurements of the
                temperature below Io’s surface.</p>
              ]]></content:encoded>
            </item>
          </channel>
        </rss>
        """
        let now = ISO8601DateFormatter().date(
            from: "2026-07-28T12:00:00Z"
        )!

        let transmission = try ScienceTransmissionService.selectTransmission(
            from: [(.jpl, Data(feed.utf8))],
            now: now
        )

        XCTAssertEqual(
            transmission?.summary,
            "NASA’s Juno mission provided the first measurements of the temperature below the surface of Jupiter’s moon Io."
        )
        XCTAssertFalse(transmission?.summary.contains("5 min read") ?? true)
        XCTAssertFalse(
            transmission?.summary.contains("Moonwalk Simulations") ?? true
        )
        XCTAssertFalse(transmission?.summary.contains("TThe") ?? true)
    }

    func testScienceFeedRejectsUntrustedOrPreviouslySeenStories() throws {
        let feed = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0">
          <channel>
            <item>
              <title>Astronomers Discover an Exoplanet</title>
              <link>https://example.com/unverified-exoplanet-story</link>
              <guid>untrusted-story</guid>
              <pubDate>Tue, 28 Jul 2026 10:00:00 +0000</pubDate>
              <description>
                Astronomers discovered a new exoplanet and published details
                about its atmosphere and nearby star system.
              </description>
            </item>
            <item>
              <title>NASA Webb Detects a New Exoplanet Atmosphere</title>
              <link>https://science.nasa.gov/universe/exoplanets/webb-example/</link>
              <guid>already-seen</guid>
              <pubDate>Tue, 28 Jul 2026 09:00:00 +0000</pubDate>
              <description>
                NASA’s Webb telescope detected new evidence of molecules in
                an exoplanet atmosphere during a recent study.
              </description>
            </item>
          </channel>
        </rss>
        """
        let now = ISO8601DateFormatter().date(
            from: "2026-07-28T12:00:00Z"
        )!

        let transmission = try ScienceTransmissionService.selectTransmission(
            from: [(.nasaScience, Data(feed.utf8))],
            now: now,
            excludingIDs: ["already-seen"]
        )

        XCTAssertNil(transmission)
    }

    func testScienceTransmissionCacheRoundTrips() throws {
        let cacheURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        let store = ScienceTransmissionCacheStore(overrideURL: cacheURL)
        let date = Date(timeIntervalSince1970: 1_234_567)
        let transmission = ScienceTransmission(
            id: "science-1",
            title: "A planetary discovery",
            summary: "Scientists found a useful clue about another world.",
            source: "NASA Science",
            publishedAt: date,
            url: URL(string: "https://science.nasa.gov/example/")!
        )

        store.save(
            ScienceTransmissionCacheEnvelope(
                checkedAt: date,
                transmission: transmission,
                seenIDs: [transmission.id]
            )
        )
        let loaded = store.load()
        try? FileManager.default.removeItem(at: cacheURL)

        XCTAssertEqual(loaded?.checkedAt, date)
        XCTAssertEqual(loaded?.transmission, transmission)
        XCTAssertEqual(loaded?.seenIDs, ["science-1"])
    }

    func testStargazingSelectsNearbyMeteorShowerForMartinsburg() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let now = calendar.date(
            from: DateComponents(
                year: 2026,
                month: 7,
                day: 28,
                hour: 12
            )
        )!
        let window = StargazingService.tonightWindow(
            now: now,
            calendar: calendar
        )

        let event = StargazingService.bestAstronomicalEvent(
            now: now,
            window: window,
            calendar: calendar
        )

        XCTAssertTrue(event.title.contains("Southern Delta Aquariids"))
        XCTAssertEqual(event.source, "International Meteor Organization")
    }

    func testNWSWeatherDecoderAveragesOverlappingNightIntervals() throws {
        let json = """
        {
          "properties": {
            "skyCover": {
              "values": [
                {
                  "validTime": "2026-07-28T22:00:00+00:00/PT3H",
                  "value": 20
                },
                {
                  "validTime": "2026-07-29T01:00:00+00:00/PT3H",
                  "value": 40
                }
              ]
            },
            "probabilityOfPrecipitation": {
              "values": [
                {
                  "validTime": "2026-07-28T22:00:00+00:00/PT6H",
                  "value": 10
                }
              ]
            },
            "visibility": {
              "values": [
                {
                  "validTime": "2026-07-28T20:00:00+00:00/PT8H",
                  "value": 16000
                }
              ]
            }
          }
        }
        """
        let start = ISO8601DateFormatter().date(
            from: "2026-07-28T23:00:00Z"
        )!
        let window = DateInterval(
            start: start,
            duration: 4 * 60 * 60
        )

        let weather = try NWSWeatherService.decodeWeather(
            data: Data(json.utf8),
            window: window
        )

        XCTAssertEqual(weather.cloudCoverPercent, 30)
        XCTAssertEqual(weather.precipitationChancePercent, 10)
        XCTAssertEqual(weather.visibilityKilometers, 16)
    }

    func testAstronomyEngineProducesPlausibleMoonEvent() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let now = calendar.date(
            from: DateComponents(
                year: 2026,
                month: 9,
                day: 10,
                hour: 12
            )
        )!
        let window = StargazingService.tonightWindow(
            now: now,
            calendar: calendar
        )

        let event = StargazingService.bestAstronomicalEvent(
            now: now,
            window: window,
            calendar: calendar
        )

        XCTAssertFalse(event.title.isEmpty)
        XCTAssertFalse(event.summary.isEmpty)
        XCTAssertNotNil(event.time)
    }

    func testLiveStargazingPipelineWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment[
            "ZORP_RUN_LIVE_TESTS"
        ] == "1" else {
            throw XCTSkip("Set ZORP_RUN_LIVE_TESTS=1 for NWS integration.")
        }

        let note = try await StargazingService().fetchTonight()

        XCTAssertFalse(note.title.isEmpty)
        XCTAssertFalse(note.summary.isEmpty)
        XCTAssertNotNil(note.cloudCoverPercent)
    }

    @MainActor
    func testRenderCharacterStatesForVisualQA() throws {
        guard let outputPath = ProcessInfo.processInfo.environment[
            "ZORP_RENDER_DIR"
        ] else {
            throw XCTSkip("Set ZORP_RENDER_DIR to create visual QA images.")
        }

        let outputURL = URL(fileURLWithPath: outputPath)
        try FileManager.default.createDirectory(
            at: outputURL,
            withIntermediateDirectories: true
        )
        let moods: [(String, PetMood)] = [
            ("curious", .curious),
            ("content", .content),
            ("delighted", .delighted),
            ("transmission", .transmission),
            ("launch-today", .launchToday),
            ("launch-soon", .launchSoon),
            ("launch-imminent", .launchImminent),
            ("concerned", .concerned),
            ("sleepy", .sleepy),
            ("quiet", .quiet)
        ]

        for (name, mood) in moods {
            let renderer = ImageRenderer(
                content: ZorpCharacterView(mood: mood)
                    .frame(width: 150, height: 145)
                    .background(Color.black)
            )
            renderer.scale = 2
            guard let image = renderer.nsImage,
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(
                    using: .png,
                    properties: [:]
                  ) else {
                XCTFail("Could not render \(name)")
                continue
            }
            try png.write(
                to: outputURL
                    .appendingPathComponent(name)
                    .appendingPathExtension("png")
            )
        }
    }

    private func sampleMission(
        id: String,
        time: Date = Date(),
        weatherGoProbability: Int? = nil
    ) -> Mission {
        Mission(
            id: id,
            time: time,
            provider: "Test Provider",
            rocket: "Test Rocket",
            name: "Test Mission",
            location: "Test Pad",
            summary: "Test summary",
            weatherGoProbability: weatherGoProbability
        )
    }
}
