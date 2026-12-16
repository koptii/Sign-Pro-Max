import AppKit
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let rect = CGRect(x: 0,y: 0,width: 1024,height: 1024)
let mint = NSColor(srgbRed: 0.29, green: 1, blue: 0.8, alpha: 1)
let navy = NSColor(srgbRed: 0.02, green: 0.045, blue: 0.09, alpha: 1)
NSGradient(starting: navy, ending: NSColor(srgbRed: 0.07, green: 0.25, blue: 0.3, alpha: 1))!.draw(in: rect, angle: 62)
let seal = NSBezierPath()
for i in 0..<480 {
    let a = Double(i) * .pi / 240
    let r = 351 + 14*cos(12*a)
    let p = CGPoint(x: 512+r*cos(a), y: 512+r*sin(a))
    if i == 0 { seal.move(to: p) } else { seal.line(to: p) }
}
seal.close()
NSGradient(starting: NSColor(srgbRed: 0.03, green: 0.68, blue: 0.72, alpha: 1), ending: mint)!.draw(in: seal, angle: 65)
let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 225, dy: 225))
navy.setFill()
ring.fill()
let check = NSBezierPath()
check.move(to: CGPoint(x: 351, y: 508))
check.line(to: CGPoint(x: 464, y: 397))
check.line(to: CGPoint(x: 683, y: 629))
check.lineWidth = 81
check.lineCapStyle = .round
check.lineJoinStyle = .round
mint.setStroke()
check.stroke()
let opaque = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
opaque.draw(bitmap.cgImage!, in: rect)
try NSBitmapImageRep(cgImage: opaque.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/Icon.png"))

for size in [16, 32, 64, 128, 256, 512, 1024] {
    let icons = "App/Assets.xcassets/AppIcon.appiconset/"
    let resize = Process()
    resize.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
    resize.arguments = ["-Z", String(size), icons + "Icon.png", "--out", icons + "Mac\(size).png"]
    try resize.run()
    resize.waitUntilExit()
    precondition(resize.terminationStatus == 0)
}
