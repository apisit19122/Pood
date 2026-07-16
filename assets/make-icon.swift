import AppKit

let canvasSize = 1024
let canvas = CGSize(width: canvasSize, height: canvasSize)
let outputURL = URL(fileURLWithPath: "assets/icon-1024.png")

func color(hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    let red = CGFloat((hex >> 16) & 0xFF) / 255
    let green = CGFloat((hex >> 8) & 0xFF) / 255
    let blue = CGFloat(hex & 0xFF) / 255
    return CGColor(red: red, green: green, blue: blue, alpha: alpha)
}

func strokeWave(
    in context: CGContext,
    start: CGPoint,
    control1: CGPoint,
    control2: CGPoint,
    end: CGPoint
) {
    context.beginPath()
    context.move(to: start)
    context.addCurve(to: end, control1: control1, control2: control2)
    context.strokePath()
}

try FileManager.default.createDirectory(
    at: outputURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

guard let context = CGContext(
    data: nil,
    width: canvasSize,
    height: canvasSize,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("ไม่สามารถสร้าง canvas สำหรับไอคอนได้")
}

context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)
context.translateBy(x: 0, y: canvas.height)
context.scaleBy(x: 1, y: -1)

let bounds = CGRect(origin: .zero, size: canvas)
let background = CGPath(
    roundedRect: bounds,
    cornerWidth: 232,
    cornerHeight: 232,
    transform: nil
)
context.addPath(background)
context.clip()

let gradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [color(hex: 0x1E3A8A), color(hex: 0x7C3AED)] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(
    gradient,
    start: CGPoint(x: 136, y: 136),
    end: CGPoint(x: 888, y: 888),
    options: []
)

context.setStrokeColor(color(hex: 0xFFFFFF, alpha: 0.5))
context.setLineWidth(30)
context.setLineCap(.round)

strokeWave(
    in: context,
    start: CGPoint(x: 310, y: 414),
    control1: CGPoint(x: 245, y: 454),
    control2: CGPoint(x: 245, y: 570),
    end: CGPoint(x: 310, y: 610)
)
strokeWave(
    in: context,
    start: CGPoint(x: 714, y: 414),
    control1: CGPoint(x: 779, y: 454),
    control2: CGPoint(x: 779, y: 570),
    end: CGPoint(x: 714, y: 610)
)

context.setLineWidth(28)
strokeWave(
    in: context,
    start: CGPoint(x: 232, y: 354),
    control1: CGPoint(x: 148, y: 410),
    control2: CGPoint(x: 148, y: 614),
    end: CGPoint(x: 232, y: 670)
)
strokeWave(
    in: context,
    start: CGPoint(x: 792, y: 354),
    control1: CGPoint(x: 876, y: 410),
    control2: CGPoint(x: 876, y: 614),
    end: CGPoint(x: 792, y: 670)
)

context.setFillColor(color(hex: 0xFFFFFF))
let microphone = CGPath(
    roundedRect: CGRect(x: 422, y: 248, width: 180, height: 334),
    cornerWidth: 90,
    cornerHeight: 90,
    transform: nil
)
context.addPath(microphone)
context.fillPath()

context.setStrokeColor(color(hex: 0xFFFFFF))
context.setLineWidth(40)
context.setLineCap(.round)
context.setLineJoin(.round)
context.beginPath()
context.move(to: CGPoint(x: 352, y: 476))
context.addCurve(
    to: CGPoint(x: 672, y: 476),
    control1: CGPoint(x: 352, y: 665),
    control2: CGPoint(x: 672, y: 665)
)
context.strokePath()

context.beginPath()
context.move(to: CGPoint(x: 512, y: 656))
context.addLine(to: CGPoint(x: 512, y: 790))
context.move(to: CGPoint(x: 424, y: 790))
context.addLine(to: CGPoint(x: 600, y: 790))
context.strokePath()

guard let image = context.makeImage() else {
    fatalError("ไม่สามารถสร้างภาพไอคอนได้")
}

let bitmap = NSBitmapImageRep(cgImage: image)
guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("ไม่สามารถเข้ารหัสไอคอนเป็น PNG ได้")
}

try pngData.write(to: outputURL)
