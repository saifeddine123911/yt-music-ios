import SwiftUI

enum Brand {
    static let red = Color(red: 0.80, green: 0.15, blue: 0.10)
    static let mid = Color(red: 0.62, green: 0.08, blue: 0.06)
    static let deep = Color(red: 0.38, green: 0.03, blue: 0.03)
    static let glow = Color(red: 1.0, green: 0.30, blue: 0.22)
    static let night = Color(red: 0.22, green: 0.02, blue: 0.03)

    static var background: LinearGradient {
        LinearGradient(colors: [red, mid, deep], startPoint: .top, endPoint: .bottom)
    }

    static var playerBackground: LinearGradient {
        LinearGradient(colors: [Color(red: 0.70, green: 0.10, blue: 0.08), deep, night], startPoint: .top, endPoint: .bottom)
    }
}

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.9

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat
    var highlighted: Bool

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(highlighted ? 0.24 : 0.13), Color.white.opacity(highlighted ? 0.12 : 0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(highlighted ? 0.4 : 0.13), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, highlighted: Bool = false) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, highlighted: highlighted))
    }
}

struct WaveLogo: View {
    var size: CGFloat
    var animated: Bool = true
    var background: Color = .white
    var waves: Color = Brand.red

    var body: some View {
        Group {
            if animated {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, canvasSize in
                        WaveLogo.draw(in: &context, size: canvasSize, time: time, background: background, waves: waves)
                    }
                }
            } else {
                Canvas { context, canvasSize in
                    WaveLogo.draw(in: &context, size: canvasSize, time: 0.3, background: background, waves: waves)
                }
            }
        }
        .frame(width: size, height: size)
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double, background: Color, waves: Color) {
        let rect = CGRect(origin: .zero, size: size)
        let circle = Path(ellipseIn: rect)
        context.fill(circle, with: .color(background))
        context.clip(to: circle)
        let width = size.width
        let height = size.height
        let bands = 5
        for index in 1..<bands {
            let norm = Double(index) / Double(bands)
            let curve = sin(norm * Double.pi)
            let baseY = height * CGFloat(norm)
            let thickness = height * 0.105 * CGFloat(0.6 + 0.4 * curve)
            let amplitude = height * 0.055 * CGFloat(curve)
            let wavelength = Double(width * 0.44)
            let phase = time * 1.6 + Double(index) * 0.55
            var path = Path()
            var x: CGFloat = -4
            var first = true
            while x <= width + 4 {
                let angle = Double(x) / wavelength * 2 * Double.pi + phase
                let point = CGPoint(x: x, y: baseY + amplitude * CGFloat(sin(angle)))
                if first {
                    path.move(to: point)
                    first = false
                } else {
                    path.addLine(to: point)
                }
                x += 2
            }
            context.stroke(path, with: .color(waves), style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round))
        }
    }
}

struct GlassSphere: View {
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        Group {
            if animated {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, canvasSize in
                        GlassSphere.draw(in: &context, size: canvasSize, time: time)
                    }
                }
            } else {
                Canvas { context, canvasSize in
                    GlassSphere.draw(in: &context, size: canvasSize, time: 0)
                }
            }
        }
        .frame(width: size, height: size)
        .drawingGroup()
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let inset = size.width * 0.06
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
        let radius = rect.width / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let sphere = Path(ellipseIn: rect)

        let haloRect = rect.insetBy(dx: -radius * 0.12, dy: -radius * 0.12)
        context.fill(
            Path(ellipseIn: haloRect),
            with: .radialGradient(
                Gradient(colors: [Brand.glow.opacity(0.8), Brand.glow.opacity(0)]),
                center: center,
                startRadius: radius * 0.92,
                endRadius: radius * 1.12
            )
        )

        context.fill(
            sphere,
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 1.0, green: 0.45, blue: 0.38),
                    Color(red: 0.86, green: 0.13, blue: 0.09),
                    Color(red: 0.52, green: 0.03, blue: 0.03)
                ]),
                center: CGPoint(x: center.x - radius * 0.25, y: center.y - radius * 0.3),
                startRadius: 0,
                endRadius: radius * 1.25
            )
        )

        var inner = context
        inner.clip(to: sphere)
        for index in 0..<4 {
            let norm = Double(index + 1) / 5.0
            let baseY = rect.minY + rect.height * CGFloat(norm)
            let dy = Double((baseY - center.y) / radius)
            let ring = sqrt(max(0, 1 - dy * dy))
            let halfWidth = radius * CGFloat(ring)
            let amplitude = radius * 0.10 * CGFloat(ring)
            let direction: CGFloat = dy >= 0 ? 1 : -1
            let phase = time * 1.3 + Double(index) * 1.7
            var path = Path()
            var x = center.x - halfWidth - 6
            var first = true
            while x <= center.x + halfWidth + 6 {
                let u = Double((x - center.x) / radius)
                let bulge = radius * 0.10 * CGFloat(1 - u * u) * direction
                let wave = amplitude * CGFloat(sin(u * 4 + phase))
                let point = CGPoint(x: x, y: baseY + bulge + wave)
                if first {
                    path.move(to: point)
                    first = false
                } else {
                    path.addLine(to: point)
                }
                x += 4
            }
            inner.stroke(path, with: .color(Color.white.opacity(0.14)), lineWidth: radius * 0.12)
            inner.stroke(path, with: .color(Color.white.opacity(0.75)), lineWidth: radius * 0.03)
        }

        let highlightRect = CGRect(x: center.x - radius * 0.62, y: center.y - radius * 0.78, width: radius * 0.7, height: radius * 0.38)
        inner.fill(
            Path(ellipseIn: highlightRect),
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0)]),
                center: CGPoint(x: highlightRect.midX, y: highlightRect.midY),
                startRadius: 0,
                endRadius: radius * 0.4
            )
        )

        context.stroke(
            sphere,
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.9), Color.white.opacity(0.15), Color.white.opacity(0.6)]),
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            ),
            lineWidth: radius * 0.02
        )
    }
}

struct PulseRings: View {
    var active: Bool
    var color: Color = .white
    var spread: CGFloat = 0.9

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    let progress = (time / 2.4 + Double(index) / 3.0).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .stroke(color.opacity(active ? 0.55 * (1 - progress) : 0), lineWidth: 1.5)
                        .scaleEffect(1 + CGFloat(progress) * spread)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct EqualizerBars: View {
    var active: Bool
    var color: Color = .white
    var height: CGFloat = 16

    private let speeds: [Double] = [5.1, 7.3, 6.2, 8.4]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { index in
                    let level = active ? 0.3 + 0.7 * abs(sin(time * speeds[index] + Double(index))) : 0.25
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: height * CGFloat(level))
                }
            }
            .frame(height: height, alignment: .bottom)
        }
        .allowsHitTesting(false)
    }
}

struct LiquidProgress: View {
    var value: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let clamped = min(max(value, 0), 1)
                let fill = max(geo.size.width * CGFloat(clamped), 8)
                let shine = CGFloat((time * 0.9).truncatingRemainder(dividingBy: 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.15))
                    Capsule()
                        .fill(LinearGradient(colors: [Color.white.opacity(0.7), Color.white], startPoint: .leading, endPoint: .trailing))
                        .frame(width: fill)
                        .overlay(alignment: .leading) {
                            LinearGradient(colors: [Color.clear, Brand.glow.opacity(0.7), Color.clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 44)
                                .offset(x: shine * (fill + 44) - 44)
                        }
                        .clipShape(Capsule())
                        .shadow(color: Color.white.opacity(0.5), radius: 6)
                        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: clamped)
                }
            }
        }
        .frame(height: 8)
    }
}

struct WaveVisualizer: View {
    var active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                WaveVisualizer.draw(in: &context, size: size, time: time, active: active)
            }
        }
        .frame(height: 46)
        .allowsHitTesting(false)
    }

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double, active: Bool) {
        let middle = Double(size.height) / 2
        let strengths: [Double] = [1.0, 0.7, 0.45]
        let frequencies: [Double] = [2.0, 3.2, 4.6]
        let opacities: [Double] = [0.9, 0.5, 0.3]
        for index in 0..<3 {
            let amplitude = Double(size.height) * 0.42 * strengths[index] * (active ? 1 : 0.1)
            let speed = 2.5 + Double(index)
            var path = Path()
            var x: CGFloat = 0
            var first = true
            while x <= size.width {
                let progress = Double(x / size.width)
                let envelope = sin(progress * Double.pi)
                let angle = progress * 2 * Double.pi * frequencies[index] + time * speed
                let y = middle + amplitude * envelope * sin(angle)
                let point = CGPoint(x: x, y: CGFloat(y))
                if first {
                    path.move(to: point)
                    first = false
                } else {
                    path.addLine(to: point)
                }
                x += 3
            }
            context.stroke(path, with: .color(Color.white.opacity(opacities[index])), lineWidth: index == 0 ? 2.5 : 1.5)
        }
    }
}

struct SeekBar: View {
    var value: Double
    var total: Double
    @Binding var scrub: Double?
    var onStart: () -> Void
    var onEnd: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let shown = scrub ?? value
            let fraction = total > 0 ? min(max(shown / total, 0), 1) : 0
            let dragging = scrub != nil
            let knob: CGFloat = dragging ? 22 : 13
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: dragging ? 10 : 6)
                Capsule()
                    .fill(Color.white)
                    .frame(width: geo.size.width * CGFloat(fraction), height: dragging ? 10 : 6)
                    .shadow(color: Brand.glow, radius: 8)
                Circle()
                    .fill(Color.white)
                    .frame(width: knob, height: knob)
                    .shadow(color: Brand.glow.opacity(0.9), radius: dragging ? 12 : 6)
                    .offset(x: geo.size.width * CGFloat(fraction) - knob / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if scrub == nil {
                            onStart()
                        }
                        let ratio = min(max(gesture.location.x / max(geo.size.width, 1), 0), 1)
                        scrub = Double(ratio) * total
                    }
                    .onEnded { _ in
                        if let final = scrub {
                            onEnd(final)
                        }
                        scrub = nil
                    }
            )
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dragging)
        }
        .frame(height: 30)
    }
}

struct BrandBackdrop: View {
    var animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Brand.background
                RadialGradient(
                    colors: [Brand.glow.opacity(0.45), Color.clear],
                    center: UnitPoint(x: 0.9, y: 0.0),
                    startRadius: 0,
                    endRadius: geo.size.width * 1.1
                )
                GlassSphere(size: geo.size.width * 1.0, animated: animated && !reduceMotion)
                    .position(x: geo.size.width * 0.12, y: geo.size.height * 1.0)
                    .opacity(0.85)
            }
        }
        .ignoresSafeArea()
    }
}
