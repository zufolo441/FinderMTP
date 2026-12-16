// Genera l'icona dell'app (1024×1024) e tutte le dimensioni dell'AppIcon.
//
// Uso (dalla cartella del progetto):
//   swift scripts/genera-icona.swift            aggiorna l'AppIcon
//   swift scripts/genera-icona.swift anteprima.png   salva anche un'anteprima
//
import AppKit

let S = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current!.imageInterpolation = .high
let c = { (r: CGFloat, g: CGFloat, b: CGFloat) in NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1) }
let ca = { (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) in NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a) }

// ---------- Sfondo "squircle" in due toni (richiamo al Finder), nei verdi di Android ----------
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)
NSGraphicsContext.saveGraphicsState()
shape.addClip()
NSGradient(colors: [c(150, 236, 160), c(62, 196, 120)])!.draw(in: tile, angle: -90)
let right = NSBezierPath()
right.move(to: NSPoint(x: 590, y: 924))
right.curve(to: NSPoint(x: 500, y: 100), controlPoint1: NSPoint(x: 500, y: 640), controlPoint2: NSPoint(x: 590, y: 380))
right.line(to: NSPoint(x: 924, y: 100)); right.line(to: NSPoint(x: 924, y: 924)); right.close()
NSGraphicsContext.saveGraphicsState()
right.addClip()
NSGradient(colors: [c(24, 170, 140), c(8, 118, 110)])!.draw(in: tile, angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Riflesso morbido in alto
NSGradient(colors: [ca(255, 255, 255, 0.22), ca(255, 255, 255, 0)])!
    .draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)

// ---------- Cavo USB che esce dal basso ----------
let cable = NSBezierPath()
cable.lineWidth = 34; cable.lineCapStyle = .round
cable.move(to: NSPoint(x: 512, y: 190))
cable.curve(to: NSPoint(x: 820, y: 60), controlPoint1: NSPoint(x: 512, y: 90), controlPoint2: NSPoint(x: 700, y: 120))
ca(0, 0, 0, 0.18).setStroke()
let cableShadow = cable.copy() as! NSBezierPath
let shift = AffineTransform(translationByX: 0, byY: -8)
cableShadow.transform(using: shift)
cableShadow.stroke()
c(245, 247, 250).setStroke(); cable.stroke()
NSGraphicsContext.restoreGraphicsState()

// ---------- Telefono ----------
let shadow = NSShadow()
shadow.shadowColor = ca(0, 40, 30, 0.38)
shadow.shadowBlurRadius = 36
shadow.shadowOffset = NSSize(width: 0, height: -18)

let phoneRect = NSRect(x: 322, y: 196, width: 380, height: 680)
let phone = NSBezierPath(roundedRect: phoneRect, xRadius: 76, yRadius: 76)
NSGraphicsContext.saveGraphicsState()
shadow.set()
c(40, 44, 52).setFill(); phone.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(colors: [c(70, 76, 88), c(30, 33, 40)])!.draw(in: phone, angle: -60)

// Bordo metallico lucido
let rim = NSBezierPath(roundedRect: phoneRect.insetBy(dx: 5, dy: 5), xRadius: 71, yRadius: 71)
rim.lineWidth = 6
ca(255, 255, 255, 0.22).setStroke(); rim.stroke()

// Schermo
let screenRect = phoneRect.insetBy(dx: 24, dy: 24)
let screen = NSBezierPath(roundedRect: screenRect, xRadius: 54, yRadius: 54)
NSGradient(colors: [c(120, 200, 255), c(44, 120, 235)])!.draw(in: screen, angle: -90)

// Fotocamera frontale
c(20, 22, 28).setFill()
NSBezierPath(ovalIn: NSRect(x: 498, y: 812, width: 28, height: 28)).fill()

// ---------- Cartella stile Finder sullo schermo ----------
let fShadow = NSShadow()
fShadow.shadowColor = ca(0, 30, 90, 0.35)
fShadow.shadowBlurRadius = 18
fShadow.shadowOffset = NSSize(width: 0, height: -8)

let back = NSBezierPath()
back.move(to: NSPoint(x: 382, y: 440))
back.line(to: NSPoint(x: 382, y: 640))
back.curve(to: NSPoint(x: 406, y: 664), controlPoint1: NSPoint(x: 382, y: 654), controlPoint2: NSPoint(x: 392, y: 664))
back.line(to: NSPoint(x: 480, y: 664))
back.curve(to: NSPoint(x: 504, y: 652), controlPoint1: NSPoint(x: 490, y: 664), controlPoint2: NSPoint(x: 497, y: 660))
back.line(to: NSPoint(x: 520, y: 634))
back.line(to: NSPoint(x: 618, y: 634))
back.curve(to: NSPoint(x: 642, y: 610), controlPoint1: NSPoint(x: 632, y: 634), controlPoint2: NSPoint(x: 642, y: 624))
back.line(to: NSPoint(x: 642, y: 440)); back.close()
NSGraphicsContext.saveGraphicsState(); fShadow.set(); c(255, 214, 90).setFill(); back.fill(); NSGraphicsContext.restoreGraphicsState()
let frontFolder = NSBezierPath(roundedRect: NSRect(x: 382, y: 410, width: 260, height: 202), xRadius: 22, yRadius: 22)
NSGraphicsContext.saveGraphicsState(); fShadow.set(); c(255, 232, 140).setFill(); frontFolder.fill(); NSGraphicsContext.restoreGraphicsState()
NSGradient(colors: [c(255, 238, 160), c(255, 206, 70)])!.draw(in: frontFolder, angle: -90)

// Frecce di trasferimento (su e giù) sulla cartella
let arrows = NSBezierPath()
arrows.lineWidth = 18; arrows.lineCapStyle = .round; arrows.lineJoinStyle = .round
// freccia su
arrows.move(to: NSPoint(x: 476, y: 450)); arrows.line(to: NSPoint(x: 476, y: 566))
arrows.move(to: NSPoint(x: 444, y: 534)); arrows.line(to: NSPoint(x: 476, y: 566)); arrows.line(to: NSPoint(x: 508, y: 534))
// freccia giù
arrows.move(to: NSPoint(x: 548, y: 566)); arrows.line(to: NSPoint(x: 548, y: 450))
arrows.move(to: NSPoint(x: 516, y: 482)); arrows.line(to: NSPoint(x: 548, y: 450)); arrows.line(to: NSPoint(x: 580, y: 482))
c(176, 110, 0).setStroke(); arrows.stroke()

// Righe di "file" sotto la cartella
for (i, w) in [CGFloat(220), 170, 196].enumerated() {
    let y = CGFloat(338 - i * 44)
    let dot = NSBezierPath(roundedRect: NSRect(x: 382, y: y, width: 26, height: 26), xRadius: 7, yRadius: 7)
    [c(255, 255, 255), c(170, 240, 190), c(255, 214, 90)][i].withAlphaComponent(0.95).setFill(); dot.fill()
    let line = NSBezierPath(roundedRect: NSRect(x: 422, y: y + 5, width: w, height: 16), xRadius: 8, yRadius: 8)
    ca(255, 255, 255, 0.7).setFill(); line.fill()
}

// Riflesso diagonale sul vetro
NSGraphicsContext.saveGraphicsState()
screen.addClip()
let glare = NSBezierPath()
glare.move(to: NSPoint(x: 346, y: 852)); glare.line(to: NSPoint(x: 560, y: 852))
glare.line(to: NSPoint(x: 346, y: 560)); glare.close()
ca(255, 255, 255, 0.14).setFill(); glare.fill()
NSGraphicsContext.restoreGraphicsState()

// Connettore USB-C in basso
let plug = NSBezierPath(roundedRect: NSRect(x: 470, y: 170, width: 84, height: 46), xRadius: 16, yRadius: 16)
c(225, 229, 235).setFill(); plug.fill()
NSGradient(colors: [c(250, 251, 252), c(190, 196, 205)])!.draw(in: plug, angle: -90)

NSGraphicsContext.restoreGraphicsState()

let master = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("FinderMTP-icon-1024.png")
try! rep.representation(using: .png, properties: [:])!.write(to: master)
if CommandLine.arguments.count > 1 {
    try? FileManager.default.removeItem(atPath: CommandLine.arguments[1])
    try! FileManager.default.copyItem(at: master, to: URL(fileURLWithPath: CommandLine.arguments[1]))
}

// Dimensioni richieste da Assets.xcassets/AppIcon.appiconset
let set = "FinderMTP/Assets.xcassets/AppIcon.appiconset"
for size in [16, 32, 128, 256, 512] {
    for (scale, suffix) in [(1, ""), (2, "@2x")] {
        let px = size * scale
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
        p.arguments = ["-z", "\(px)", "\(px)", master.path, "--out", "\(set)/icon_\(size)\(suffix).png"]
        p.standardOutput = FileHandle.nullDevice
        try! p.run(); p.waitUntilExit()
    }
}
print("Icona aggiornata in \(set)")
