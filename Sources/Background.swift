import SwiftUI

/// Slow drifting theme light, small stars and layered waves.
struct LivingBackground: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.colorScheme) var scheme
    @Environment(\.scenePhase) var phase
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let first: Color = settings.theme.startColor
        let second: Color = settings.theme.endColor
        let dark: Bool = scheme == .dark
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || phase != .active)) { timeline in
            Canvas { context, size in
                let t: Double = timeline.date.timeIntervalSinceReferenceDate
                glow(context, size, first, x: 0.15 + 0.12 * sin(t / 11), y: 0.12 + 0.06 * cos(t / 13), r: 0.75, a: dark ? 0.55 : 0.30)
                glow(context, size, second, x: 0.90 + 0.10 * cos(t / 9), y: 0.38 + 0.10 * sin(t / 15), r: 0.65, a: dark ? 0.45 : 0.26)
                glow(context, size, first, x: 0.35 + 0.20 * cos(t / 17), y: 0.85 + 0.05 * sin(t / 8), r: 0.70, a: dark ? 0.38 : 0.20)
                stars(context, size, t, dark ? Color.white : second)
                wave(context, size, t / 6, height: 0.80, colors: [first, second], a: dark ? 0.22 : 0.14)
                wave(context, size, -t / 8 + 2, height: 0.86, colors: [second, first], a: dark ? 0.26 : 0.16)
                wave(context, size, t / 5 + 4, height: 0.92, colors: [first, second], a: dark ? 0.32 : 0.20)
            }
        }
        .background(Color(.systemGroupedBackground))
        .ignoresSafeArea()
    }

    private func glow(_ context: GraphicsContext, _ size: CGSize, _ color: Color, x: Double, y: Double, r: Double, a: Double) {
        let center = CGPoint(x: size.width * x, y: size.height * y)
        let radius: CGFloat = max(size.width, size.height) * r * 0.7
        let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: box), with: .radialGradient(
            Gradient(colors: [color.opacity(a), color.opacity(0)]), center: center, startRadius: 0, endRadius: radius))
    }

    private func stars(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ color: Color) {
        for i in 0..<42 {
            let n = Double(i)
            let x: Double = (n * 0.6180339).truncatingRemainder(dividingBy: 1)
            let raw: Double = n * 0.3819661 + n * n * 0.0137
            let y: Double = raw.truncatingRemainder(dividingBy: 1) * 0.75
            let shine: Double = 0.12 + 0.30 * abs(sin(t / 3 + n))
            let d: CGFloat = i % 7 == 0 ? 3.5 : 1.8
            let box = CGRect(x: size.width * x, y: size.height * y, width: d, height: d)
            context.fill(Path(ellipseIn: box), with: .color(color.opacity(shine)))
        }
    }

    private func wave(_ context: GraphicsContext, _ size: CGSize, _ shift: Double, height: Double, colors: [Color], a: Double) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for step in 0...48 {
            let part = Double(step) / 48
            let big: Double = 0.028 * sin(part * 7 + shift)
            let small: Double = 0.014 * sin(part * 15 - shift * 1.7)
            let y: Double = height + big + small
            path.addLine(to: CGPoint(x: size.width * part, y: size.height * y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        let faded: [Color] = colors.map { $0.opacity(a) }
        context.fill(path, with: .linearGradient(Gradient(colors: faded), startPoint: .zero,
                                                 endPoint: CGPoint(x: size.width, y: size.height)))
    }
}
