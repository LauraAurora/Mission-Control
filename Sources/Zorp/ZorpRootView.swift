import SwiftUI

struct ZorpRootView: View {
    @ObservedObject var model: PetModel

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if model.isMissionPanelVisible {
                MissionPanelView(model: model)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.92, anchor: .bottomTrailing)
                                .combined(with: .opacity),
                            removal: .opacity
                        )
                    )
            } else {
                CompactPetView(model: model)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            .spring(response: 0.34, dampingFraction: 0.82),
            value: model.isMissionPanelVisible
        )
        .background(Color.clear)
        .contextMenu {
            Button(model.isMissionPanelVisible ? "Hide Missions" : "Today’s Missions") {
                model.toggleMissionPanel()
            }
            Button(model.isQuietMode ? "Turn Off Quiet Mode" : "Quiet Mode") {
                model.toggleQuietMode()
            }
            Divider()
            Button("Quit Zorp") {
                model.quit()
            }
        }
    }
}

private struct CompactPetView: View {
    @ObservedObject var model: PetModel
    @State private var pacing = false

    var body: some View {
        VStack(spacing: 2) {
            if !model.isSleeping {
                SpeechBubble(text: model.speech, quiet: model.isQuietMode)
                    .frame(height: 62)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            ZorpCharacterView(mood: model.mood)
                .frame(width: 126, height: 116)
                .offset(
                    x: pacing && !model.isQuietMode && !model.isSleeping
                        ? 12
                        : -12
                )
                .onTapGesture {
                    model.handlePetTap()
                }
                .help(
                    model.isSleeping
                        ? "Click to wake Zorp"
                        : "Click Zorp to see today’s missions"
                )
                .accessibilityLabel("Zorp the alien")
                .accessibilityHint(
                    model.isSleeping
                        ? "Click to wake Zorp."
                        : "Click to see today’s missions."
                )
        }
        .padding(8)
        .contentShape(Rectangle())
        .animation(
            .easeInOut(duration: 0.25),
            value: model.isSleeping
        )
        .onAppear {
            withAnimation(
                .easeInOut(duration: 3.8)
                .repeatForever(autoreverses: true)
            ) {
                pacing = true
            }
        }
    }
}

struct SpeechBubble: View {
    let text: String
    let quiet: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(Color(red: 0.08, green: 0.12, blue: 0.15))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(quiet ? 0.45 : 0.60))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
            )
            .overlay(alignment: .bottom) {
                BubbleTail()
                    .fill(.white.opacity(quiet ? 0.45 : 0.60))
                    .frame(width: 16, height: 9)
                    .offset(y: 9)
            }
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
