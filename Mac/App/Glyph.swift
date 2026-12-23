import AppKit

/// The menu bar icon: Soteria's cut-corner mark. Each state has its own shape, so color is never the only sign.
enum Glyph: CaseIterable {
    case ok, busy, warn, bad, offline

    var description: String {
        switch self {
        case .ok: "Soteria: all clear"
        case .busy: "Soteria: backing up"
        case .warn: "Soteria: needs attention"
        case .bad: "Soteria: a backup has a problem"
        case .offline: "Soteria: not connected"
        }
    }

    /// Drawn on the 64 x 64 grid of Soteria's icon.svg.
    var image: NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            let t = NSAffineTransform()
            t.scale(by: rect.width / 64)
            t.concat()
            self.draw()
            return true
        }
        image.isTemplate = self != .bad
        image.accessibilityDescription = description
        return image
    }

    private func draw() {
        let ink = NSColor.black.withAlphaComponent(self == .offline ? 0.45 : 1)
        let panel = Self.line([(15, 5), (59, 5), (59, 48), (48, 59), (5, 59), (5, 15)], closed: true)
        if self == .bad {
            NSColor(srgbRed: 1, green: 0.23, blue: 0.23, alpha: 1).setFill()
            Self.line([(14, 2), (62, 2), (62, 50), (50, 62), (2, 62), (2, 14)], closed: true).fill()
            NSColor.white.setStroke()
        } else {
            ink.setStroke()
            panel.lineWidth = 5
            panel.stroke()
        }
        let marks: [NSBezierPath]
        switch self {
        case .ok: marks = [Self.line([(43, 21), (22, 21), (22, 32), (42, 32), (42, 43), (21, 43)])]
        case .busy: marks = [Self.line([(32, 46), (32, 20)]), Self.line([(20, 31), (32, 19), (44, 31)])]
        case .warn, .bad: marks = [Self.line([(32, 16), (32, 37)]), Self.line([(32, 43), (32, 49)])]
        case .offline: marks = [Self.line([(20, 44), (44, 20)])]
        }
        for m in marks {
            m.lineWidth = 7
            m.stroke()
        }
    }

    private static func line(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: points[0].0, y: points[0].1))
        for q in points.dropFirst() { p.line(to: NSPoint(x: q.0, y: q.1)) }
        if closed { p.close() }
        return p
    }
}
