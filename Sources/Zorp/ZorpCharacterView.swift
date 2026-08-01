import AppKit
import SwiftUI

struct ZorpCharacterView: View {
    let mood: PetMood

    @State private var blinking = false
    @State private var floating = false
    @State private var antennaSwing = false
    @State private var idleTilt = 0.0
    @State private var lookOffset = 0.0
    @State private var stretch = 1.0
    @State private var starPulse = false
    @State private var moonDrift = false

    private var artworkImage: NSImage? {
        if let url = Bundle.main.url(
            forResource: "zorp-jelly-base-v2",
            withExtension: "png",
            subdirectory: "Zorp"
        ) {
            return NSImage(contentsOf: url)
        }

        #if DEBUG
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let developmentURL = sourceRoot
            .appendingPathComponent("assets/Zorp/zorp-jelly-base-v2.png")
        return NSImage(contentsOf: developmentURL)
        #else
        return nil
        #endif
    }

    private var isStill: Bool {
        mood == .quiet || mood == .sleepy
    }

    private var floatDistance: CGFloat {
        switch mood {
        case .launchImminent:
            return 7
        case .launchSoon, .delighted, .transmission:
            return 5
        case .quiet, .sleepy:
            return 0
        default:
            return 3
        }
    }

    private var antennaAmplitude: Double {
        switch mood {
        case .launchImminent:
            return 10
        case .launchSoon:
            return 7
        case .transmission:
            return 6
        case .launchToday, .delighted:
            return 4
        case .concerned:
            return 2
        case .quiet, .sleepy:
            return 0
        case .curious, .content:
            return 2.5
        }
    }

    private var antennaColor: Color {
        switch mood {
        case .launchImminent:
            return Color(red: 1.0, green: 0.88, blue: 0.34)
        case .launchSoon:
            return Color(red: 0.45, green: 0.92, blue: 1.0)
        case .transmission:
            return Color(red: 0.45, green: 1.0, blue: 0.70)
        case .concerned:
            return Color(red: 1.0, green: 0.60, blue: 0.36)
        case .sleepy, .quiet:
            return Color(red: 0.48, green: 0.74, blue: 0.72)
        default:
            return Color(red: 0.48, green: 0.96, blue: 0.84)
        }
    }

    private var glowStrength: Double {
        switch mood {
        case .launchImminent:
            return 1
        case .launchSoon:
            return 0.78
        case .transmission:
            return 0.84
        case .launchToday:
            return 0.48
        case .concerned:
            return 0.35
        case .curious, .content, .delighted, .sleepy, .quiet:
            return 0
        }
    }

    private var eyeScale: CGFloat {
        switch mood {
        case .launchImminent, .transmission:
            return 1.08
        case .launchSoon, .delighted:
            return 1.04
        default:
            return 1
        }
    }

    private var bodyScale: CGFloat {
        switch mood {
        case .launchImminent:
            return floating ? 1.06 : 1.01
        case .launchSoon, .delighted, .transmission:
            return 1.035
        case .sleepy:
            return 0.98
        default:
            return 1
        }
    }

    private var fieldKitOpacity: Double {
        switch mood {
        case .sleepy:
            return 0.22
        case .quiet:
            return 0.36
        default:
            return 1
        }
    }

    var body: some View {
        ZStack {
            Ellipse()
                .fill(.black.opacity(mood == .sleepy ? 0.20 : 0.14))
                .frame(width: mood == .sleepy ? 76 : 64, height: 11)
                .blur(radius: 3)
                .offset(y: 53)

            character
                .offset(
                    y: 10 + (
                        floating && !isStill
                            ? -floatDistance
                            : 2
                    )
                )
                .scaleEffect(
                    x: (2 - stretch) * bodyScale,
                    y: stretch * bodyScale,
                    anchor: .bottom
                )
                .rotationEffect(.degrees(idleTilt))
        }
        .onAppear {
            beginContinuousAnimations()
        }
        .task {
            await blinkLoop()
        }
        .task {
            await idleMotionLoop()
        }
        .task {
            await antennaMotionLoop()
        }
        .animation(.easeInOut(duration: 0.25), value: mood)
    }

    private var character: some View {
        ZStack {
            antennas

            if let artworkImage {
                Image(nsImage: artworkImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 118, height: 106)
                    .offset(y: 5)
                    .opacity(mood == .sleepy ? 0.65 : 0.88)
                    .saturation(mood == .quiet ? 0.58 : 1)
                    .brightness(mood == .sleepy ? -0.10 : 0)
            } else {
                JellyFallbackBody()
                    .fill(Color(red: 0.48, green: 0.96, blue: 0.78))
                    .frame(width: 114, height: 96)
                    .offset(y: 8)
            }

            CosmicFieldMarks(
                pulse: starPulse,
                opacity: fieldKitOpacity
            )

            face

            HolographicMoon(
                drift: moonDrift,
                opacity: fieldKitOpacity
            )
            .offset(x: 47, y: -34)

            if mood == .sleepy {
                Text("z")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .offset(x: 48, y: -24)
            }
        }
        .frame(width: 124, height: 116)
    }

    private var antennas: some View {
        ZStack {
            JellyAntenna(
                color: antennaColor,
                glowStrength: glowStrength,
                showsSignalRing: mood == .transmission
            )
            .rotationEffect(
                .degrees(-10 + (antennaSwing ? -antennaAmplitude : antennaAmplitude)),
                anchor: .bottom
            )
            .offset(x: -18, y: -35)

            JellyAntenna(
                color: antennaColor,
                glowStrength: glowStrength,
                showsSignalRing: mood == .transmission
            )
            .scaleEffect(x: -1)
            .rotationEffect(
                .degrees(10 + (antennaSwing ? antennaAmplitude : -antennaAmplitude)),
                anchor: .bottom
            )
            .offset(x: 18, y: -35)
        }
    }

    private var face: some View {
        ZStack {
            if mood == .sleepy {
                HStack(spacing: 25) {
                    ClosedJellyEye()
                    ClosedJellyEye()
                }
                .offset(y: 8)
            } else {
                HStack(spacing: 25) {
                    JellyEye(
                        isBlinking: blinking,
                        lookOffset: lookOffset,
                        concernedSide: mood == .concerned ? -1 : 0
                    )
                    JellyEye(
                        isBlinking: blinking,
                        lookOffset: lookOffset,
                        concernedSide: mood == .concerned ? 1 : 0
                    )
                }
                .scaleEffect(eyeScale)
                .offset(y: 8)
            }

            HStack(spacing: 43) {
                Ellipse()
                    .fill(Color.pink.opacity(cheekOpacity))
                    .frame(width: 7, height: 4)
                    .blur(radius: 0.7)
                Ellipse()
                    .fill(Color.pink.opacity(cheekOpacity))
                    .frame(width: 7, height: 4)
                    .blur(radius: 0.7)
            }
            .offset(y: 21)

            ZorpMouth(mood: mood)
                .stroke(
                    Color(red: 0.035, green: 0.08, blue: 0.10),
                    style: StrokeStyle(
                        lineWidth: 1.55,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .frame(width: 17, height: 9)
                .offset(y: 15)
        }
    }

    private var cheekOpacity: Double {
        switch mood {
        case .delighted, .transmission, .launchSoon, .launchImminent:
            return 0.48
        case .sleepy:
            return 0.16
        case .quiet:
            return 0.13
        case .concerned:
            return 0.22
        default:
            return 0.30
        }
    }

    private func beginContinuousAnimations() {
        withAnimation(
            .easeInOut(duration: 1.65)
                .repeatForever(autoreverses: true)
        ) {
            floating = true
        }

        withAnimation(
            .easeInOut(duration: 2.6)
                .repeatForever(autoreverses: true)
        ) {
            starPulse = true
        }

        withAnimation(
            .easeInOut(duration: 3.4)
                .repeatForever(autoreverses: true)
        ) {
            moonDrift = true
        }
    }

    private func blinkLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(
                for: .seconds(Double.random(in: 10.0...16.0))
            )
            guard !Task.isCancelled else { return }
            guard mood != .sleepy else { continue }

            await MainActor.run {
                withAnimation(.easeOut(duration: 0.07)) {
                    blinking = true
                }
            }
            try? await Task.sleep(for: .milliseconds(125))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeIn(duration: 0.10)) {
                    blinking = false
                }
            }
        }
    }

    private func antennaMotionLoop() async {
        while !Task.isCancelled {
            let delay: Double
            switch mood {
            case .launchImminent:
                delay = 0.28
            case .launchSoon, .transmission:
                delay = 0.48
            case .launchToday, .delighted:
                delay = 0.8
            default:
                delay = 2.8
            }
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            guard !isStill else { continue }

            await MainActor.run {
                withAnimation(
                    .spring(
                        response: min(delay, 0.55),
                        dampingFraction: 0.58
                    )
                ) {
                    antennaSwing.toggle()
                }
            }
        }
    }

    private func idleMotionLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(
                for: .seconds(Double.random(in: 4.2...7.4))
            )
            guard !Task.isCancelled else { return }
            guard !isStill else { continue }

            let direction = Bool.random() ? 1.0 : -1.0
            await MainActor.run {
                withAnimation(
                    .spring(response: 0.42, dampingFraction: 0.62)
                ) {
                    idleTilt = mood == .launchImminent
                        ? 2.5 * direction
                        : 4.2 * direction
                    lookOffset = 2.2 * direction
                    stretch = mood == .launchImminent ? 1.08 : 1.04
                }
            }

            try? await Task.sleep(for: .milliseconds(780))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(
                    .spring(response: 0.50, dampingFraction: 0.70)
                ) {
                    idleTilt = 0
                    lookOffset = 0
                    stretch = 1
                }
            }
        }
    }
}

private struct CosmicFieldMarks: View {
    let pulse: Bool
    let opacity: Double

    private let stars: [CosmicStar] = [
        // Crown zigzag — kept above the eyes.
        .init(x: 18, y: 15, size: 1.2, brightness: 0.46, glow: 0.8),
        .init(x: 28, y: 6, size: 2.6, brightness: 0.98, glow: 3.2, isCool: true),
        .init(x: 38, y: 14, size: 1.5, brightness: 0.66, glow: 1.2),
        .init(x: 49, y: 5, size: 2.0, brightness: 0.86, glow: 2.2),
        .init(x: 60, y: 14, size: 1.1, brightness: 0.42, glow: 0.7),

        // Left-side hook.
        .init(x: 6, y: 22, size: 2.3, brightness: 0.94, glow: 3.0, isCool: true),
        .init(x: 12, y: 28, size: 1.3, brightness: 0.58, glow: 1.0),
        .init(x: 8, y: 36, size: 1.7, brightness: 0.72, glow: 1.4),
        .init(x: 14, y: 43, size: 1.0, brightness: 0.38, glow: 0.6),
        .init(x: 9, y: 50, size: 2.7, brightness: 1.0, glow: 3.6, isCool: true),

        // Right-side diamond.
        .init(x: 72, y: 21, size: 1.3, brightness: 0.54, glow: 0.9),
        .init(x: 81, y: 29, size: 2.2, brightness: 0.88, glow: 2.5),
        .init(x: 75, y: 38, size: 1.4, brightness: 0.64, glow: 1.1),
        .init(x: 68, y: 30, size: 2.5, brightness: 0.96, glow: 3.1, isCool: true),

        // Low sweeping chain — kept below the mouth.
        .init(x: 18, y: 54, size: 1.1, brightness: 0.40, glow: 0.6),
        .init(x: 29, y: 63, size: 2.0, brightness: 0.82, glow: 2.0),
        .init(x: 41, y: 56, size: 1.5, brightness: 0.60, glow: 1.1),
        .init(x: 53, y: 64, size: 2.9, brightness: 1.0, glow: 3.8, isCool: true),
        .init(x: 66, y: 55, size: 1.2, brightness: 0.45, glow: 0.7),
        .init(x: 76, y: 62, size: 2.1, brightness: 0.84, glow: 2.2),

        // Unconnected deep-field points around the perimeter.
        .init(x: 7, y: 11, size: 0.9, brightness: 0.34, glow: 0.5),
        .init(x: 78, y: 9, size: 1.8, brightness: 0.76, glow: 1.8, isCool: true),
        .init(x: 4, y: 59, size: 1.0, brightness: 0.36, glow: 0.5),
        .init(x: 82, y: 50, size: 1.4, brightness: 0.56, glow: 0.9)
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ConstellationLines()
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.18),
                            Color(red: 0.66, green: 0.96, blue: 1.0)
                                .opacity(0.44),
                            Color.white.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(
                        lineWidth: 0.55,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )

            ForEach(Array(stars.enumerated()), id: \.offset) { _, star in
                Circle()
                    .fill(
                        star.isCool
                            ? Color(red: 0.68, green: 0.96, blue: 1.0)
                            : .white
                    )
                    .frame(width: star.size, height: star.size)
                    .opacity(star.brightness)
                    .shadow(
                        color: (star.isCool ? Color.cyan : .white)
                            .opacity(star.brightness * 0.82),
                        radius: star.glow * (pulse ? 1.35 : 0.72)
                    )
                    .position(x: star.x, y: star.y)
            }
        }
        .frame(width: 84, height: 66)
        .offset(y: 8)
        .opacity(opacity * (pulse ? 0.92 : 0.62))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct CosmicStar {
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let brightness: Double
    let glow: CGFloat
    var isCool = false
}

private struct ConstellationLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 18, y: 15))
        path.addLine(to: CGPoint(x: 28, y: 6))
        path.addLine(to: CGPoint(x: 38, y: 14))
        path.addLine(to: CGPoint(x: 49, y: 5))
        path.addLine(to: CGPoint(x: 60, y: 14))

        path.move(to: CGPoint(x: 6, y: 22))
        path.addLine(to: CGPoint(x: 12, y: 28))
        path.addLine(to: CGPoint(x: 8, y: 36))
        path.addLine(to: CGPoint(x: 14, y: 43))
        path.addLine(to: CGPoint(x: 9, y: 50))

        path.move(to: CGPoint(x: 72, y: 21))
        path.addLine(to: CGPoint(x: 81, y: 29))
        path.addLine(to: CGPoint(x: 75, y: 38))
        path.addLine(to: CGPoint(x: 68, y: 30))
        path.closeSubpath()

        path.move(to: CGPoint(x: 18, y: 54))
        path.addLine(to: CGPoint(x: 29, y: 63))
        path.addLine(to: CGPoint(x: 41, y: 56))
        path.addLine(to: CGPoint(x: 53, y: 64))
        path.addLine(to: CGPoint(x: 66, y: 55))
        path.addLine(to: CGPoint(x: 76, y: 60))
        return path
    }
}

private struct HolographicMoon: View {
    let drift: Bool
    let opacity: Double

    var body: some View {
        ZStack {
            Ellipse()
                .stroke(
                    Color(red: 0.72, green: 0.55, blue: 1.0)
                        .opacity(0.60),
                    lineWidth: 0.65
                )
                .frame(width: 23, height: 7)
                .rotationEffect(.degrees(drift ? 8 : -8))

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            .white,
                            Color(red: 0.76, green: 0.68, blue: 1.0),
                            Color(red: 0.46, green: 0.72, blue: 1.0)
                                .opacity(0.42)
                        ],
                        center: .topLeading,
                        startRadius: 0.5,
                        endRadius: 8
                    )
                )
                .frame(width: 13, height: 13)
                .overlay(alignment: .topLeading) {
                    Circle()
                        .fill(.white.opacity(0.56))
                        .frame(width: 2.2, height: 2.2)
                        .offset(x: 3, y: 3)
                }
                .shadow(
                    color: Color(red: 0.66, green: 0.58, blue: 1.0)
                        .opacity(0.82),
                    radius: 5
                )
        }
        .offset(y: drift ? -2 : 2)
        .opacity(opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct JellyAntenna: View {
    let color: Color
    let glowStrength: Double
    let showsSignalRing: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.70),
                            color.opacity(0.78),
                            Color.cyan.opacity(0.42)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 3.5, height: 25)
                .overlay {
                    Capsule()
                        .stroke(.white.opacity(0.42), lineWidth: 0.6)
                }
                .offset(y: 7)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            .white.opacity(0.96),
                            color,
                            color.opacity(0.60)
                        ],
                        center: .topLeading,
                        startRadius: 1,
                        endRadius: 9
                    )
                )
                .frame(width: 9, height: 9)
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.64), lineWidth: 1)
                }
                .shadow(
                    color: color.opacity(glowStrength),
                    radius: 3 + glowStrength * 6
                )
                .overlay {
                    if showsSignalRing {
                        Circle()
                            .stroke(color.opacity(0.36), lineWidth: 1)
                            .scaleEffect(1.65)
                    }
                }
        }
        .frame(width: 18, height: 36)
    }
}

private struct JellyEye: View {
    let isBlinking: Bool
    let lookOffset: Double
    let concernedSide: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.015, green: 0.025, blue: 0.05),
                            Color(red: 0.04, green: 0.08, blue: 0.12)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 12, height: 12)
                .overlay {
                    Circle()
                        .stroke(
                            Color(red: 0.34, green: 0.78, blue: 0.96)
                                .opacity(isBlinking ? 0 : 0.30),
                            lineWidth: 0.75
                        )
                }

            Circle()
                .fill(.white.opacity(isBlinking ? 0 : 0.94))
                .frame(width: 3, height: 3)
                .offset(x: -2.4 + lookOffset * 0.55, y: -2.5)

            Ellipse()
                .fill(Color.cyan.opacity(isBlinking ? 0 : 0.35))
                .frame(width: 4.2, height: 1.6)
                .offset(y: 3.5)
        }
        .scaleEffect(y: isBlinking ? 0.10 : 1)
        .rotationEffect(.degrees(concernedSide * 5))
        .shadow(color: .white.opacity(0.15), radius: 1)
    }
}

private struct ClosedJellyEye: View {
    var body: some View {
        ClosedEyeShape()
            .stroke(
                Color(red: 0.03, green: 0.08, blue: 0.10),
                style: StrokeStyle(lineWidth: 1.55, lineCap: .round)
            )
            .frame(width: 11, height: 5)
    }
}

private struct ClosedEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - 1, y: rect.midY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}

private struct ZorpMouth: Shape {
    let mood: PetMood

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch mood {
        case .delighted, .transmission, .launchSoon, .launchImminent:
            path.move(to: CGPoint(x: 2, y: 2))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - 2, y: 2),
                control: CGPoint(x: rect.midX, y: rect.maxY)
            )
        case .concerned:
            path.move(to: CGPoint(x: 4, y: rect.maxY - 2))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - 4, y: rect.maxY - 2),
                control: CGPoint(x: rect.midX, y: 1)
            )
        case .sleepy:
            path.move(to: CGPoint(x: 5, y: rect.midY))
            path.addLine(
                to: CGPoint(x: rect.maxX - 5, y: rect.midY)
            )
        case .content, .launchToday:
            path.move(to: CGPoint(x: 4, y: 4))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - 4, y: 4),
                control: CGPoint(x: rect.midX, y: rect.maxY - 1)
            )
        case .curious, .quiet:
            path.move(to: CGPoint(x: 3.5, y: rect.midY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - 3.5, y: rect.midY),
                control: CGPoint(x: rect.midX, y: rect.maxY - 2)
            )
        }
        return path
    }
}

private struct JellyFallbackBody: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY * 0.78),
            control1: CGPoint(x: rect.maxX * 0.85, y: rect.minY),
            control2: CGPoint(x: rect.maxX * 0.82, y: rect.maxY * 0.55)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY * 0.78),
            control: CGPoint(x: rect.midX, y: rect.maxY * 1.08)
        )
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.maxX * 0.18, y: rect.maxY * 0.55),
            control2: CGPoint(x: rect.maxX * 0.15, y: rect.minY)
        )
        return path
    }
}
