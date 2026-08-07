import AppKit
import SwiftUI

private enum MissionTheme {
    static let accent = Color(red: 0.66, green: 0.56, blue: 1.0)
    static let accentBlue = Color(red: 0.42, green: 0.72, blue: 1.0)
    static let scienceGreen = Color(red: 0.42, green: 0.90, blue: 0.70)
    static let cornerRadius: CGFloat = 28
}

struct MissionPanelView: View {
    @ObservedObject var model: PetModel

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    dataStatusBanner

                    if model.missions.isEmpty {
                        emptyMissionState
                    } else {
                        ForEach(model.missions) { mission in
                            MissionCard(mission: mission)
                        }
                    }

                    scienceTransmissionSection
                    stargazingPreview
                }
                .padding(18)
            }

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panelBackground)
        .clipShape(panelShape)
        .contentShape(panelShape)
        .overlay {
            panelShape
                .stroke(.white.opacity(0.20), lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.22), radius: 14, y: 5)
        .padding(5)
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: MissionTheme.cornerRadius,
            style: .continuous
        )
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZorpCharacterView(mood: model.mood)
                .frame(width: 62, height: 67)
                .scaleEffect(0.48)
                .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 2) {
                Text("TODAY FROM EARTH")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(MissionTheme.accent.opacity(0.94))
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            Spacer()

            Button {
                model.closePanel()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(width: 29, height: 29)
                    .background(.white.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close missions")
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var dataStatusBanner: some View {
        HStack(alignment: .top, spacing: 9) {
            if model.launchDataState.isLoading {
                ProgressView()
                    .controlSize(.small)
                    .tint(MissionTheme.accentBlue)
            } else {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(model.launchDataState.shortLabel)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(statusColor)

                Text(statusMessage)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(12)
        .background(statusColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
    }

    private var statusIcon: String {
        switch model.launchDataState {
        case .loading:
            return "antenna.radiowaves.left.and.right"
        case .live:
            return "dot.radiowaves.left.and.right"
        case .cached:
            return "internaldrive"
        case .failed:
            return "wifi.exclamationmark"
        }
    }

    private var statusColor: Color {
        switch model.launchDataState {
        case .failed:
            return Color(red: 1.0, green: 0.52, blue: 0.45)
        case .cached:
            return Color(red: 1.0, green: 0.72, blue: 0.30)
        default:
            return MissionTheme.accentBlue
        }
    }

    private var statusMessage: String {
        switch model.launchDataState {
        case .loading:
            return "Zorp is checking today’s launch schedule."
        case .live(let date):
            return "Launch Library 2 • Updated \(date.formatted(date: .omitted, time: .shortened))"
        case .cached(let date):
            return "Showing the last saved schedule from \(date.formatted(date: .omitted, time: .shortened))."
        case .failed(let message):
            return message
        }
    }

    private var emptyMissionState: some View {
        VStack(spacing: 10) {
            Image(systemName: model.launchDataState.isLoading ? "antenna.radiowaves.left.and.right" : "moon.stars")
                .font(.system(size: 25, weight: .light))
                .foregroundStyle(MissionTheme.accent.opacity(0.90))

            Text(
                model.launchDataState.isLoading
                    ? "Receiving launch traffic…"
                    : "No launches scheduled for today."
            )
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }

    private var stargazingPreview: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("STARGAZING NOTE", systemImage: "sparkles")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(MissionTheme.accentBlue)

            Text(model.observingLocation)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)

            if let note = model.stargazingNote {
                Text(note.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(note.summary)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 7) {
                    Image(systemName: weatherIcon(note))
                        .foregroundStyle(weatherColor(note))

                    Text(note.weatherSummary)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    if let visibility = note.visibilityKilometers {
                        Label(
                            "\(Int(visibility.rounded())) km visibility",
                            systemImage: "eye"
                        )
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.48))
                    }

                    Spacer()

                    Link(destination: note.sourceURL) {
                        Label(note.source, systemImage: "arrow.up.right")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(MissionTheme.accentBlue)
                    }
                    .buttonStyle(.plain)
                }

                Text("“Sky peepers calibrated. Clouds remain outside my jurisdiction.”")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .italic()
                    .foregroundStyle(MissionTheme.accent.opacity(0.94))
            } else if model.stargazingDataState.isLoading {
                HStack(spacing: 9) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(MissionTheme.accentBlue)
                    Text("Calculating tonight’s sky above Martinsburg…")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.66))
                }
            } else if case .failed(let message) = model.stargazingDataState {
                Text(message)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .padding(15)
        .background(.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 18))
    }

    private func weatherIcon(_ note: StargazingNote) -> String {
        guard let cloudCover = note.cloudCoverPercent else {
            return "cloud"
        }
        if let precipitation = note.precipitationChancePercent,
           precipitation >= 40 {
            return "cloud.rain"
        }
        if cloudCover <= 25 {
            return "moon.stars"
        }
        if cloudCover <= 65 {
            return "cloud.moon"
        }
        return "cloud"
    }

    private func weatherColor(_ note: StargazingNote) -> Color {
        guard let cloudCover = note.cloudCoverPercent else {
            return .white.opacity(0.48)
        }
        if cloudCover <= 25 {
            return MissionTheme.scienceGreen
        }
        if cloudCover <= 65 {
            return Color(red: 1.0, green: 0.72, blue: 0.30)
        }
        return .white.opacity(0.48)
    }

    @ViewBuilder
    private var scienceTransmissionSection: some View {
        if let transmission = model.scienceTransmission {
            ScienceTransmissionCard(transmission: transmission)
        } else if model.scienceDataState.isLoading {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(MissionTheme.scienceGreen)

                Text("Listening for a trustworthy science transmission…")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background(.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 18))
        } else if case .noNotableItem = model.scienceDataState {
            Label(
                "No notable science signal selected today. Zorp refuses to pad the bulletin.",
                systemImage: "antenna.radiowaves.left.and.right.slash"
            )
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.58))
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        } else if case .failed(let message) = model.scienceDataState {
            Label(message, systemImage: "wifi.exclamationmark")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.58))
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var footer: some View {
        HStack {
            Button {
                model.toggleQuietMode()
            } label: {
                Label(
                    model.isQuietMode ? "Quiet Mode On" : "Quiet Mode",
                    systemImage: model.isQuietMode ? "moon.fill" : "moon"
                )
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(
                    model.isQuietMode
                        ? MissionTheme.accent
                        : .white.opacity(0.80)
                )
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                model.refreshDailyData()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.68))
            }
            .buttonStyle(.plain)
            .disabled(
                model.launchDataState.isLoading
                    || model.scienceDataState.isLoading
                    || model.stargazingDataState.isLoading
            )
            .help("Refresh launch, science, and stargazing data")

            Text("\(model.missions.count) \(model.launchDataState.shortLabel)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.48))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 15)
        .background(.black.opacity(0.14))
    }

    private var panelBackground: some View {
        ZStack {
            panelShape
                .fill(
                    Color(red: 0.045, green: 0.055, blue: 0.12)
                        .opacity(0.80)
                )

            panelShape
                .fill(
                    RadialGradient(
                        colors: [
                            MissionTheme.accent.opacity(0.16),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 5,
                        endRadius: 360
                    )
                )
        }
    }
}

private struct ScienceTransmissionCard: View {
    let transmission: ScienceTransmission

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("DAILY TRANSMISSION", systemImage: "wave.3.right")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(MissionTheme.scienceGreen)

                Spacer()

                Text(transmission.publishedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }

            Text(transmission.title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            Text(transmission.summary)
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.white.opacity(0.76))
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text(transmission.source.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.52))

                Spacer()

                Link(destination: transmission.url) {
                    Label("Read source", systemImage: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(MissionTheme.scienceGreen)
                }
                .buttonStyle(.plain)
            }

            Text("“Your scientists remain alarmingly competent.”")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .italic()
                .foregroundStyle(MissionTheme.scienceGreen.opacity(0.88))
        }
        .padding(15)
        .background(
            MissionTheme.scienceGreen.opacity(0.07),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(MissionTheme.scienceGreen.opacity(0.18), lineWidth: 1)
        }
    }
}

private struct MissionCard: View {
    let mission: Mission

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 11) {
                ProviderLogoBadge(
                    provider: mission.provider,
                    assetName: mission.resolvedProviderLogoAssetName
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(mission.provider.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.9)
                        .foregroundStyle(.white.opacity(0.50))
                    Text(mission.rocket)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(MissionTheme.accent.opacity(0.96))
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(mission.time.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(
                        TimeZone.current.localizedName(
                            for: .shortStandard,
                            locale: .current
                        ) ?? TimeZone.current.identifier
                    )
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.46))
                }
            }

            HStack(alignment: .center) {
                Text(mission.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Spacer(minLength: 8)

                Text(mission.status.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(MissionTheme.accentBlue)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        MissionTheme.accentBlue.opacity(0.12),
                        in: Capsule()
                    )
            }

            Label(mission.location, systemImage: "mappin.and.ellipse")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.64))

            Text(mission.summary)
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.white.opacity(0.76))
                .fixedSize(horizontal: false, vertical: true)

            WeatherReadinessView(
                probability: mission.weatherGoProbability,
                concerns: mission.weatherConcerns
            )
        }
        .padding(15)
        .background(.black.opacity(0.17), in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct ProviderLogoBadge: View {
    let provider: String
    let assetName: String?

    private var logoImage: NSImage? {
        guard let assetName else {
            return nil
        }

        if let url = Bundle.main.url(
                forResource: assetName,
                withExtension: nil,
                subdirectory: "CompanyLogos"
        ) {
            return NSImage(contentsOf: url)
        }

        #if DEBUG
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return NSImage(
            contentsOf: sourceRoot
                .appendingPathComponent("assets/CompanyLogos")
                .appendingPathComponent(assetName)
        )
        #else
        return nil
        #endif
    }

    private var initials: String {
        provider
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map(String.init)
            .joined()
            .uppercased()
    }

    private var logoBackground: Color {
        assetName == "BlueOrigin.png"
            ? Color(red: 0.035, green: 0.16, blue: 0.27)
            : .white
    }

    var body: some View {
        ZStack {
            if logoImage != nil {
                Circle()
                    .fill(logoBackground)
            } else {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                MissionTheme.accent,
                                MissionTheme.accentBlue
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            if let logoImage {
                Image(nsImage: logoImage)
                    .resizable()
                    .scaledToFit()
                    .padding(5)
                    .clipShape(Circle())
            } else {
                Text(initials)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 38, height: 38)
        .overlay {
            Circle()
                .stroke(.white.opacity(0.30), lineWidth: 1)
        }
        .accessibilityLabel("\(provider) logo")
    }
}

private struct WeatherReadinessView: View {
    let probability: Int?
    let concerns: String?

    private var scoreColor: Color {
        guard let probability else { return .white.opacity(0.45) }
        if probability >= 70 { return Color(red: 0.38, green: 0.86, blue: 0.72) }
        if probability >= 40 { return Color(red: 1.0, green: 0.72, blue: 0.30) }
        return Color(red: 1.0, green: 0.40, blue: 0.48)
    }

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 4)

                if let probability {
                    Circle()
                        .trim(from: 0, to: Double(probability) / 100)
                        .stroke(
                            scoreColor,
                            style: StrokeStyle(
                                lineWidth: 4,
                                lineCap: .round
                            )
                        )
                        .rotationEffect(.degrees(-90))
                }

                Text(probability.map { "\($0)%" } ?? "—")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text("WEATHER GO PROBABILITY")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(scoreColor)
                Text(
                    concerns?.isEmpty == false
                        ? concerns!
                        : probability == nil
                            ? "Not published for this launch"
                            : "Published estimate — not the final launch decision"
                )
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.white.opacity(0.56))
            }

            Spacer()
        }
        .padding(.top, 2)
    }
}
