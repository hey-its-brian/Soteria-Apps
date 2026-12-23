// Renders the app icon: Soteria's icon.svg on the macOS icon grid.
// Usage: swift render.swift <out.png>            (1024px preview)
//        swift render.swift --appiconset <dir>   (all macOS sizes plus Contents.json)
import AppKit

func hex(_ v: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}
let cyan = hex(0x00F0FF)

func line(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: points[0].0, y: points[0].1))
    for q in points.dropFirst() { p.line(to: NSPoint(x: q.0, y: q.1)) }
    if closed { p.close() }
    return p
}

func draw() {
    // macOS icon grid: an 824pt body centered on a 1024 canvas.
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: hex(0x171A30), ending: hex(0x07070D))!.draw(in: body, angle: -90)
    // The mark, on the 64 x 64 grid of icon.svg, with y pointing down.
    let t = NSAffineTransform()
    t.translateX(by: 224, yBy: 800)
    t.scaleX(by: 9, yBy: -9)
    t.concat()
    let panel = line([(14, 2), (62, 2), (62, 50), (50, 62), (2, 62), (2, 14)], closed: true)
    hex(0x0D0F1C).setFill(); panel.fill()
    cyan.setStroke(); panel.lineWidth = 3; panel.stroke()
    hex(0xFF2A6D).setFill(); NSBezierPath(rect: NSRect(x: 16, y: 2, width: 14, height: 5)).fill()
    let s = line([(42, 20), (24, 20), (24, 31), (40, 31), (40, 43), (21, 43)])
    s.lineWidth = 6; s.stroke()
}

func render(_ size: Int) throws -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 1024, height: 1024)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "--appiconset" {
    let dir = URL(fileURLWithPath: args[2])
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var images: [String] = []
    for pt in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
            try render(pt * scale).write(to: dir.appendingPathComponent(name))
            images.append(#"    { "idiom" : "mac", "size" : "\#(pt)x\#(pt)", "scale" : "\#(scale)x", "filename" : "\#(name)" }"#)
        }
    }
    let json = "{\n  \"images\" : [\n\(images.joined(separator: ",\n"))\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
    try json.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
} else if args.count == 2 {
    try render(1024).write(to: URL(fileURLWithPath: args[1]))
} else {
    print("usage: swift render.swift <out.png> | --appiconset <dir>")
}
