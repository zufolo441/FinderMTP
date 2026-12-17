import AppKit

enum StatusIconState {
    case idle, connected, warning, error
}

/// Icona colorata (non "template") per la barra di stato: un telefono lucido il cui colore
/// riassume lo stato dei telefoni collegati.
enum StatusIcon {
    private static var cache: [StatusIconState: NSImage] = [:]

    static func image(for state: StatusIconState) -> NSImage {
        if let cached = cache[state] { return cached }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            draw(state: state, in: rect)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "Finder MTP"
        cache[state] = image
        return image
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    /// Colori (chiaro, scuro, bordo) per ogni stato.
    private static func palette(_ state: StatusIconState) -> (NSColor, NSColor, NSColor) {
        switch state {
        case .idle: return (rgb(196, 200, 207), rgb(128, 134, 145), rgb(88, 93, 102))
        case .connected: return (rgb(120, 226, 132), rgb(30, 160, 80), rgb(14, 104, 50))
        case .warning: return (rgb(255, 222, 92), rgb(236, 160, 0), rgb(160, 104, 0))
        case .error: return (rgb(255, 128, 118), rgb(214, 40, 40), rgb(140, 18, 18))
        }
    }

    static func draw(state: StatusIconState, in rect: NSRect) {
        let (light, dark, edge) = palette(state)
        let s = rect.width / 18
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let origin = NSAffineTransform()
        origin.translateX(by: rect.minX, yBy: rect.minY)
        origin.concat()

        // Corpo del telefono, con ombra morbida
        let body = NSRect(x: 4 * s, y: 0.8 * s, width: 10 * s, height: 16.4 * s)
        let bodyPath = NSBezierPath(roundedRect: body, xRadius: 2.6 * s, yRadius: 2.6 * s)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 1.2 * s
        shadow.shadowOffset = NSSize(width: 0, height: -0.6 * s)
        shadow.set()
        dark.setFill()
        bodyPath.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [light, dark])!.draw(in: bodyPath, angle: -90)
        edge.setStroke()
        bodyPath.lineWidth = 0.8 * s
        bodyPath.stroke()

        // Schermo scuro e lucido
        let screen = NSRect(x: 5.5 * s, y: 3 * s, width: 7 * s, height: 11.6 * s)
        let screenPath = NSBezierPath(roundedRect: screen, xRadius: 1.3 * s, yRadius: 1.3 * s)
        NSGradient(colors: [rgb(40, 46, 58), rgb(14, 16, 22)])!.draw(in: screenPath, angle: -90)

        // Riflesso diagonale sul vetro
        NSGraphicsContext.saveGraphicsState()
        screenPath.addClip()
        let glare = NSBezierPath()
        glare.move(to: NSPoint(x: screen.minX, y: screen.maxY))
        glare.line(to: NSPoint(x: screen.minX + 5.2 * s, y: screen.maxY))
        glare.line(to: NSPoint(x: screen.minX, y: screen.maxY - 7 * s))
        glare.close()
        NSColor.white.withAlphaComponent(0.28).setFill()
        glare.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Spia luminosa del colore dello stato sullo schermo
        let led = NSRect(x: 7.4 * s, y: 6.3 * s, width: 3.2 * s, height: 3.2 * s)
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = light
        glow.shadowBlurRadius = 2 * s
        glow.set()
        light.setFill()
        NSBezierPath(ovalIn: led).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.9), light])!
            .draw(in: NSBezierPath(ovalIn: led), relativeCenterPosition: NSPoint(x: -0.4, y: 0.4))

        // Altoparlante in alto e lucentezza del bordo
        let speaker = NSRect(x: 7.6 * s, y: 15.2 * s, width: 2.8 * s, height: 0.8 * s)
        rgb(20, 22, 28, 0.85).setFill()
        NSBezierPath(roundedRect: speaker, xRadius: 0.4 * s, yRadius: 0.4 * s).fill()
        let shine = NSBezierPath(roundedRect: body.insetBy(dx: 0.9 * s, dy: 0.9 * s), xRadius: 1.9 * s, yRadius: 1.9 * s)
        shine.lineWidth = 0.5 * s
        NSColor.white.withAlphaComponent(0.35).setStroke()
        shine.stroke()
    }
}
