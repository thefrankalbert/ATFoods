// Packages/Features/Auth/Sources/Auth/OnboardingView.swift
import SwiftUI
import DesignSystem

// MARK: - Data model

private struct OnboardingSlide {
    let id: Int
    let imageName: String   // bundled: onboarding works offline
    let tag: String
    let title: String
    let titleItalic: String
    let body: String
}

// Photos: Unsplash License (free commercial use, no attribution required), cropped to 1320x2868.
// 1: Keesha's Kitchen (unsplash.com/photos/b4Ht8TQ1JGo) · 2: VK bro (al9eh9QkdPA) · 3: Victoria Shes (UC0HZdUitWY)
private let slides: [OnboardingSlide] = [
    OnboardingSlide(id: 0,
        imageName: "onboarding-1",
        tag: "Pour les restaurateurs",
        title: "Publiez vos plats",
        titleItalic: "en 2 gestes.",
        body: "Une photo, un nom, un prix : votre carte en ligne en moins d'une minute."),
    OnboardingSlide(id: 1,
        imageName: "onboarding-2",
        tag: "Photo guidée",
        title: "Photographiez",
        titleItalic: "comme un pro.",
        body: "L'appli vous guide : angle, lumière, cadrage."),
    OnboardingSlide(id: 2,
        imageName: "onboarding-3",
        tag: "Carte numérique",
        title: "Votre menu,",
        titleItalic: "toujours à jour.",
        body: "Changez un prix ou marquez un plat épuisé en un geste, en temps réel."),
]

// MARK: - Local scale button style (ATFScaleButtonStyle is internal to DesignSystem)

private struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeInOut(duration: 0.18), value: configuration.isPressed)
    }
}

// MARK: - OnboardingView

public struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var currentIndex = 0
    @State private var kenBurnsScale: CGFloat = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    public var body: some View {
        // Content respects the safe area (status bar, iPad window controls); only the photo bleeds to the edges.
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            slideContent
        }
        .background { backdrop.ignoresSafeArea() }
        // Swipe between slides, like any onboarding.
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            if value.translation.width < -50 { advanceSlide() }
            else if value.translation.width > 50, currentIndex > 0 {
                withAnimation(.easeInOut(duration: 0.3)) { currentIndex -= 1 }
            }
        })
        .statusBarHidden()
    }

    private var backdrop: some View {
        ZStack {
            Color.atfMedia
                .overlay {
                    if let path = Bundle.module.path(forResource: slides[currentIndex].imageName, ofType: "jpg"),
                       let image = UIImage(contentsOfFile: path) {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .clipped()
                .scaleEffect(kenBurnsScale)
                .animation(reduceMotion ? nil : .linear(duration: 8).repeatForever(autoreverses: true), value: kenBurnsScale)
                .id(currentIndex)
                .onAppear { if !reduceMotion { kenBurnsScale = 1.08 } }

            // Scrims sized to the screen: the text sits on busy food photos and must stay readable.
            // Top scrim is denser and holds longer: "Passer" and the wordmark stay at 4.5:1 or more on any photo.
            LinearGradient(stops: [.init(color: Color.atfMedia.opacity(0.72), location: 0),
                                   .init(color: Color.atfMedia.opacity(0.55), location: 0.10),
                                   .init(color: .clear, location: 0.26),
                                   .init(color: .clear, location: 0.42),
                                   .init(color: Color.atfMedia.opacity(0.65), location: 0.72),
                                   .init(color: Color.atfMedia.opacity(0.92), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Top bar

    private var topBar: some View {
        VStack(spacing: 12) {
            HStack {
                ATFWordmark(size: 22, color: Color.atfOnMedia)
                Spacer()
                Button { onFinish() } label: {
                    Text("Passer")
                        .font(.atfSubhead)
                        .foregroundStyle(Color.atfOnMedia)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            // Progress bar
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i == currentIndex ? Color.atfOnMedia : Color.atfOnMedia.opacity(0.3))
                        .frame(height: 3)
                        .animation(.easeInOut(duration: 0.3), value: currentIndex)
                }
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Slide content

    private var slideContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Tag pill
            Text(slides[currentIndex].tag.uppercased())
                .font(.atfOverline)
                .tracking(1.0)
                .foregroundStyle(Color.atfOnMedia)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.atfOnMedia.opacity(0.2))
                .clipShape(Capsule())

            // Title with italic accent (system serif: New York)
            Group {
                Text(slides[currentIndex].title + " ")
                    .font(.system(.largeTitle, design: .serif, weight: .medium))
                + Text(slides[currentIndex].titleItalic)
                    .font(.system(.largeTitle, design: .serif, weight: .medium).italic())
                    .foregroundColor(Color.atfOnMedia.opacity(0.75))
            }
            .foregroundStyle(Color.atfOnMedia)

            // Body
            Text(slides[currentIndex].body)
                .font(.callout)
                .foregroundStyle(Color.atfOnMedia.opacity(0.8))
                .lineSpacing(4)

            Spacer().frame(height: 8)

            // Dots + CTA
            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(i == currentIndex ? Color.atfOnMedia : Color.atfOnMedia.opacity(0.3))
                            .frame(width: i == currentIndex ? 8 : 6,
                                   height: i == currentIndex ? 8 : 6)
                            .animation(.spring(response: 0.3), value: currentIndex)
                    }
                }
                Spacer()
                ctaButton
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 48)
    }

    // MARK: - CTA button

    private var ctaButton: some View {
        Button {
            advanceSlide()
        } label: {
            HStack(spacing: 8) {
                Text(currentIndex < 2 ? "Continuer" : "Commencer")
                    .font(.atfBodyStr)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title3)
            }
            .foregroundStyle(Color.atfText1)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(Color.atfBg)   // Ivory on the dark photo: Slate would disappear
            .clipShape(Capsule())
        }
        .buttonStyle(ScaleButtonStyle())
    }

    // MARK: - Helpers

    private func advanceSlide() {
        if currentIndex < 2 {
            withAnimation(.easeInOut(duration: 0.3)) { currentIndex += 1 }
        } else {
            onFinish()
        }
    }
}

// Previews use DEBUG-only demo data (MockNetworking, .mocks): never compiled into Release.
#if DEBUG
// MARK: - Preview

#Preview("OnboardingView") {
    OnboardingView {}
}
#endif
