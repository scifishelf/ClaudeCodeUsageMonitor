import AppKit
import CoreGraphics

// Zeichnet drei SciFi-Icon-Konzepte als 1024er-PNG.
// Aufruf: swift icons.swift <ausgabeordner>

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let c = CGPoint(x: 512, y: 512)

func makeCtx() -> CGContext {
    CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func rgb(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
    (CGFloat((hex >> 16) & 0xff) / 255, CGFloat((hex >> 8) & 0xff) / 255, CGFloat(hex & 0xff) / 255)
}

func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    let (r, g, b) = rgb(hex)
    return CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat, alpha: CGFloat = 1) -> CGColor {
    let (r1, g1, b1) = rgb(a), (r2, g2, b2) = rgb(b)
    return CGColor(srgbRed: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: alpha)
}

/// Grün -> Bernstein -> Rot, wie die Auslastungsfarben der App.
func usageColor(_ t: CGFloat, alpha: CGFloat = 1) -> CGColor {
    t < 0.6 ? mix(0x3df5a0, 0xffc23d, t / 0.6, alpha: alpha) : mix(0xffc23d, 0xff4d5e, (t - 0.6) / 0.4, alpha: alpha)
}

func gradient(_ stops: [(CGColor, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
               colors: stops.map { $0.0 } as CFArray, locations: stops.map { $0.1 })!
}

func platePath() -> CGPath {
    CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
}

func save(_ ctx: CGContext, _ name: String) {
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

func drawPlate(_ ctx: CGContext, base: UInt32, _ body: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: col(0x000000, 0.5))
    ctx.addPath(platePath())
    ctx.setFillColor(col(base))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(platePath())
    ctx.clip()
    body()
    ctx.restoreGState()

    ctx.addPath(CGPath(roundedRect: plate.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    ctx.setStrokeColor(col(0xffffff, 0.12))
    ctx.setLineWidth(3)
    ctx.strokePath()
}

func glow(_ ctx: CGContext, _ color: CGColor, blur: CGFloat, passes: Int = 2, _ draw: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: blur, color: color)
    for _ in 0..<passes { draw() }
    ctx.restoreGState()
}

func rad(_ deg: CGFloat) -> CGFloat { deg * .pi / 180 }

/// Tacho-Winkel: t=0 unten links, im Uhrzeigersinn über oben nach unten rechts.
func gaugeAngle(_ t: CGFloat) -> CGFloat { rad(225 - 270 * t) }

func arc(_ ctx: CGContext, r: CGFloat, from t0: CGFloat, to t1: CGFloat, width: CGFloat, color: CGColor, cap: CGLineCap = .butt) {
    ctx.addArc(center: c, radius: r, startAngle: gaugeAngle(t0), endAngle: gaugeAngle(t1), clockwise: true)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.setLineCap(cap)
    ctx.strokePath()
}

struct Rng {
    var s: UInt64
    mutating func next() -> CGFloat {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((s >> 33) % 100_000) / 100_000
    }
}

// MARK: - 1 Reaktor: HUD-Ring mit Neon-A

func reaktor() {
    let ctx = makeCtx()
    drawPlate(ctx, base: 0x05070f) {
        ctx.drawLinearGradient(gradient([(col(0x13203f), 0), (col(0x04060d), 1)]),
                               start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
        ctx.setStrokeColor(col(0x35e6ff, 0.055))
        ctx.setLineWidth(2)
        var p: CGFloat = 128
        while p < 924 {
            ctx.move(to: CGPoint(x: p, y: 100)); ctx.addLine(to: CGPoint(x: p, y: 924))
            ctx.move(to: CGPoint(x: 100, y: p)); ctx.addLine(to: CGPoint(x: 924, y: p))
            p += 64
        }
        ctx.strokePath()
        ctx.drawRadialGradient(gradient([(col(0x22d4ff, 0.30), 0), (col(0x22d4ff, 0), 1)]),
                               startCenter: c, startRadius: 0, endCenter: c, endRadius: 400, options: [])

        // Skalenstriche außen
        for i in 0...54 {
            let a = gaugeAngle(CGFloat(i) / 54)
            let long = i % 6 == 0
            let r0: CGFloat = 352, r1: CGFloat = long ? 380 : 366
            ctx.move(to: CGPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
            ctx.setStrokeColor(col(0x8fefff, long ? 0.75 : 0.35))
            ctx.setLineWidth(long ? 5 : 3)
            ctx.strokePath()
        }

        // Segmentring
        let n = 36, lit = 26
        for i in 0..<n {
            let t0 = CGFloat(i) / CGFloat(n) + 0.004, t1 = CGFloat(i + 1) / CGFloat(n) - 0.004
            if i < lit {
                let color = mix(0x22e1ff, 0xff3df0, CGFloat(i) / CGFloat(lit - 1))
                glow(ctx, color, blur: 26) { arc(ctx, r: 300, from: t0, to: t1, width: 50, color: color) }
            } else {
                arc(ctx, r: 300, from: t0, to: t1, width: 50, color: col(0xffffff, 0.09))
            }
        }
        ctx.addArc(center: c, radius: 238, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
        ctx.setStrokeColor(col(0x8fefff, 0.30))
        ctx.setLineWidth(3)
        ctx.strokePath()

        // Monogramm A
        let legs = CGMutablePath()
        legs.move(to: CGPoint(x: 404, y: 384))
        legs.addLine(to: CGPoint(x: 512, y: 664))
        legs.addLine(to: CGPoint(x: 620, y: 384))
        glow(ctx, col(0x22e1ff), blur: 44, passes: 3) {
            ctx.addPath(legs)
            ctx.setStrokeColor(col(0xe6fdff))
            ctx.setLineWidth(44)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }
        glow(ctx, col(0xff3df0), blur: 30, passes: 3) {
            ctx.move(to: CGPoint(x: 474, y: 462)); ctx.addLine(to: CGPoint(x: 550, y: 462))
            ctx.setStrokeColor(col(0xff7cf5))
            ctx.setLineWidth(26)
            ctx.setLineCap(.round)
            ctx.strokePath()
        }
    }
    save(ctx, "1-reaktor.png")
}

// MARK: - 2 Orbit: Planet mit Auslastungsring

func orbit() {
    let ctx = makeCtx()
    let rx: CGFloat = 372, ry: CGFloat = 118, tilt = rad(-20)
    func ringPoint(_ th: CGFloat) -> CGPoint {
        let x = rx * cos(th), y = ry * sin(th)
        return CGPoint(x: c.x + x * cos(tilt) - y * sin(tilt), y: c.y + x * sin(tilt) + y * cos(tilt))
    }
    func ring(from: CGFloat, to: CGFloat, width: CGFloat, color: (CGFloat) -> CGColor, glowBlur: CGFloat) {
        let steps = 90
        for i in 0..<steps {
            let t0 = CGFloat(i) / CGFloat(steps), t1 = CGFloat(i + 1) / CGFloat(steps) + 0.004
            let k = color(t0)
            ctx.saveGState()
            if glowBlur > 0 { ctx.setShadow(offset: .zero, blur: glowBlur, color: k) }
            ctx.move(to: ringPoint(from + (to - from) * t0))
            ctx.addLine(to: ringPoint(from + (to - from) * t1))
            ctx.setStrokeColor(k)
            ctx.setLineWidth(width)
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }
    drawPlate(ctx, base: 0x05030f) {
        ctx.drawLinearGradient(gradient([(col(0x1d1248), 0), (col(0x04030c), 1)]),
                               start: CGPoint(x: 300, y: 924), end: CGPoint(x: 700, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        let neb = CGPoint(x: 730, y: 740)
        ctx.drawRadialGradient(gradient([(col(0xff3d9a, 0.30), 0), (col(0xff3d9a, 0), 1)]),
                               startCenter: neb, startRadius: 0, endCenter: neb, endRadius: 460, options: [])
        let neb2 = CGPoint(x: 240, y: 260)
        ctx.drawRadialGradient(gradient([(col(0x22d4ff, 0.22), 0), (col(0x22d4ff, 0), 1)]),
                               startCenter: neb2, startRadius: 0, endCenter: neb2, endRadius: 380, options: [])
        var rng = Rng(s: 42)
        for _ in 0..<150 {
            let x = 100 + rng.next() * 824, y = 100 + rng.next() * 824
            let s = 1.5 + rng.next() * rng.next() * 6
            ctx.setFillColor(col(0xffffff, 0.25 + rng.next() * 0.7))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s))
        }

        // Ring hinten
        ring(from: 0, to: .pi, width: 22, color: { _ in col(0x9db4ff, 0.45) }, glowBlur: 0)

        // Planet
        let pr: CGFloat = 212
        glow(ctx, col(0x8a5bff, 0.9), blur: 60) {
            ctx.setFillColor(col(0x2a1670))
            ctx.fillEllipse(in: CGRect(x: c.x - pr, y: c.y - pr, width: pr * 2, height: pr * 2))
        }
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: c.x - pr, y: c.y - pr, width: pr * 2, height: pr * 2))
        ctx.clip()
        let hl = CGPoint(x: 430, y: 610)
        ctx.drawRadialGradient(gradient([(col(0xc9b4ff), 0), (col(0x7a4dff), 0.35), (col(0x2b1578), 0.75), (col(0x0b0524), 1)]),
                               startCenter: hl, startRadius: 0, endCenter: hl, endRadius: 400, options: [.drawsAfterEndLocation])
        for (y, h, a) in [(560.0, 26.0, 0.10), (500.0, 40.0, 0.08), (430.0, 20.0, 0.10), (620.0, 14.0, 0.08)] {
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: tilt); ctx.translateBy(x: -c.x, y: -c.y)
            ctx.setFillColor(col(0xffffff, CGFloat(a)))
            ctx.fill(CGRect(x: 200, y: CGFloat(y), width: 624, height: CGFloat(h)))
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // Ring vorn als Auslastungsanzeige
        ring(from: .pi, to: 2 * .pi, width: 30, color: { usageColor($0) }, glowBlur: 22)

        // Mond als Zeiger
        let m = ringPoint(.pi + 0.66 * .pi)
        glow(ctx, col(0xffffff), blur: 30, passes: 3) {
            ctx.setFillColor(col(0xffffff))
            ctx.fillEllipse(in: CGRect(x: m.x - 27, y: m.y - 27, width: 54, height: 54))
        }
    }
    save(ctx, "2-orbit.png")
}

// MARK: - 3 Warp: Delta-A im Sternentunnel

func warp() {
    let ctx = makeCtx()
    drawPlate(ctx, base: 0x02040a) {
        ctx.drawRadialGradient(gradient([(col(0x123a6b), 0), (col(0x071428), 0.55), (col(0x02040a), 1)]),
                               startCenter: c, startRadius: 0, endCenter: c, endRadius: 600, options: [.drawsAfterEndLocation])
        var rng = Rng(s: 7)
        let tints: [UInt32] = [0xffffff, 0x8fe9ff, 0x8fe9ff, 0xffb08a, 0xbfa8ff]
        for _ in 0..<130 {
            let a = rng.next() * 2 * .pi
            let r0 = 150 + rng.next() * 330
            let len = 30 + (r0 / 480) * (60 + rng.next() * 240)
            let tint = tints[Int(rng.next() * 4.999)]
            let k = col(tint, 0.35 + rng.next() * 0.6)
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 10, color: k)
            ctx.move(to: CGPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * (r0 + len), y: c.y + sin(a) * (r0 + len)))
            ctx.setStrokeColor(k)
            ctx.setLineWidth(2 + rng.next() * 6 * (r0 / 480))
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.restoreGState()
        }
        ctx.drawRadialGradient(gradient([(col(0x7fdcff, 0.55), 0), (col(0x7fdcff, 0), 1)]),
                               startCenter: c, startRadius: 0, endCenter: c, endRadius: 250, options: [])

        // Tacho-Bogen
        arc(ctx, r: 338, from: 0, to: 1, width: 30, color: col(0x000000, 0.45), cap: .round)
        arc(ctx, r: 338, from: 0, to: 1, width: 26, color: col(0xffffff, 0.14), cap: .round)
        let steps = 80
        let fill: CGFloat = 0.74
        for i in 0..<steps {
            let t0 = fill * CGFloat(i) / CGFloat(steps), t1 = fill * CGFloat(i + 1) / CGFloat(steps) + 0.003
            let k = usageColor(t0 / fill * 0.92)
            glow(ctx, k, blur: 18, passes: 1) {
                arc(ctx, r: 338, from: t0, to: t1, width: 26, color: k, cap: i == 0 || i == steps - 1 ? .round : .butt)
            }
        }

        // Delta-A
        let ship = CGMutablePath()
        ship.move(to: CGPoint(x: 512, y: 706))
        ship.addLine(to: CGPoint(x: 652, y: 356))
        ship.addLine(to: CGPoint(x: 512, y: 440))
        ship.addLine(to: CGPoint(x: 372, y: 356))
        ship.closeSubpath()
        glow(ctx, col(0xff7a45), blur: 60, passes: 3) {
            ctx.addPath(ship)
            ctx.setFillColor(col(0xe8683c))
            ctx.fillPath()
        }
        ctx.saveGState()
        ctx.addPath(ship)
        ctx.clip()
        ctx.drawLinearGradient(gradient([(col(0xffd9c2), 0), (col(0xff9566), 0.45), (col(0xd9532b), 1)]),
                               start: CGPoint(x: 512, y: 706), end: CGPoint(x: 512, y: 356), options: [])
        // rechte Hälfte abdunkeln für Facettenwirkung
        ctx.move(to: CGPoint(x: 512, y: 706)); ctx.addLine(to: CGPoint(x: 652, y: 356)); ctx.addLine(to: CGPoint(x: 512, y: 440))
        ctx.closePath()
        ctx.setFillColor(col(0x7a1f0a, 0.38))
        ctx.fillPath()
        ctx.restoreGState()
    }
    save(ctx, "3-warp.png")
}

reaktor()
orbit()
warp()
