import SwiftUI

/// One colored layer of the planet. Its share of the surface matches its share of the space found.
struct Band: Equatable {
    let color: Color
    let share: Double
}

/// A planet made of dust, drawn point by point.
///
/// Points sit on a Fibonacci sphere, where equal index ranges cover equal areas. Giving each
/// category a run of indices therefore makes its band's area match its size on disk.
struct DustPlanet: View {
    let phase: Phase
    let bands: [Band]
    let usedFraction: Double
    var showsGauge = true

    @State private var sim = PlanetSim()
    @State private var pointer: CGPoint = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var active
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: active == .inactive ? 1 / 20 : 1 / 60,
                                paused: scenePhase == .background)) { timeline in
            Canvas { ctx, size in
                sim.step(to: timeline.date, phase: phase, bands: bands, used: usedFraction,
                         pointer: pointer, still: reduceMotion)
                sim.draw(in: &ctx, size: size, gauge: showsGauge)
            }
        }
        .onContinuousHover { hover in
            if case .active(let p) = hover { pointer = p } else { pointer = .zero }
        }
        .accessibilityHidden(true)
    }
}

/// Holds animation state between frames, so every change of phase eases in instead of jumping.
final class PlanetSim {
    private struct Dust {
        let radius, angle, speed, lift, size: Double
        let tint: Int
    }

    private static let count = 2800
    private static let golden = Double.pi * (3 - 5.0.squareRoot())
    private let jitter: [Double]
    private let dust: [Dust]

    private var last: Date?
    private var time = 0.0
    private var rotation = 0.0
    private var sweep = 0.0

    private var spin = 0.16
    private var reveal = 0.0       // how far the colored bands have spread, pole to pole
    private var cloud = 0.4        // how much loose dust is visible
    private var pull = 0.0         // how far loose dust has been drawn into the planet
    private var scan = 0.0         // strength of the scan line
    private var gauge = 0.0
    private var tiltX = 0.0, tiltY = 0.0
    private var burst = 9.0        // seconds since the last finished clean
    private var previous: Phase = .idle
    private var shown: [Band] = []

    init() {
        var rng = SystemRandomNumberGenerator()
        jitter = (0..<Self.count).map { _ in Double.random(in: 0...1, using: &rng) }
        dust = (0..<420).map { _ in
            Dust(radius: 1.22 + 0.62 * pow(Double.random(in: 0...1, using: &rng), 1.4),
                 angle: .random(in: 0...(2 * .pi), using: &rng),
                 speed: .random(in: 0.12...0.4, using: &rng),
                 lift: .random(in: -0.05...0.05, using: &rng),
                 size: .random(in: 0.5...1.9, using: &rng),
                 tint: .random(in: 0..<1000, using: &rng))
        }
    }

    func step(to now: Date, phase: Phase, bands: [Band], used: Double, pointer: CGPoint, still: Bool) {
        let dt = still ? 0 : min(now.timeIntervalSince(last ?? now), 0.05)
        last = now
        time += dt

        if phase != previous {
            if phase == .scanning { sweep = 0 }
            if phase == .done { burst = 0 }
            if phase == .cleaning { pull = 0 }
            previous = phase
        }
        if !bands.isEmpty { shown = bands }

        func ease(_ v: inout Double, _ target: Double, _ rate: Double) {
            v = still ? target : v + (target - v) * (1 - exp(-rate * dt))
        }
        let goal: (spin: Double, reveal: Double, cloud: Double, scan: Double) = switch phase {
        case .idle: (0.16, 0, 0.45, 0)
        case .scanning: (0.95, 0, 0.8, 1)
        case .results: (0.2, bands.isEmpty ? 0 : 1, 1, 0)
        case .cleaning: (2.6, 0.0, 1, 0)
        case .done: (0.14, 0, 0.06, 0)
        }
        ease(&spin, goal.spin, 2.2)
        ease(&reveal, goal.reveal, phase == .cleaning ? 2.2 : 1.8)
        ease(&cloud, goal.cloud, 2.5)
        ease(&scan, goal.scan, 5)
        ease(&gauge, used, 2)
        ease(&tiltX, pointer == .zero ? 0 : (pointer.y / 700 - 0.4) * 0.35, 3)
        ease(&tiltY, pointer == .zero ? 0 : (pointer.x / 900 - 0.5) * 0.5, 3)
        if phase == .cleaning { pull = min(1, pull + dt / 1.7) }
        else if phase != .done { ease(&pull, 0, 2) }

        rotation += spin * dt
        sweep += dt / 1.9
        burst += dt
    }

    func draw(in ctx: inout GraphicsContext, size: CGSize, gauge showGauge: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = min(size.width, size.height) * 0.27
        guard r > 4 else { return }
        let breathe = 1 + 0.012 * sin(time * 1.3)

        drawHalo(&ctx, center, r)
        if showGauge { drawGauge(&ctx, center, r * 1.46) }
        drawDust(&ctx, center, r, front: false)
        drawBody(&ctx, center, r * breathe)
        drawSurface(&ctx, center, r * breathe)
        drawDust(&ctx, center, r, front: true)
        drawBurst(&ctx, center, r)
    }

    // MARK: Layers

    private func drawHalo(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        let glow = 0.16 + 0.1 * scan + 0.35 * max(0, 1 - burst)
        ctx.fill(disc(c, r * 1.85), with: .radialGradient(
            Gradient(colors: [Theme.mint.opacity(glow), Theme.mint.opacity(glow * 0.25), .clear]),
            center: c, startRadius: r * 0.8, endRadius: r * 1.85))
    }

    private func drawBody(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        let light = CGPoint(x: c.x - r * 0.45, y: c.y - r * 0.55)
        ctx.fill(disc(c, r * 0.985), with: .radialGradient(
            Gradient(colors: [Color(red: 0.10, green: 0.20, blue: 0.24), Color(red: 0.035, green: 0.07, blue: 0.10), Theme.ink]),
            center: light, startRadius: 0, endRadius: r * 1.9))
    }

    private func drawSurface(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        let levels = 7
        let palette = [Theme.bone] + shown.map(\.color)
        var paths = Array(repeating: Array(repeating: Path(), count: levels), count: palette.count)
        var lit = Path()

        // Where each band ends, as a fraction of the points from pole to pole
        var ends: [Double] = []
        var sum = 0.0
        for b in shown { sum += b.share; ends.append(sum) }

        let tx = 0.42 + tiltX
        let (sx, cx) = (sin(tx), cos(tx))
        let (sz, cz) = (sin(-0.28), cos(-0.28))
        let scanY = 1 - 2 * (0.5 - 0.5 * cos(sweep * .pi))
        let n = Self.count

        for i in 0..<n {
            let f = (Double(i) + 0.5) / Double(n)
            let y = 1 - 2 * f
            let ring = (1 - y * y).squareRoot()
            let a = Double(i) * Self.golden + rotation + tiltY
            let j = jitter[i]
            // A little surface noise so the dust never looks machine-made
            let h = 1 + 0.02 * sin(time * 0.9 + j * 40) + (j > 0.93 ? 0.035 : 0)
            let x0 = cos(a) * ring * h, y0 = y * h, z0 = sin(a) * ring * h

            let y1 = y0 * cx - z0 * sx
            let z = y0 * sx + z0 * cx
            guard z > -0.05 else { continue }
            let px = x0 * cz - y1 * sz
            let py = x0 * sz + y1 * cz

            let shade = max(0, -px * 0.4 + py * 0.5 + z * 0.75)
            var band = 0
            // Bands spread from pole to pole, with a soft, grainy edge
            if !ends.isEmpty, f + (j - 0.5) * 0.16 < reveal * 1.2 - 0.1 {
                let g = f + (j - 0.5) * 0.03
                band = 1 + (ends.firstIndex { g < $0 } ?? ends.count - 1)
            }
            let level = min(levels - 1, Int((0.12 + shade * 0.95) * Double(levels)))
            let s = (0.5 + 0.7 * max(z, 0) + (band > 0 ? 0.4 : 0)) * r / 145
            let rect = CGRect(x: c.x + px * r - s, y: c.y - py * r - s, width: s * 2, height: s * 2)
            paths[band][level].addEllipse(in: rect)

            if scan > 0.02, abs(y - scanY) < 0.07 { lit.addEllipse(in: rect.insetBy(dx: -s * 0.5, dy: -s * 0.5)) }
        }

        for (b, levelPaths) in paths.enumerated() {
            for (l, p) in levelPaths.enumerated() where !p.isEmpty {
                let o = (Double(l) + 1) / Double(levels)
                ctx.fill(p, with: .color(palette[b].opacity(b == 0 ? o * 0.75 : 0.25 + o * 0.75)))
            }
        }
        if !lit.isEmpty {
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: Theme.mint, radius: 7))
                layer.fill(lit, with: .color(Theme.mint.opacity(scan)))
            }
        }
    }

    private func drawDust(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double, front: Bool) {
        let palette = shown.isEmpty ? [Theme.bone] : shown.map(\.color)
        var paths = Array(repeating: Path(), count: palette.count + 1)
        let tilt = 0.30 + tiltX * 0.8
        let roll = -0.30 + tiltY * 0.2
        // Accelerates inward, like water going down a drain
        let fall = pull * pull * (3 - 2 * pull)

        for (i, d) in dust.enumerated() {
            guard Double(i) / Double(dust.count) < cloud else { break }
            let delay = Double(d.tint) / 1000 * 0.35
            let f = min(1, max(0, (fall - delay) / (1 - delay)))
            let radius = d.radius * (1 - f) + 0.5 * f
            let a = d.angle + time * d.speed + rotation * 0.35 + f * 5
            let x = cos(a) * radius
            let z = sin(a) * radius
            guard (z > 0) == front, f < 0.98 else { continue }
            let y = z * -sin(tilt) + d.lift
            let px = x * cos(roll) - y * sin(roll)
            let py = x * sin(roll) + y * cos(roll)
            let s = d.size * (1 + z * 0.25) * (1 - f * 0.5) * r / 150
            var slot = palette.count
            if reveal > 0.3 || phaseIsCleaning, !shown.isEmpty {
                var sum = 0.0
                let t = Double(d.tint) / 1000
                slot = shown.firstIndex { sum += $0.share; return t < sum } ?? shown.count - 1
            }
            paths[slot].addEllipse(in: CGRect(x: c.x + px * r - s, y: c.y - py * r - s, width: s * 2, height: s * 2))
        }
        for (i, p) in paths.enumerated() where !p.isEmpty {
            let color = i < palette.count ? palette[i] : Theme.bone
            ctx.fill(p, with: .color(color.opacity(front ? 0.9 : 0.4)))
        }
    }

    private var phaseIsCleaning: Bool { previous == .cleaning }

    /// Tick marks around the planet showing how full the disk is.
    private func drawGauge(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        let ticks = 140
        var on = Path(), off = Path()
        for i in 0..<ticks {
            let t = Double(i) / Double(ticks)
            let a = t * 2 * .pi - .pi / 2
            let used = t < gauge
            let len = used ? r * 0.035 : r * 0.02
            let p1 = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            let p2 = CGPoint(x: c.x + cos(a) * (r + len), y: c.y + sin(a) * (r + len))
            if used { on.move(to: p1); on.addLine(to: p2) } else { off.move(to: p1); off.addLine(to: p2) }
        }
        ctx.stroke(off, with: .color(Theme.bone.opacity(0.16)), lineWidth: 1)
        ctx.stroke(on, with: .color(Theme.bone.opacity(0.6)), lineWidth: 1.2)
    }

    /// Two rings that race outward once a clean finishes.
    private func drawBurst(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        for delay in [0.0, 0.18] {
            let t = (burst - delay) / 1.3
            guard t > 0, t < 1 else { continue }
            let e = 1 - pow(1 - t, 3)
            ctx.stroke(disc(c, r * (1 + e * 1.1)), with: .color(Theme.mint.opacity((1 - t) * 0.8)), lineWidth: 1 + 5 * (1 - t))
        }
    }

    private func disc(_ c: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
}
