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

enum PaperCurl: Equatable {
    case flat, left(CGFloat), right(CGFloat)

    // The stock's curl occupies roughly a quarter of each side.
    func extent(in size: CGSize) -> CGSize {
        switch self {
        case .flat: return .zero
        case .left(let scale), .right(let scale):
            return CGSize(width: min(size.width * 0.26, size.height * 0.50) * scale,
                          height: min(size.height * 0.26, size.width * 0.26) * scale)
        }
    }
}

extension Note {
    var curl: PaperCurl {
        guard style.shape != .circle else { return .flat }
        // UUID bytes are random at creation and stable across launches, unlike hashValue.
        let bytes = id.uuid
        let scale = 0.40 + 0.68 * CGFloat(bytes.1) / 255
        switch bytes.0 % 6 {
        case 0, 1: return .left(scale)
        case 2, 3: return .flat
        default: return .right(scale)
        }
    }
}

struct PaperEdge: Shape {
    let kind: SheetShape
    var curl: PaperCurl = .right(1)
    func path(in rect: CGRect) -> Path {
        if kind == .circle { return Path(ellipseIn: rect) }
        let w = rect.width, h = rect.height
        let r = min(8, min(w, h) * 0.035)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.addLine(to: CGPoint(x: w-r, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w,y: 0))
        let fold = curl.extent(in:rect.size)
        if curl == .flat {
            p.addLine(to: CGPoint(x:w, y:h-r))
            p.addQuadCurve(to: CGPoint(x:w-r, y:h), control: CGPoint(x:w, y:h))
        } else {
            p.addLine(to: CGPoint(x:w, y:h-fold.height))
            p.addCurve(to: CGPoint(x:w-fold.width, y:h),
                       control1: CGPoint(x:w, y:h-0.45*fold.height),
                       control2: CGPoint(x:w-0.14*fold.width, y:h-0.25*fold.height))
        }
        if kind == .torn {
            for i in 1...123 {
                let x = (w-max(r,fold.width)) * (1-Double(i)/123)
                p.addLine(to: CGPoint(x: x,y: h-min(1,h/140)*(5+sin(Double(i)*1.92)*1.4+cos(Double(i)*0.43)*1.7+sin(Double(i)*0.15)*2)))
            }
        } else {
            p.addLine(to: CGPoint(x: r,y: h))
            p.addQuadCurve(to: CGPoint(x: 0,y: h-r), control: CGPoint(x: 0,y: h))
        }
        p.closeSubpath()
        if case .left = curl { p = p.applying(CGAffineTransform(a:-1,b:0,c:0,d:1,tx:w,ty:0)) }
        return p.offsetBy(dx:rect.minX,dy:rect.minY)
    }
}

struct Paper: View {
    var style: PaperStyle
    var curl: PaperCurl = .right(1)
    var compact = false
    var body: some View {
        let shape = PaperEdge(kind:style.shape,curl:style.shape == .circle ? .flat : curl)
        ZStack {
            if style.shadow { CastShadow(shape:shape,compact:compact) }
            PaperTexture(tint:style.tint,curl:shape.curl)
                .clipShape(shape)
            if style.ruled == true {
                Canvas { context, size in
                    let step = compact ? 34.0:40.0
                    for y in stride(from:step,to:size.height-9,by:step) {
                        var line = Path()
                        line.move(to:.init(x:15,y:y))
                        line.addLine(to:.init(x:size.width-15,y:y))
                        context.stroke(line,with:.color(.black.opacity(0.12)),lineWidth:0.8)
                    }
                }.clipShape(shape)
            }
            if style.shape == .circle { Circle().stroke(.white.opacity(0.55),lineWidth:1) }
        }
        .overlay(alignment:.top) {
            PaperFastener(kind:style.fastener, compact:compact)
        }.allowsHitTesting(false)
    }
}

// All attachments use the top edge of the sheet as their origin.
struct PaperFastener: View {
    let kind: Fastener
    var compact = false
    var thumbnail = false

    var body: some View {
        GeometryReader { geo in
            let scale: CGFloat = thumbnail ? 0.62 : (compact ? 0.7 : 1)
            let center = geo.size.width / 2
            switch kind {
            case .tape:
                let width = thumbnail ? 37 : geo.size.width * 0.39
                TapeStrip().fill(LinearGradient(colors:[Color(rgb:0xE5DDCA),Color(rgb:0xD1C9B3)], startPoint:.top, endPoint:.bottom))
                    .overlay(Image(nsImage:Stationery.sheets[.cream]!.flat).resizable().opacity(0.22).clipShape(TapeStrip()))
                    .overlay(TapeStrip().stroke(.white.opacity(0.68),lineWidth:0.65))
                    .frame(width:width,height:min(28,width * (thumbnail ? 0.34 : 0.215)))
                    .opacity(0.58).shadow(color:.black.opacity(0.13),radius:0.8,y:0.8)
                    .rotationEffect(.degrees(compact ? -2 : -3))
                    .position(x:center,y:1)
            case .pin:
                PushPin().scaleEffect(scale).position(x:center-2*scale,y:5*scale)
            case .clip:
                PaperClip().rotationEffect(.degrees(-11)).scaleEffect(scale).position(x:center,y:7*scale)
            case .none:
                EmptyView()
            }
        }.accessibilityHidden(true)
    }
}

private struct TapeStrip: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth = max(4,Int(rect.height / 2.4))
        return Path { path in
            for side in [0,1] {
                for i in 0...teeth*2 {
                    let cut: CGFloat = i.isMultiple(of:2) ? 0 : 0.95
                    let y = rect.height * CGFloat(i) / CGFloat(teeth*2)
                    let point = side == 0 ? CGPoint(x:cut,y:y) : CGPoint(x:rect.width-cut,y:rect.height-y)
                    if side == 0 && i == 0 { path.move(to:point) } else { path.addLine(to:point) }
                }
            }
            path.closeSubpath()
        }
    }
}

private struct PushPin: View {
    var body: some View {
        ZStack {
            Ellipse().fill(.black.opacity(0.26)).frame(width:25,height:14)
                .rotationEffect(.degrees(24)).blur(radius:3).offset(x:8,y:11)
            Ellipse().fill(Color(rgb:0x521509).opacity(0.48)).frame(width:19,height:12)
                .rotationEffect(.degrees(-25)).blur(radius:1).offset(x:5,y:9)
            Image(nsImage:Stationery.pushPin).resizable().interpolation(.high)
                .frame(width:29,height:29)
        }
    }
}

private struct PaperClip: View {
    var body: some View {
        // The short inner loop sits behind the sheet. The top bend bridges the edge.
        let clip = Image(nsImage:Stationery.paperClip).resizable().interpolation(.high)
        ZStack {
            clip.opacity(0.16).blur(radius:0.6)
            clip.mask {
                Path { path in
                    path.move(to:.zero)
                    path.addLine(to:CGPoint(x:22,y:0))
                    path.addLine(to:CGPoint(x:22,y:17))
                    path.addLine(to:CGPoint(x:0,y:13))
                    path.closeSubpath()
                    path.addRect(CGRect(x:0,y:10,width:5.2,height:34))
                    path.addRect(CGRect(x:15.4,y:10,width:6.6,height:34))
                    path.addRect(CGRect(x:0,y:36.5,width:22,height:7.5))
                }
            }.shadow(color:.black.opacity(0.42),radius:0.65,x:0.65,y:0.9)
        }.frame(width:22,height:44)
    }
}

struct MarkdownBody: View {
    let note: Note
    var compact = false
    var desktop = false
    var toggle: (Int) -> Void
    var body: some View {
        let style = note.style
        let points = compact ? min(22, style.size * 0.88) : style.size
        let centered = style.sketch == .coffee || (!compact && (style.shape == .circle || style.shape == .strip) && note.lines.count == 1)
        let manualDone = note.manual == .done && note.progress.total == 0
        VStack(alignment: .leading, spacing: compact ? 7 : 11) {
            if style.sketch == .coffee {
                InkSketch(kind:.coffee).frame(width:compact ? 144:170,height:compact ? 108:128)
                    .frame(maxWidth:.infinity).padding(.top,5)
            }
            if note.text.isEmpty { Text("点此开始书写…").opacity(0.52).font(style.font(points)) }
            else {
                ForEach(note.lines) { line in
                    HStack(alignment: .top, spacing: compact ? 10 : 13) {
                        if manualDone && line.id == 0 {
                            Image(systemName:"checkmark").bold().foregroundStyle(Color(rgb:0x439441))
                        }
                        if let checked = line.checked {
                            Button { toggle(line.id) } label: {
                                PenCheck(checked:checked).stroke(Color(rgb:style.ink),style:StrokeStyle(lineWidth:points*0.077,lineCap:.round,lineJoin:.round))
                                    .frame(width:points*0.78,height:points*0.78)
                                    .padding(.top,points*0.22).padding(.horizontal,1)
                                    .padding(.horizontal,6).padding(.vertical,3).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .background { if desktop { CursorArea(cursor:.pointingHand) } }
                                .padding(.horizontal,-6).padding(.vertical,-3)
                                .accessibilityLabel(checked ? "取消勾选" : "勾选")
                        } else if let bullet = line.bullet { Text(bullet) }
                        let attributed = try? AttributedString(markdown: line.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
                        Text(attributed ?? AttributedString(line.body))
                            .font(style.sketch == .coffee ? .custom("BradleyHandITCTT-Bold",size:points*1.05) : style.font(line.heading == 0 ? points : points * (line.heading == 1 ? 1.18 : 1.10)))
                            .bold(line.heading > 0 && style.face == .system)
                            .tracking(style.face == .pen ? 0.9 : 0.3)
                            .overlay(alignment:.bottom) {
                                if line.heading == 1 {
                                    Underline().stroke(Color(rgb:style.ink),style:StrokeStyle(lineWidth:1.55,lineCap:.round))
                                        .frame(height:4).offset(y:4)
                                }
                            }.padding(.bottom,line.heading == 1 ? 9 : 0)
                            .fixedSize(horizontal:false, vertical:true)
                    }.font(style.font(points))
                        .frame(maxWidth:.infinity,alignment:centered ? .center : .leading)
                }
            }
            if style.sketch == .bicycle || style.sketch == .smile {
                InkSketch(kind:style.sketch ?? .smile).frame(width:84,height:63)
                    .frame(maxWidth:.infinity,alignment:style.sketch == .smile ? .center:.trailing)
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

struct Underline: Shape {
    func path(in rect:CGRect) -> Path {
        Path { p in
            p.move(to:CGPoint(x:0,y:4))
            p.addQuadCurve(to:CGPoint(x:rect.width,y:2),control:CGPoint(x:rect.midX,y:-1.5))
        }
    }
}

struct PenCheck: Shape {
    let checked: Bool
    func path(in rect:CGRect) -> Path {
        let r = rect.width
        return Path { p in
            p.move(to:CGPoint(x:0,y:r*0.03))
            p.addLine(to:CGPoint(x:r*0.94,y:0))
            p.addLine(to:CGPoint(x:r,y:r*0.96))
            p.addLine(to:CGPoint(x:r*0.05,y:r))
            p.closeSubpath()
            if checked {
                p.move(to:CGPoint(x:r*0.22,y:r*0.40))
                p.addLine(to:CGPoint(x:r*0.49,y:r*0.74))
                p.addQuadCurve(to:CGPoint(x:r*1.23,y:-r*0.26),control:CGPoint(x:r*0.81,y:r*0.12))
            }
        }
    }
}
