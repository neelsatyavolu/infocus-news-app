import SwiftUI

/// Light seasonal decoration over Home: gentle snow at Christmas, a few drifting leaves at
/// Thanksgiving, the odd bat at Halloween (its cobweb is `SeasonCobweb`, behind the content).
/// Sparse, never tappable, hidden from VoiceOver, and off under Reduce Motion. Everything is a function of time, so there's no state.
struct SeasonDecor: View {
    let season: Holiday
    /// False when Home is off screen or the app is in the background.
    var running = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !running)) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    switch season {
                    case .christmas: Self.snow(context, size, t, dark: colorScheme == .dark)
                    case .thanksgiving: Self.leaves(context, size, t)
                    case .halloween: Self.halloween(context, size, t, dark: colorScheme == .dark)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// A repeatable 0..<1 value for particle `index` and `salt`.
    private static func noise(_ index: Int, _ salt: Int) -> Double {
        let x = sin(Double(index * 127 + salt * 311) * 12.9898) * 43_758.5453
        return x - x.rounded(.down)
    }

    /// Falls from just above the top to just below the bottom, then starts over.
    private static func fall(_ t: Double, speed: Double, offset: Double, height: CGFloat, margin: CGFloat) -> CGFloat {
        let span = Double(height + margin * 2)
        return CGFloat((t * speed + offset * span).truncatingRemainder(dividingBy: span)) - margin
    }

    // MARK: Christmas

    private static func snow(_ context: GraphicsContext, _ size: CGSize, _ t: Double, dark: Bool) {
        let color = dark ? Brand.softWhite : Color(hex: 0x9FB3C4)
        let count = size.width > 600 ? 26 : 16
        for i in 0..<count {
            let radius = 1.5 + noise(i, 1) * 2.2
            let speed = 14 + noise(i, 2) * 16
            let y = fall(t, speed: speed, offset: noise(i, 3), height: size.height, margin: 8)
            let x = noise(i, 4) * size.width + sin(t * (0.3 + noise(i, 5) * 0.4) + noise(i, 6) * 6) * 18
            let flake = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: flake), with: .color(color.opacity(0.45 + noise(i, 7) * 0.35)))
        }
    }

    // MARK: Thanksgiving

    private static let leafColors: [Color] = [Color(hex: 0xC2571A), Color(hex: 0xE0892B), Color(hex: 0xA4471C),
                                              Color(hex: 0xD9A21B), Color(hex: 0x8C2F1B)]

    private static func leaves(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        let count = size.width > 600 ? 9 : 6
        for i in 0..<count {
            var leaf = context.resolve(Image(systemName: "leaf.fill"))
            leaf.shading = .color(leafColors[i % leafColors.count].opacity(0.8))
            let side = 13 + noise(i, 1) * 7
            let y = fall(t, speed: 18 + noise(i, 2) * 14, offset: noise(i, 3), height: size.height, margin: 30)
            let x = noise(i, 4) * size.width + sin(t * (0.4 + noise(i, 5) * 0.3) + noise(i, 6) * 6) * 40
            var copy = context
            copy.translateBy(x: x, y: y)
            copy.rotate(by: .radians(sin(t * 0.8 + noise(i, 8) * 6) * 0.9 + noise(i, 9) * 6))
            copy.draw(leaf, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        }
    }

    // MARK: Halloween

    private static func halloween(_ context: GraphicsContext, _ size: CGSize, _ t: Double, dark: Bool) {
        let bat = dark ? Color(hex: 0x8A74B0) : Color(hex: 0x2A2433)
        for i in 0..<3 {
            // Each bat crosses about once every 20–30 seconds, so most of the time one or none is on screen.
            let speed = 26 + noise(i, 1) * 14
            let span = Double(size.width) + 900
            let x = CGFloat((t * speed + noise(i, 2) * span).truncatingRemainder(dividingBy: span)) - 450
            let y = size.height * (0.16 + noise(i, 3) * 0.5) + sin(t * 1.3 + Double(i)) * 14
            let flap = 0.6 + 0.4 * abs(sin(t * 7 + Double(i) * 2))
            var copy = context
            copy.translateBy(x: x, y: y)
            copy.scaleBy(x: 1, y: flap)
            copy.fill(batPath(width: 26 + noise(i, 4) * 8), with: .color(bat.opacity(0.75)))
        }
    }

    /// Spokes from the corner and a few sagging rings between them.
    fileprivate static func cobweb(corner: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        let spokes = 5
        let angles = (0..<spokes).map { Double.pi / 2 + Double.pi / 2 * Double($0) / Double(spokes - 1) }
        func point(_ angle: Double, _ r: CGFloat) -> CGPoint {
            CGPoint(x: corner.x + CGFloat(cos(angle)) * r, y: corner.y + CGFloat(sin(angle)) * r)
        }
        for angle in angles {
            path.move(to: corner)
            path.addLine(to: point(angle, radius))
        }
        for ring in 1...4 {
            let r = radius * CGFloat(ring) / 4.4
            path.move(to: point(angles[0], r))
            for (a, b) in zip(angles, angles.dropFirst()) {
                let mid = (a + b) / 2
                path.addQuadCurve(to: point(b, r), control: point(mid, r * 0.82))
            }
        }
        return path
    }

    /// A small bat facing the viewer, centered on the origin.
    private static func batPath(width w: CGFloat) -> Path {
        let h = w * 0.42
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -h * 0.25))
        path.addQuadCurve(to: CGPoint(x: w / 2, y: -h * 0.45), control: CGPoint(x: w * 0.25, y: -h * 0.7))
        path.addQuadCurve(to: CGPoint(x: w * 0.3, y: h * 0.1), control: CGPoint(x: w * 0.45, y: h * 0.05))
        path.addQuadCurve(to: CGPoint(x: w * 0.14, y: h * 0.2), control: CGPoint(x: w * 0.22, y: h * 0.0))
        path.addQuadCurve(to: CGPoint(x: 0, y: h * 0.4), control: CGPoint(x: w * 0.06, y: h * 0.1))
        path.addQuadCurve(to: CGPoint(x: -w * 0.14, y: h * 0.2), control: CGPoint(x: -w * 0.06, y: h * 0.1))
        path.addQuadCurve(to: CGPoint(x: -w * 0.3, y: h * 0.1), control: CGPoint(x: -w * 0.22, y: h * 0.0))
        path.addQuadCurve(to: CGPoint(x: -w / 2, y: -h * 0.45), control: CGPoint(x: -w * 0.45, y: h * 0.05))
        path.addQuadCurve(to: CGPoint(x: 0, y: -h * 0.25), control: CGPoint(x: -w * 0.25, y: -h * 0.7))
        path.closeSubpath()
        // Head and ears.
        path.addEllipse(in: CGRect(x: -w * 0.07, y: -h * 0.42, width: w * 0.14, height: h * 0.4))
        return path
    }
}

/// Halloween's cobweb in Home's top corner, behind the content so it only peeks out around the cards.
struct SeasonCobweb: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let web = colorScheme == .dark ? Brand.softWhite.opacity(0.28) : Brand.ink.opacity(0.22)
            context.stroke(SeasonDecor.cobweb(corner: CGPoint(x: size.width, y: 0), radius: 120),
                           with: .color(web), lineWidth: 0.8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
