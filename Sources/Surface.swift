import AppKit
import SwiftUI
import ImageIO

@MainActor
enum Stationery {
    // Downsample the metal highlights before SwiftUI scales and rotates each sheet.
    private static func fastener(_ name: String) -> NSImage {
        let url = Bundle.main.url(forResource:name,withExtension:"png")!
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:180]
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)!
        return NSImage(cgImage:image, size:.zero)
    }
    static let paperClip = fastener("PaperClip")

    // Sample plain fibres below the printed adhesive band and left of the fold.
    private static let stock: CGImage = {
        let url = Bundle.main.url(forResource:"Paper",withExtension:"png")!
        let source = CGImageSourceCreateWithURL(url as CFURL,nil)!
        let image = CGImageSourceCreateImageAtIndex(source,0,nil)!
        let crop = image.cropping(to:CGRect(x:56,y:166,width:756,height:image.height-166-48))!
        let context = bitmap()
        context.interpolationQuality = .high
        context.draw(crop,in:CGRect(x:0,y:0,width:context.width,height:context.height))
        return context.makeImage()!
    }()

    private static func bitmap() -> CGContext {
        CGContext(data:nil,width:384,height:416,bitsPerComponent:8,bytesPerRow:0,
                  space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private static var sheets: [Tint:NSImage] = [:]
    static func retainSheets(for tints: Set<Tint>) {
        sheets = sheets.filter { tints.contains($0.key) }
    }
    static func sheet(_ tint: Tint) -> NSImage {
        if let cached = sheets[tint] { return cached }
        let image: CGImage
        if tint == .lemon { image = stock }
        else {
            let context = bitmap()
            context.draw(stock,in:CGRect(x:0,y:0,width:context.width,height:context.height))
            // Apply the original colour matrix in sRGB without a GPU context per sheet.
            let rgb = [tint.hex >> 16, (tint.hex >> 8) & 255, tint.hex & 255]
            let bytes = context.data!.assumingMemoryBound(to:UInt8.self)
            for y in 0..<context.height {
                var pixel = bytes.advanced(by:y*context.bytesPerRow)
                for _ in 0..<context.width {
                    let light = 24*Int(pixel[0]) + 80*Int(pixel[1]) + 10*Int(pixel[2])
                    for i in 0..<3 { pixel[i] = UInt8(min(Int(pixel[3]), (light*rgb[i]+12750)/25500)) }
                    pixel += 4
                }
            }
            image = context.makeImage()!
        }
        let result = NSImage(cgImage:image,size:NSSize(width:188,height:284))
        sheets[tint] = result
        return result
    }
}

struct PaperTexture: View {
    let tint: Tint
    var body: some View {
        Image(nsImage:Stationery.sheet(tint)).resizable().interpolation(.high)
    }
}

// A more saturated shade of each stock keeps bends in the paper's own hue.
extension Tint {
    var edgeColor: Color {
        switch self {
        case .lemon: return Color(rgb:0xDEA633)
        case .peach: return Color(rgb:0xDA897B)
        case .blue: return Color(rgb:0x77ABDA)
        case .green: return Color(rgb:0x95BA61)
        case .violet: return Color(rgb:0xAC91DF)
        case .cream: return Color(rgb:0xD7AF76)
        default:
            let edge = [16,8,0].reduce(0) { $0 * 256 + ((hex >> $1) & 255) * 3 / 4 }
            return Color(rgb:edge)
        }
    }
}

// The coloured ridge and the ink use the same coordinates on the sheet.
struct PaperCrease {
    let start: CGPoint
    let end: CGPoint
    let width: CGFloat
    let strength: CGFloat

    var length: CGFloat { hypot(end.x-start.x,end.y-start.y) }

    func displacement(at point: CGPoint) -> CGSize {
        let dx = end.x-start.x, dy = end.y-start.y
        let x = point.x-start.x, y = point.y-start.y
        let along = (x*dx+y*dy)/(dx*dx+dy*dy)
        guard along >= 0, along < 1 else { return .zero }
        let distance = (y*dx-x*dy)/length - 0.03*width
        let across = distance / (width * (0.58 - 0.28*along))
        guard abs(across) < 1 else { return .zero }
        let falloff = 1 - across*across
        let rise = strength * (1 - along*along) * falloff * falloff
        return CGSize(width:-0.56*rise*dy/length, height:-1.55*rise)
    }
}

struct PaperRelief {
    static let space = "DeskPaper.sheet"
    let creases: [PaperCrease]

    init(curl: PaperCurl, size: CGSize) {
        let w = size.width, h = size.height, span = min(w,h)
        guard curl.wrinkle > 0, span > 80 else { creases = []; return }
        let x = w * (0.38 + 0.28 * curl.bias)
        creases = [
            PaperCrease(start:CGPoint(x:curl.left ? w-x : x,y:h+3),
                        end:CGPoint(x:w*(0.27+0.45*curl.aspect),y:h*(0.41+0.28*curl.reach)),
                        width:span*0.23,strength:curl.wrinkle),
            PaperCrease(start:CGPoint(x:curl.left ? w : 0,y:h*(0.28+0.46*curl.bias)),
                        end:CGPoint(x:w*(0.29+0.39*curl.reach),y:h*(0.38+0.23*curl.aspect)),
                        width:span*0.15,strength:curl.wrinkle),
            PaperCrease(start:CGPoint(x:curl.left ? 0 : w,y:h*(0.16+0.24*curl.aspect)),
                        end:CGPoint(x:x,y:h*(0.25+0.26*curl.reach)),
                        width:span*0.26,strength:curl.wrinkle*0.72)
        ]
    }

    func offset(at point: CGPoint) -> CGSize {
        var delta = CGSize.zero
        for crease in creases {
            let d = crease.displacement(at:point)
            delta.width += d.width
            delta.height += d.height
        }
        return CGSize(width:min(0.8,max(-0.8,delta.width)),height:max(-1.8,delta.height))
    }

    func stroke(width: CGFloat, origin: CGPoint, height: (CGFloat) -> CGFloat) -> Path {
        let steps = max(1,Int(width/3))
        return Path { path in
            for i in 0...steps {
                let t = CGFloat(i)/CGFloat(steps)
                let x = width*t, y = height(t)
                let d = offset(at:CGPoint(x:origin.x+x,y:origin.y+y))
                let p = CGPoint(x:x+d.width,y:y+d.height)
                if i == 0 { path.move(to:p) } else { path.addLine(to:p) }
            }
        }
    }

    // Sample both sides of a glyph to match the local slope without changing layout.
    func transform(for rect: CGRect, origin: CGPoint) -> CGAffineTransform {
        let center = CGPoint(x:origin.x+rect.midX,y:origin.y+rect.midY)
        let half = max(4,rect.width/2)
        let a = offset(at:CGPoint(x:center.x-half,y:center.y))
        let b = offset(at:CGPoint(x:center.x+half,y:center.y))
        let delta = offset(at:center)
        let slope = max(-0.055,min(0.055,(b.height-a.height)/(2*half)))
        let scale = (b.width-a.width)/(2*half)
        return CGAffineTransform(a:1+scale,b:slope,c:0,d:1,tx:delta.width-scale*rect.midX,ty:delta.height-slope*rect.midX)
    }
}

private struct CreaseLight: View {
    let crease: PaperCrease
    let tint: Color

    var body: some View {
        let start = crease.start, end = crease.end
        let length = crease.length, width = crease.width
        let color = tint.opacity(0.18 * crease.strength)
        Path { p in
            p.move(to:CGPoint(x:0,y:0))
            p.addCurve(to:CGPoint(x:length,y:width*0.54),
                       control1:CGPoint(x:length*0.36,y:width*0.31),
                       control2:CGPoint(x:length*0.49,y:width*0.19))
            p.addCurve(to:CGPoint(x:0,y:width),
                       control1:CGPoint(x:length*0.6,y:width*0.63),
                       control2:CGPoint(x:length*0.39,y:width*0.55))
            p.closeSubpath()
        }
        .fill(LinearGradient(stops:[.init(color:color.opacity(0),location:0),
                                    .init(color:color.opacity(0.12),location:0.37),
                                    .init(color:color.opacity(0.8),location:0.53),
                                    .init(color:color.opacity(0),location:0.62)],
                             startPoint:.top,endPoint:.bottom))
        .frame(width:length,height:width)
        .rotationEffect(.radians(atan2(end.y-start.y,end.x-start.x)),anchor:.leading)
        .offset(x:start.x,y:start.y-width/2)
    }
}

struct PaperLighting: View {
    let shape: PaperEdge
    let tint: Tint

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let curl = shape.curl
            let color = tint.edgeColor
            // A broad roll can cover the entire loose edge without showing the back.
            LinearGradient(stops:[.init(color:color.opacity(0),location:0),
                                  .init(color:color.opacity(0.10),location:0.61),
                                  .init(color:color.opacity(0.025),location:0.84),
                                  .init(color:color.opacity(0.17),location:1)],
                           startPoint:UnitPoint(x:0.45,y:0.74 - 0.14 * curl.lift),
                           endPoint:UnitPoint(x:0.45 + 0.06 * (curl.bias - 0.5),y:1))
                .opacity(curl.corner == nil ? 1 : 0.45)
            let relief = PaperRelief(curl:curl,size:size)
            ForEach(relief.creases.indices,id: \.self) { index in
                CreaseLight(crease:relief.creases[index],tint:color)
            }
            if size.width > 0, size.height > 0, shape.kind.curls, let corner = curl.corner {
                let bend = PaperBend(curl:curl,size:size)
                let top = corner == .upper
                let lift = shape.elevations(in:size).near
                let transform = CGAffineTransform(translationX:curl.left ? 0 : size.width, y:top ? 0 : size.height-lift)
                    .scaledBy(x:curl.left ? 1 : -1,y:top ? 1 : -1)
                let ridge = bend.axisPoint(bend.tangent)
                let tip = bend.axisPoint(1)
                let tone = min(1,bend.angle / (.pi / 2))
                let shade = Gradient(stops:[.init(color:color.opacity(0),location:0),
                                            .init(color:color.opacity(0.06 * tone),location:0.65),
                                            .init(color:color.opacity(0.28 * tone),location:1)])
                let unit = { (point: CGPoint) in
                    let p = point.applying(transform)
                    return UnitPoint(x:p.x/size.width,y:p.y/size.height)
                }
                Path(CGRect(origin:.zero,size:bend.span)).applying(transform)
                    .fill(LinearGradient(gradient:shade,startPoint:unit(bend.axisPoint(0)),endPoint:unit(ridge)))
                if bend.tangent < 1, hypot(tip.x-ridge.x,tip.y-ridge.y) > 0.1 {
                    bend.reverse.applying(transform)
                        .fill(LinearGradient(colors:[color.opacity(0.44),color.opacity(0.18)],
                                             startPoint:unit(ridge),endPoint:unit(tip)))
                }
            }
        }
    }
}

// TextRenderer draws already shaped glyphs, preserving Markdown, ligatures and line breaks.
@available(macOS 15.0, *)
private struct CreasedText: TextRenderer {
    let relief: PaperRelief
    let origin: CGPoint

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                for glyph in run {
                    var ink = context
                    ink.concatenate(relief.transform(for:glyph.typographicBounds.rect,origin:origin))
                    ink.draw(glyph,options:.disablesSubpixelQuantization)
                }
            }
        }
    }
}

extension View {
    @ViewBuilder func paperInk(_ curl: PaperCurl, text: Bool = false) -> some View {
        if curl.wrinkle == 0 {
            self
        } else if #available(macOS 15.0, *), text {
            // The original text measures the line. Resolve the paper position only
            // after layout so a scrolling paragraph responds to the fixed creases.
            hidden().overlay(alignment:.topLeading) {
                GeometryReader { proxy in
                    if let sheet = proxy.bounds(of:.named(PaperRelief.space)) {
                        let relief = PaperRelief(curl:curl,size:sheet.size)
                        self.textRenderer(CreasedText(relief:relief,origin:CGPoint(x:-sheet.minX,y:-sheet.minY)))
                    } else { self }
                }
            }
        } else {
            visualEffect { ink, proxy in
                let sheet = proxy.bounds(of:.named(PaperRelief.space)) ?? .zero
                let relief = PaperRelief(curl:curl,size:sheet.size)
                let transform = relief.transform(for:CGRect(origin:.zero,size:proxy.size),
                                                 origin:CGPoint(x:-sheet.minX,y:-sheet.minY))
                return ink.transformEffect(transform)
            }
        }
    }
}
