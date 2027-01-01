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
            if style.tape {
                GeometryReader { geo in
                    Rectangle().fill(LinearGradient(colors:[Color(rgb:0xDCD6C9),Color(rgb:0xCEC4AF)],startPoint:.topLeading,endPoint:.bottomTrailing))
                        .overlay(Image(nsImage:Stationery.sheets[.cream]!.flat).resizable().opacity(0.12))
                        .overlay(Rectangle().stroke(.white.opacity(0.64),lineWidth:0.8))
                        .opacity(0.55).shadow(color:.black.opacity(0.08),radius:1,y:1)
                        .frame(width:geo.size.width*0.39,height:min(32,geo.size.width*0.083))
                        .rotationEffect(.degrees(compact ? -2 : -3))
                        .position(x:geo.size.width/2,y:1)
                }
            }
        }.allowsHitTesting(false)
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
