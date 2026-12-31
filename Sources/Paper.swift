import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
    }
}

extension PaperStyle {
    func font(_ points: CGFloat) -> Font {
        switch face {
        case .pen: return .custom("HanziPenSC-W3", size: points)
        case .kai: return .custom("STKaitiSC-Regular", size: points)
        case .song: return .custom("STSongti-SC-Regular", size: points)
        case .mono: return .system(size: points, design: .monospaced)
        case .system: return .system(size: points)
        }
    }
}

struct PaperEdge: Shape {
    let kind: SheetShape
    func path(in rect: CGRect) -> Path {
        if kind == .circle { return Path(ellipseIn: rect) }
        let w = rect.width, h = rect.height
        let r = min(w, h) * 0.018
        var p = Path()
        p.move(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.addLine(to: CGPoint(x: w-r, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w,y: 0))
        let curl = min(w,h)*0.13
        p.addLine(to: CGPoint(x: w, y: h-curl))
        p.addQuadCurve(to: CGPoint(x: w-curl, y: h), control: CGPoint(x: w-3, y: h-3))
        if kind == .torn {
            for i in 1...80 {
                let x = (w-curl) * (1-Double(i)/80)
                p.addLine(to: CGPoint(x: x,y: h-abs(sin(Double(i)*1.92)*4+cos(Double(i)*0.43)*2)))
            }
        } else {
            p.addLine(to: CGPoint(x: r,y: h))
            p.addQuadCurve(to: CGPoint(x: 0,y: h-r), control: CGPoint(x: 0,y: h))
        }
        p.closeSubpath()
        return p
    }
}

struct Paper: View {
    var style: PaperStyle
    var compact = false
    private static let grain: NSImage = {
        let n = 150
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 1, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceWhite,
            bytesPerRow: n, bitsPerPixel: 8)!
        for i in 0..<(n*n) { rep.bitmapData![i] = UInt8.random(in: 0...255) }
        let image = NSImage(size: NSSize(width: n, height: n))
        image.addRepresentation(rep)
        return image
    }()
    var body: some View {
        let shape = PaperEdge(kind: style.shape)
        let color = Color(rgb: style.tint.hex)
        ZStack {
            shape.fill(color)
                .shadow(color: .black.opacity(style.shadow ? 0.19 : 0), radius: compact ? 4 : 6, y: compact ? 5 : 8)
            LinearGradient(colors: [.black.opacity(0.045), .white.opacity(0.16), .white.opacity(0.24), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(Image(nsImage: Self.grain).resizable(resizingMode: .tile).opacity(0.076).blendMode(.multiply))
                .clipShape(shape)
            shape.stroke(.white.opacity(0.55), lineWidth: 0.9)
            if style.shape != .circle {
                GeometryReader { proxy in
                    let w = proxy.size.width, h = proxy.size.height, r = min(w,h)*0.13
                    Path { path in
                        path.move(to: CGPoint(x:w-r,y:h))
                        path.addQuadCurve(to: CGPoint(x:w,y:h-r), control: CGPoint(x:w-3,y:h-3))
                        path.addCurve(to: CGPoint(x:w-r,y:h), control1: CGPoint(x:w-4,y:h-3), control2: CGPoint(x:w-r+6,y:h-r))
                    }.fill(LinearGradient(colors:[.white.opacity(0.95), color, .black.opacity(0.18)], startPoint:.topLeading, endPoint:.bottomTrailing))
                    .shadow(color: .black.opacity(0.14), radius: 2, x: -1,y: -1)
                }
            }
        }
        .overlay(alignment: .top) {
            if style.tape {
                Rectangle().fill(Color(red:0.95,green:0.89,blue:0.78).opacity(0.67))
                    .overlay(Image(nsImage: Self.grain).resizable(resizingMode: .tile).opacity(0.12))
                    .overlay(Rectangle().stroke(.white.opacity(0.35), lineWidth: 0.7))
                    .frame(width: compact ? 75 : 96,height: compact ? 20 : 26)
                    .rotationEffect(.degrees(-4)).offset(y: compact ? -8 : -11)
            }
        }.allowsHitTesting(false)
    }
}

struct MarkdownBody: View {
    let note: Note
    var compact = false
    var toggle: (Int) -> Void
    var body: some View {
        let style = note.style
        let points = compact ? min(19, style.size * 0.84) : style.size
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            if note.text.isEmpty { Text("点此开始书写…").opacity(0.52).font(style.font(points)) }
            else {
                ForEach(note.lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let checked = line.checked {
                            Button { toggle(line.id) } label: {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(checked ? Color(rgb:0x427448) : Color(rgb:style.ink))
                                    .font(.system(size:points * 0.9))
                            }.buttonStyle(.plain).accessibilityLabel(checked ? "取消勾选" : "勾选")
                        } else if let bullet = line.bullet { Text(bullet) }
                        let attributed = try? AttributedString(markdown: line.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
                        Text(attributed ?? AttributedString(line.body))
                            .font(style.font(line.heading == 0 ? points : points * (line.heading == 1 ? 1.26 : 1.10)))
                            .bold(line.heading > 0).strikethrough(line.checked == true)
                            .opacity(line.checked == true ? 0.62 : 1)
                            .fixedSize(horizontal:false, vertical:true)
                    }.font(style.font(points))
                }
            }
        }.foregroundStyle(Color(rgb:style.ink)).tint(.blue)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        })
    }
}

// Use the property wrapper with Command Line Tools SDKs lacking SwiftUIMacros.
typealias ViewState<Value> = SwiftUI.State<Value>
