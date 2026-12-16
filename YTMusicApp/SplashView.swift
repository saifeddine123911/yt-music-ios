import SwiftUI

struct SplashView: View {
    let onFinish: () -> Void

    @State private var sphereUp = false
    @State private var logoIn = false
    @State private var ringsOn = false
    @State private var textIn = false
    @State private var glowOn = false

    private let letters = Array("MY MUSIC")

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Brand.background
                RadialGradient(
                    colors: [Brand.glow.opacity(glowOn ? 0.6 : 0.0), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.38),
                    startRadius: 0,
                    endRadius: geo.size.width * 0.9
                )
                GlassSphere(size: geo.size.width * 1.1)
                    .position(
                        x: geo.size.width / 2,
                        y: geo.size.height + (sphereUp ? geo.size.width * 0.08 : geo.size.width * 0.75)
                    )
                VStack(spacing: 26) {
                    ZStack {
                        PulseRings(active: ringsOn, spread: 1.2)
                            .frame(width: 128, height: 128)
                        WaveLogo(size: 120)
                            .scaleEffect(logoIn ? 1 : 0.2)
                            .rotationEffect(.degrees(logoIn ? 0 : -120))
                            .opacity(logoIn ? 1 : 0)
                            .shadow(color: Color.black.opacity(0.25), radius: 20, x: 0, y: 12)
                    }
                    VStack(spacing: 8) {
                        HStack(spacing: 1) {
                            ForEach(Array(letters.enumerated()), id: \.offset) { index, letter in
                                Text(String(letter))
                                    .font(.system(size: 42, weight: .heavy))
                                    .fontWidth(.expanded)
                                    .foregroundStyle(.white)
                                    .opacity(textIn ? 1 : 0)
                                    .offset(y: textIn ? 0 : 22)
                                    .blur(radius: textIn ? 0 : 8)
                                    .animation(.spring(response: 0.55, dampingFraction: 0.7).delay(Double(index) * 0.05), value: textIn)
                            }
                        }
                        Text("listen · download · feel")
                            .font(.footnote.weight(.medium))
                            .tracking(3)
                            .foregroundStyle(.white.opacity(0.8))
                            .opacity(textIn ? 1 : 0)
                            .animation(.easeOut(duration: 0.6).delay(0.5), value: textIn)
                    }
                }
                .position(x: geo.size.width / 2, y: geo.size.height * 0.4)
            }
        }
        .ignoresSafeArea()
        .task {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.8)) {
                sphereUp = true
                glowOn = true
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
            withAnimation(.spring(response: 0.75, dampingFraction: 0.6)) {
                logoIn = true
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            ringsOn = true
            textIn = true
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            onFinish()
        }
    }
}
