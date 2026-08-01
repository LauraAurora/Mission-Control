import AppKit
import Combine
import Foundation

struct Mission: Identifiable, Equatable, Codable {
    let id: String
    let time: Date
    let provider: String
    let providerLogoAssetName: String?
    let rocket: String
    let name: String
    let location: String
    let summary: String
    let status: String
    let weatherGoProbability: Int?
    let weatherConcerns: String?
    let isDemo: Bool

    init(
        id: String = UUID().uuidString,
        time: Date,
        provider: String,
        providerLogoAssetName: String? = nil,
        rocket: String,
        name: String,
        location: String,
        summary: String,
        status: String = "Scheduled",
        weatherGoProbability: Int? = nil,
        weatherConcerns: String? = nil,
        isDemo: Bool = false
    ) {
        self.id = id
        self.time = time
        self.provider = provider
        self.providerLogoAssetName = providerLogoAssetName
        self.rocket = rocket
        self.name = name
        self.location = location
        self.summary = summary
        self.status = status
        self.weatherGoProbability = weatherGoProbability.map {
            min(max($0, 0), 100)
        }
        self.weatherConcerns = weatherConcerns
        self.isDemo = isDemo
    }

    var resolvedProviderLogoAssetName: String? {
        providerLogoAssetName
            ?? ProviderLogoCatalog.assetName(for: provider)
    }
}

enum PetMood: Equatable {
    case curious
    case content
    case delighted
    case transmission
    case launchToday
    case launchSoon
    case launchImminent
    case concerned
    case sleepy
    case quiet
}

@MainActor
final class PetModel: ObservableObject {
    static let launchRefreshInterval: TimeInterval = 90 * 60

    @Published var isMissionPanelVisible = false
    @Published var isQuietMode = false {
        didSet {
            guard !isSleeping else { return }
            mood = isQuietMode ? .quiet : moodForContext(at: Date())
            speech = isQuietMode
                ? "Quiet orbit engaged."
                : launchAnnouncement
        }
    }
    @Published private(set) var isSleeping = false
    @Published var mood: PetMood = .curious
    @Published var speech = "Checking Earth’s launch traffic…"
    @Published private(set) var missions: [Mission]
    @Published private(set) var launchDataState: LaunchDataState
    @Published private(set) var scienceTransmission: ScienceTransmission?
    @Published private(set) var scienceDataState: ScienceDataState
    @Published private(set) var stargazingNote: StargazingNote?
    @Published private(set) var stargazingDataState: StargazingDataState
    @Published private(set) var lastInteraction: Date

    let observingLocation = "Martinsburg, WV"

    private let sleepAfter: TimeInterval
    private let launchService: LaunchLibraryService
    private let cacheStore: LaunchCacheStore
    private let scienceService: ScienceTransmissionService
    private let scienceCacheStore: ScienceTransmissionCacheStore
    private let stargazingService: StargazingService
    private let stargazingCacheStore: StargazingCacheStore
    private var idleTimer: Timer?
    private var launchRefreshTimer: Timer?
    private var dailyRefreshTimer: Timer?
    private var idleMessageIndex = 0
    private var lastRefreshDate: Date?
    private var lastScienceRefreshDate: Date?
    private var lastStargazingRefreshDate: Date?
    private var temporaryMoodUntil: Date?
    private var temporaryMood: PetMood?

    init(
        now: Date = Date(),
        initialMissions: [Mission] = [],
        initialScienceTransmission: ScienceTransmission? = nil,
        sleepAfter: TimeInterval = 90,
        startsAutomatically: Bool = true,
        launchService: LaunchLibraryService = LaunchLibraryService(),
        cacheStore: LaunchCacheStore = LaunchCacheStore(),
        scienceService: ScienceTransmissionService = ScienceTransmissionService(),
        scienceCacheStore: ScienceTransmissionCacheStore = ScienceTransmissionCacheStore(),
        stargazingService: StargazingService = StargazingService(),
        stargazingCacheStore: StargazingCacheStore = StargazingCacheStore()
    ) {
        self.sleepAfter = sleepAfter
        self.launchService = launchService
        self.cacheStore = cacheStore
        self.scienceService = scienceService
        self.scienceCacheStore = scienceCacheStore
        self.stargazingService = stargazingService
        self.stargazingCacheStore = stargazingCacheStore
        self.lastInteraction = now

        if !initialMissions.isEmpty {
            missions = initialMissions
            launchDataState = .cached(now)
            lastRefreshDate = now
        } else if let cache = cacheStore.load(),
                  Calendar.current.isDate(cache.fetchedAt, inSameDayAs: now) {
            missions = cache.missions
            launchDataState = .cached(cache.fetchedAt)
            lastRefreshDate = cache.fetchedAt
        } else {
            missions = []
            launchDataState = .loading
        }

        if let initialScienceTransmission {
            scienceTransmission = initialScienceTransmission
            scienceDataState = .cached(now)
            lastScienceRefreshDate = now
        } else if let cache = scienceCacheStore.load(),
                  Calendar.current.isDate(cache.checkedAt, inSameDayAs: now) {
            scienceTransmission = cache.transmission
            scienceDataState = cache.transmission == nil
                ? .noNotableItem(cache.checkedAt)
                : .cached(cache.checkedAt)
            lastScienceRefreshDate = cache.checkedAt
        } else {
            scienceTransmission = nil
            scienceDataState = .loading
        }

        if let cache = stargazingCacheStore.load(),
           Calendar.current.isDate(cache.fetchedAt, inSameDayAs: now) {
            stargazingNote = cache.note
            stargazingDataState = .cached(cache.fetchedAt)
            lastStargazingRefreshDate = cache.fetchedAt
        } else {
            stargazingNote = nil
            stargazingDataState = .loading
        }

        speech = launchAnnouncement
        mood = moodForContext(at: now)
        startIdleTimer()

        guard startsAutomatically else { return }
        startLaunchRefreshTimer(now: now)
        startDailyRefreshTimer()
        Task { [weak self] in
            guard let self else { return }
            await self.refreshLaunchesIfNeeded(now: now)
            await self.refreshScienceIfNeeded(now: now)
            await self.refreshStargazingIfNeeded(now: now)
        }
    }

    deinit {
        idleTimer?.invalidate()
        launchRefreshTimer?.invalidate()
        dailyRefreshTimer?.invalidate()
    }

    var launchAnnouncement: String {
        if launchDataState.isLoading, missions.isEmpty {
            return "Checking Earth’s launch traffic…"
        }

        switch missions.count {
        case 0:
            return "No launches today. Suspiciously quiet."
        case 1:
            return "One launch today. Earth is showing restraint."
        default:
            return "\(missions.count) launches today. Earth is feeling ambitious."
        }
    }

    func handlePetTap() {
        if isSleeping {
            wake()
        } else {
            toggleMissionPanel()
        }
    }

    func toggleMissionPanel() {
        interact()
        isMissionPanelVisible.toggle()
        postPanelVisibilityChange()
    }

    func toggleQuietMode() {
        interact()
        isQuietMode.toggle()
    }

    func closePanel() {
        guard isMissionPanelVisible else { return }
        isMissionPanelVisible = false
        speech = isQuietMode ? "Quiet orbit engaged." : launchAnnouncement
        postPanelVisibilityChange()
    }

    func refreshLaunches(force: Bool = true) {
        interact()
        Task { [weak self] in
            await self?.refreshLaunchesIfNeeded(
                now: Date(),
                force: force
            )
        }
    }

    func refreshDailyData() {
        interact()
        Task { [weak self] in
            guard let self else { return }
            let now = Date()
            await self.refreshLaunchesIfNeeded(now: now, force: true)
            await self.refreshScienceIfNeeded(now: now, force: true)
            await self.refreshStargazingIfNeeded(now: now, force: true)
        }
    }

    func evaluateInactivity(at now: Date = Date()) {
        if isSleeping {
            if !isQuietMode,
               let mission = launchWakeCandidate(at: now) {
                wakeForLaunch(mission, at: now)
            }
            return
        }

        if !isQuietMode, hasImmediateLaunchAttention(at: now) {
            return
        }

        guard !isSleeping,
              !isMissionPanelVisible,
              now.timeIntervalSince(lastInteraction) >= sleepAfter else {
            return
        }

        isSleeping = true
        mood = .sleepy
        speech = ""
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func wake() {
        isSleeping = false
        lastInteraction = Date()
        mood = isQuietMode ? .quiet : moodForContext(at: lastInteraction)
        speech = isQuietMode ? "Quiet orbit engaged." : launchAnnouncement
    }

    private func wakeForLaunch(_ mission: Mission, at now: Date) {
        isSleeping = false
        lastInteraction = now
        mood = .launchImminent

        let minutes = max(
            1,
            Int(ceil(mission.time.timeIntervalSince(now) / 60))
        )
        speech = "Launch in \(minutes) minutes. Antennae online."
    }

    private func interact() {
        if isSleeping {
            wake()
            return
        }
        lastInteraction = Date()
        mood = isQuietMode ? .quiet : moodForContext(at: lastInteraction)
    }

    private func startIdleTimer() {
        idleTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: true) {
            [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                self.evaluateInactivity(at: now)

                guard !self.isSleeping,
                      !self.isQuietMode,
                      !self.isMissionPanelVisible else {
                    return
                }

                let contextualMood = self.moodForContext(at: now)
                if contextualMood == .curious
                    || contextualMood == .content {
                    self.mood = self.idleMessageIndex.isMultiple(of: 3)
                        ? .delighted
                        : .content
                } else {
                    self.mood = contextualMood
                }
                self.speech = self.nextIdleRemark(now: now)
                self.idleMessageIndex += 1
            }
        }
    }

    private func startDailyRefreshTimer() {
        dailyRefreshTimer = Timer.scheduledTimer(
            withTimeInterval: 30 * 60,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                // This inexpensive eligibility check catches a local-day
                // rollover; it does not call the API inside the 90-minute
                // launch refresh window.
                await self.refreshLaunchesIfNeeded(now: now)
                await self.refreshScienceIfNeeded(now: now)
                await self.refreshStargazingIfNeeded(now: now)
            }
        }
    }

    private func startLaunchRefreshTimer(now: Date) {
        scheduleLaunchRefreshTimer(
            after: Self.nextLaunchRefreshDelay(
                lastRefreshDate: lastRefreshDate,
                now: now
            )
        )
    }

    private func scheduleLaunchRefreshTimer(after interval: TimeInterval) {
        launchRefreshTimer?.invalidate()
        launchRefreshTimer = Timer.scheduledTimer(
            withTimeInterval: max(1, interval),
            repeats: false
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                await self.refreshLaunchesIfNeeded(now: Date())
            }
        }
    }

    static func nextLaunchRefreshDelay(
        lastRefreshDate: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> TimeInterval {
        guard let lastRefreshDate,
              calendar.isDate(lastRefreshDate, inSameDayAs: now) else {
            return 1
        }

        let elapsed = max(0, now.timeIntervalSince(lastRefreshDate))
        return max(1, launchRefreshInterval - elapsed)
    }

    private func refreshStargazingIfNeeded(
        now: Date,
        force: Bool = false
    ) async {
        if !force,
           let lastStargazingRefreshDate,
           Calendar.current.isDate(
                lastStargazingRefreshDate,
                inSameDayAs: now
           ) {
            return
        }

        if stargazingNote == nil {
            stargazingDataState = .loading
        }
        let previousCache = stargazingCacheStore.load()

        do {
            let note = try await stargazingService.fetchTonight(now: now)
            stargazingNote = note
            lastStargazingRefreshDate = now
            stargazingDataState = .live(now)
            stargazingCacheStore.save(
                StargazingCacheEnvelope(
                    fetchedAt: now,
                    note: note
                )
            )
        } catch {
            if let cache = previousCache,
               now.timeIntervalSince(cache.fetchedAt) <= 2 * 24 * 60 * 60 {
                stargazingNote = cache.note
                lastStargazingRefreshDate = cache.fetchedAt
                stargazingDataState = .cached(cache.fetchedAt)
            } else {
                stargazingDataState = .failed(
                    "Tonight’s sky calculation is temporarily unavailable."
                )
            }
        }
    }

    private func refreshLaunchesIfNeeded(
        now: Date,
        force: Bool = false
    ) async {
        if !force,
           let lastRefreshDate,
           Calendar.current.isDate(lastRefreshDate, inSameDayAs: now),
           now.timeIntervalSince(lastRefreshDate)
                < Self.launchRefreshInterval {
            scheduleLaunchRefreshTimer(
                after: Self.nextLaunchRefreshDelay(
                    lastRefreshDate: lastRefreshDate,
                    now: now
                )
            )
            return
        }

        defer {
            scheduleLaunchRefreshTimer(
                after: Self.launchRefreshInterval
            )
        }

        if missions.isEmpty {
            launchDataState = .loading
            if !isSleeping {
                speech = launchAnnouncement
            }
        }

        do {
            let freshMissions = try await launchService.fetchToday(now: now)
            missions = freshMissions
            lastRefreshDate = now
            launchDataState = .live(now)
            cacheStore.save(
                LaunchCacheEnvelope(
                    fetchedAt: now,
                    missions: freshMissions
                )
            )
            if !isSleeping, !isQuietMode {
                mood = moodForContext(at: now)
                speech = launchAnnouncement
            }
        } catch {
            if !missions.isEmpty, let lastRefreshDate {
                launchDataState = .cached(lastRefreshDate)
            } else {
                launchDataState = .failed(
                    "Launch data is temporarily unavailable."
                )
                if !isSleeping, !isQuietMode {
                    speech = "Launch feed unavailable. Earth may be hiding something."
                }
            }
        }
    }

    private func refreshScienceIfNeeded(
        now: Date,
        force: Bool = false
    ) async {
        if let lastScienceRefreshDate,
           Calendar.current.isDate(lastScienceRefreshDate, inSameDayAs: now) {
            if scienceTransmission != nil || !force {
                return
            }
        }

        if scienceTransmission == nil {
            scienceDataState = .loading
        }

        let previousCache = scienceCacheStore.load()
        let seenIDs = Set(previousCache?.seenIDs ?? [])

        do {
            let freshTransmission = try await scienceService
                .fetchNotableTransmission(
                    now: now,
                    excludingIDs: seenIDs
                )
            scienceTransmission = freshTransmission
            lastScienceRefreshDate = now
            scienceDataState = freshTransmission == nil
                ? .noNotableItem(now)
                : .live(now)

            var updatedIDs = previousCache?.seenIDs ?? []
            if let id = freshTransmission?.id, !updatedIDs.contains(id) {
                updatedIDs.append(id)
            }
            if updatedIDs.count > 100 {
                updatedIDs.removeFirst(updatedIDs.count - 100)
            }
            scienceCacheStore.save(
                ScienceTransmissionCacheEnvelope(
                    checkedAt: now,
                    transmission: freshTransmission,
                    seenIDs: updatedIDs
                )
            )

            if freshTransmission != nil, !isSleeping, !isQuietMode {
                temporaryMood = .transmission
                temporaryMoodUntil = now.addingTimeInterval(20)
                mood = .transmission
                speech = "A science transmission arrived. Earth has been doing science again."
            }
        } catch {
            if let cachedTransmission = previousCache?.transmission,
               let checkedAt = previousCache?.checkedAt,
               now.timeIntervalSince(checkedAt) <= 7 * 24 * 60 * 60 {
                scienceTransmission = cachedTransmission
                lastScienceRefreshDate = checkedAt
                scienceDataState = .cached(checkedAt)
            } else {
                scienceDataState = .failed(
                    "NASA science feeds are temporarily unavailable."
                )
            }
        }
    }

    private func moodForContext(at now: Date) -> PetMood {
        if isQuietMode {
            return .quiet
        }
        if isSleeping {
            return .sleepy
        }
        if let temporaryMood,
           let temporaryMoodUntil,
           now < temporaryMoodUntil {
            return temporaryMood
        }
        self.temporaryMood = nil
        temporaryMoodUntil = nil

        if missions.contains(where: { mission in
            let status = mission.status.lowercased()
            return status.contains("hold")
                || status.contains("scrub")
                || status.contains("fail")
                || status.contains("cancel")
        }) {
            return .concerned
        }

        let upcomingMissions = missions.filter {
            $0.time.timeIntervalSince(now) >= -15 * 60
        }
        guard let next = upcomingMissions.min(
            by: { $0.time < $1.time }
        ) else {
            return missions.isEmpty ? .curious : .content
        }

        let interval = next.time.timeIntervalSince(now)
        if interval <= 10 * 60 {
            return .launchImminent
        }
        if interval <= 60 * 60 {
            return .launchSoon
        }
        return .launchToday
    }

    private func launchWakeCandidate(at now: Date) -> Mission? {
        activeUpcomingMissions(at: now)
            .filter {
                let remaining = $0.time.timeIntervalSince(now)
                return remaining >= 5 * 60 && remaining <= 10 * 60
            }
            .min(by: { $0.time < $1.time })
    }

    private func hasImmediateLaunchAttention(at now: Date) -> Bool {
        activeUpcomingMissions(at: now).contains {
            let remaining = $0.time.timeIntervalSince(now)
            return remaining >= -15 * 60 && remaining <= 10 * 60
        }
    }

    private func activeUpcomingMissions(at now: Date) -> [Mission] {
        missions.filter { mission in
            let status = mission.status.lowercased()
            let isInactive = status.contains("success")
                || status.contains("fail")
                || status.contains("cancel")
                || status.contains("scrub")
                || status.contains("hold")
            return !isInactive
                && mission.time.timeIntervalSince(now) >= -15 * 60
        }
    }

    func launchRemarks(at now: Date) -> [String]? {
        guard let next = activeUpcomingMissions(at: now)
            .filter({ $0.time.timeIntervalSince(now) >= 0 })
            .min(by: { $0.time < $1.time }) else {
            return nil
        }

        let remaining = next.time.timeIntervalSince(now)
        guard remaining <= 60 * 60 else { return nil }

        if remaining > 30 * 60 {
            return [
                "Fuel top-off underway. Cryogenic propellants are replacing natural boil-off.",
                "Guidance alignment underway. Flight computers are locking in navigation.",
                "Weather and range poll: checking skies and range safety."
            ]
        }

        if remaining > 10 * 60 {
            return [
                "Final go/no-go polls are moving across every engineering station.",
                "Range safety and flight termination systems are being armed.",
                "Vehicle systems are switching from ground power to onboard batteries."
            ]
        }

        if remaining > 5 * 60 {
            return [
                "Terminal count. The automatic ground sequencer is taking control.",
                "Flight computers now own the countdown. Antennae monitoring."
            ]
        }

        return [
            "Sound suppression: pad deluge activating for the acoustic shock.",
            "Engine ignition next. Computers verify thrust before clamp release.",
            "Hold-down clamps release at T−0, once every engine reports ready."
        ]
    }

    private func nextIdleRemark(now: Date) -> String {
        if let launchRemarks = launchRemarks(at: now) {
            return launchRemarks[idleMessageIndex % launchRemarks.count]
        }

        let currentTime = now.formatted(date: .omitted, time: .shortened)
        let remarks = [
            launchAnnouncement,
            "Earth time is \(currentTime). Still moving forward, apparently.",
            "I counted the stars again. The estimate remains: many.",
            "Your desktop has excellent gravity.",
            "Martinsburg sky sensors are warming up.",
            "I nearly pressed a button. Heroically, I did not.",
            "Do humans always have this many files?",
            "Antenna check complete. It remains adorable.",
            "I have reviewed your workflow. Bold choices were made.",
            "No cosmic emergencies. Your inbox may disagree.",
            "I could organize this desktop. I choose peace.",
            "Still no message from intelligent life. I checked email too.",
            "Orbit stable. Productivity remains unconfirmed.",
            "I am supervising. Please try to look supervised.",
            "The universe is expanding. So is that folder.",
            "I detected a tiny anomaly. It was Monday.",
            "Nothing exploded in space just now. Strong start.",
            "Your cursor moves with great confidence.",
            "I have seen the void. It had fewer notifications.",
            "This meeting could have been a transmission.",
            "Scanning for purpose… signal faint, but charming.",
            "I support your decisions from a legally safe distance.",
            "The stars remain indifferent. I find that refreshing.",
            "Tiny alien, enormous oversight responsibilities.",
            "I ran the numbers. They asked for privacy.",
            "Another peaceful orbit around your task list.",
            "I would sigh, but I lack conventional lungs."
        ]
        return remarks[idleMessageIndex % remarks.count]
    }

    private func postPanelVisibilityChange() {
        NotificationCenter.default.post(
            name: .zorpPanelVisibilityChanged,
            object: self
        )
    }
}
