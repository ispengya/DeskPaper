import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
    }
}

extension Typeface {
    private var postScriptName: String? {
        switch self {
        case .pen: return "HanziPenSC-W3"
        case .kai: return "STKaitiSC-Regular"
        case .song: return "STSongti-SC-Regular"
        case .system, .mono: return nil
        }
    }
    var sampleFont: NSFont {
        if let postScriptName, let font = NSFont(name:postScriptName,size:17) { return font }
        return self == .mono ? .monospacedSystemFont(ofSize:17,weight:.regular) : .systemFont(ofSize:17)
    }
    func font(_ points: CGFloat) -> Font {
        if let postScriptName { return .custom(postScriptName,size:points) }
        return .system(size:points,design:self == .mono ? .monospaced : .default)
    }
}

// Keep the paper grain upright. Only the outline and the light on it change sides.
struct PaperCurl: Equatable {
    enum Corner { case upper, lower }
    var corner: Corner? = .lower
    var left = false
    var reach: CGFloat = 0.72
    var aspect: CGFloat = 0.45
    var lift: CGFloat = 0.65
    var bias: CGFloat = 0.8
    var wrinkle: CGFloat = 0

    // Reserve space for the part of the tip that rolls into the writing area.
    var clearance: CGFloat { max(0,lift - 0.40) * (15 + 25 * reach) }
    var topInset: CGFloat { corner == .upper ? max(0,clearance - 10) : 0 }
    var bottomInset: CGFloat { corner == .lower ? clearance : 0 }

    func extent(in size: CGSize) -> CGSize {
        guard let corner else { return .zero }
        // Let the curl run along the edge while limiting how far it reaches into the text.
        let span = min(size.width, size.height * 2.1, 310) * (0.18 + 0.26 * reach)
        let width = span * (1.12 - 0.52 * aspect)
        let height = span * (0.34 + 0.58 * aspect)
        let limit: CGFloat = corner == .upper ? 51 : 46
        return CGSize(width:min(width, size.width * (corner == .upper ? 0.37 : 0.5)),
                      height:min(height, size.height * 0.45, limit))
    }
}

// Wrap the two free edges around a diagonal cylinder. Coordinates are in
// points measured inward from the original, unbent corner.
struct PaperBend {
    let span: CGSize
    let angle: CGFloat
    private let normal: CGPoint
    private let depth: CGFloat
    private let arcFraction: CGFloat

    init(curl: PaperCurl, size: CGSize) {
        span = curl.extent(in:size)
        angle = 0.62 + 2.02 * curl.lift
        let length = hypot(span.width,span.height)
        normal = length > 0 ? CGPoint(x:span.height/length,y:span.width/length) : .zero
        depth = span.width * normal.x
        arcFraction = 1 - 0.32 * curl.lift
    }

    // Past a quarter turn the silhouette stops at the tangent. The tip
    // projects back over the front of the sheet, exposing the reverse.
    var tangent: CGFloat { angle <= .pi/2 ? 1 : arcFraction * .pi / (2 * angle) }
    private func projectedLength(_ t: CGFloat) -> CGFloat {
        // Curvature ends before the tip. The short free end continues along
        // the tangent, keeping the two original cut edges straight there.
        let arc = arcFraction * sin(min(t / arcFraction, 1) * angle) / angle
        let tip = max(0,t - arcFraction) * cos(angle)
        return arc + tip
    }

    func axisPoint(_ t: CGFloat) -> CGPoint {
        let distance = depth * (1 - projectedLength(t))
        return CGPoint(x:normal.x * distance,y:normal.y * distance)
    }
    func edge(_ t: CGFloat, horizontal: Bool) -> CGPoint {
        let shift = depth * (t - projectedLength(t))
        return CGPoint(x:normal.x * shift + (horizontal ? span.width * (1-t) : 0),
                       y:normal.y * shift + (horizontal ? 0 : span.height * (1-t)))
    }

    func appendOutline(to path: inout Path, at origin: CGPoint, top: Bool) {
        func point(_ i: Int, horizontal: Bool) -> CGPoint {
            let p = edge(tangent * CGFloat(i)/12,horizontal:horizontal)
            return CGPoint(x:origin.x-p.x,y:origin.y + (top ? p.y : -p.y))
        }
        for i in 1...12 { path.addLine(to:point(i,horizontal:top)) }
        for i in (0...12).reversed() { path.addLine(to:point(i,horizontal:!top)) }
    }

    var reverse: Path {
        guard tangent < 1 else { return Path() }
        return Path { path in
            path.move(to:edge(tangent,horizontal:true))
            for i in 1...8 { path.addLine(to:edge(tangent + (1-tangent) * CGFloat(i)/8,horizontal:true)) }
            for i in (0..<8).reversed() { path.addLine(to:edge(tangent + (1-tangent) * CGFloat(i)/8,horizontal:false)) }
            path.closeSubpath()
        }
    }
}

extension Note {
    var curl: PaperCurl {
        // Use independent UUID bytes so the same note keeps its shape across launches.
        let b = id.uuid
        func unit(_ byte: UInt8) -> CGFloat { CGFloat(byte) / 255 }
        let corner: PaperCurl.Corner?
        switch b.0 % 10 {
        case 0...2: corner = .upper
        case 3...5: corner = .lower
        default: corner = nil
        }
        return PaperCurl(corner:style.shape == .circle ? nil : corner, left:b.1 < 128,
                         reach:unit(b.2), aspect:unit(b.3), lift:unit(b.4), bias:unit(b.5),
                         wrinkle:b.10 % 3 == 0 ? 0.55 + 0.45 * unit(b.11) : 0)
    }
}

struct PaperEdge: Shape {
    let kind: SheetShape
    var curl = PaperCurl()

    // Work with the curling side on the right. The top centre stays against the wall.
    func elevations(in size: CGSize) -> (near: CGFloat, far: CGFloat) {
        let rise = min(size.width, size.height * 1.5, 300) * (0.014 + 0.032 * curl.lift)
        return (rise * (0.25 + 0.75 * curl.bias), rise * (1 - 0.85 * curl.bias))
    }

    func path(in rect: CGRect) -> Path {
        if kind == .circle { return Path(ellipseIn:rect) }
        let w = rect.width, h = rect.height
        let r = min(6, min(w,h) * 0.032)
        let lift = elevations(in:rect.size)
        let bend = PaperBend(curl:curl,size:rect.size)
        let fold = bend.span
        let top = curl.corner == .upper, bottom = curl.corner == .lower
        let end = w - (bottom ? fold.width : r)
        var p = Path()
        p.move(to:CGPoint(x:0,y:r))
        p.addQuadCurve(to:CGPoint(x:r,y:0), control:.zero)
        p.addLine(to:CGPoint(x:w - (top ? fold.width : r), y:0))
        if top {
            bend.appendOutline(to:&p,at:CGPoint(x:w,y:0),top:true)
        } else {
            p.addQuadCurve(to:CGPoint(x:w,y:r), control:CGPoint(x:w,y:0))
        }
        let y = h - lift.near
        p.addCurve(to:CGPoint(x:w,y:y - (bottom ? fold.height : r)),
                   control1:CGPoint(x:w,y:h * 0.4), control2:CGPoint(x:w - lift.near * 0.28,y:h * 0.68))
        if bottom {
            bend.appendOutline(to:&p,at:CGPoint(x:w,y:y),top:false)
        } else {
            p.addQuadCurve(to:CGPoint(x:end,y:y),control:CGPoint(x:w,y:y))
        }
        if kind == .torn {
            for i in 1...123 {
                let t = CGFloat(i) / 123
                let tear = 5 + sin(Double(i)*1.92)*1.4 + cos(Double(i)*0.43)*1.7 + sin(Double(i)*0.15)*2
                let rise = lift.near * pow(1-t,3) + lift.far * pow(t,3)
                p.addLine(to:CGPoint(x:end*(1-t) + r*t, y:h-rise-min(1,h/140,t*12,(1-t)*12)*tear))
            }
        } else if curl.wrinkle > 0 {
            let mid = r + (end-r) * (0.38 + 0.28 * curl.bias)
            let ripple = min(4, h * 0.023) * curl.wrinkle
            p.addCurve(to:CGPoint(x:mid,y:h-ripple),control1:CGPoint(x:end*0.92,y:y),
                       control2:CGPoint(x:mid+(end-mid)*0.45,y:h-2*ripple))
            p.addCurve(to:CGPoint(x:r,y:h-lift.far),control1:CGPoint(x:mid*0.72,y:h),
                       control2:CGPoint(x:mid*0.43,y:h))
        } else {
            p.addCurve(to:CGPoint(x:r,y:h-lift.far), control1:CGPoint(x:end * 0.73,y:bottom ? y : h),
                       control2:CGPoint(x:end * 0.28,y:h))
        }
        p.addQuadCurve(to:CGPoint(x:0,y:h-lift.far-r), control:CGPoint(x:0,y:h-lift.far))
        p.addCurve(to:CGPoint(x:0,y:r), control1:CGPoint(x:lift.far * 0.28,y:h * 0.72),
                   control2:CGPoint(x:0,y:h * 0.35))
        p.closeSubpath()
        if curl.left { p = p.applying(CGAffineTransform(a:-1,b:0,c:0,d:1,tx:w,ty:0)) }
        return p.offsetBy(dx:rect.minX,dy:rect.minY)
    }
}

struct Paper: View {
    var style: PaperStyle
    var curl = PaperCurl()
    var compact = false
    var body: some View {
        let shape = PaperEdge(kind:style.shape,curl:curl)
        ZStack {
            if style.shadow {
                // Trace the entire sheet. Keep the attachment and ink out of the shadow.
                let scale: CGFloat = compact ? 0.68 : 1
                shape.fill(Color(rgb:style.tint.hex))
                    .shadow(color:Color(rgb:0x68513E).opacity(0.13),radius:1.8*scale,y:scale)
                    .shadow(color:Color(rgb:0x725B45).opacity(0.17),radius:6*scale,y:3.5*scale)
            }
            PaperTexture(tint:style.tint)
                .clipShape(shape)
            if style.ruled == true {
                GeometryReader { proxy in
                    let relief = PaperRelief(curl:curl,size:proxy.size)
                    Path { lines in
                        let step = compact ? 34.0:40.0
                        for y in stride(from:step,to:proxy.size.height-9,by:step) {
                            let width = max(0,proxy.size.width-30)
                            if relief.creases.isEmpty {
                                lines.move(to:CGPoint(x:15,y:y))
                                lines.addLine(to:CGPoint(x:15+width,y:y))
                            } else {
                                let rule = relief.stroke(width:width,origin:CGPoint(x:15,y:y)) { _ in 0 }
                                lines.addPath(rule.offsetBy(dx:15,dy:y))
                            }
                        }
                    }.stroke(.black.opacity(0.12),lineWidth:0.8)
                }.clipShape(shape)
            }
            PaperLighting(shape:shape,tint:style.tint).clipShape(shape)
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
                    .overlay(Image(nsImage:Stationery.sheet(.cream)).resizable().opacity(0.22).clipShape(TapeStrip()))
                    .overlay(TapeStrip().stroke(.white.opacity(0.68),lineWidth:0.65))
                    .frame(width:width,height:min(28,width * (thumbnail ? 0.34 : 0.215)))
                    .opacity(0.58)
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
            Ellipse().fill(Color(rgb:0xC86746).opacity(0.18)).frame(width:19,height:12)
                .rotationEffect(.degrees(-25)).offset(x:5,y:9)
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
            clip.opacity(0.16)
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
            }
        }.frame(width:22,height:44)
    }
}

struct MarkdownBody: View {
    let note: Note
    var compact = false
    var desktop = false
    var paperCurl: PaperCurl? = nil
    var toggle: (Int) -> Void
    var body: some View {
        let style = note.style
        let curl = paperCurl ?? note.curl
        let points = compact ? min(22, style.size * 0.88) : style.size
        let centered = style.sketch == .coffee || (!compact && (style.shape == .circle || style.shape == .strip) && note.lines.count == 1)
        let manualDone = note.manual == .done && note.progress.total == 0
        // Reserve room for the drawing on short sheets and four-line checklists.
        let decorated = style.sketch != nil && !compact
        let shortSheet = style.shape == .strip || style.shape == .circle
        let smallDrawing = shortSheet || note.lines.count >= 4
        let drawingHeight: CGFloat = compact ? 63 : (smallDrawing ? 42 : 54)
        let coffeeHeight: CGFloat = compact ? 108 : (smallDrawing ? 42 : 98)
        VStack(alignment: .leading, spacing: compact ? 7 : (decorated ? 6 : 11)) {
            if style.sketch == .coffee {
                InkSketch(kind:.coffee).frame(width:coffeeHeight * 4/3,height:coffeeHeight)
                    .paperInk(curl)
                    .frame(maxWidth:.infinity).padding(.top,compact ? 5 : 0)
            }
            if note.text.isEmpty { Text("点此开始书写…").opacity(0.52).font(style.face.font(points)).paperInk(curl,text:true) }
            else {
                ForEach(note.lines) { line in
                    HStack(alignment: .top, spacing: compact ? 10 : 13) {
                        if manualDone && line.id == 0 {
                            Image(systemName:"checkmark").bold().foregroundStyle(Color(rgb:0x439441)).paperInk(curl)
                        }
                        if let checked = line.checked {
                            Button { toggle(line.id) } label: {
                                PenCheck(checked:checked).stroke(Color(rgb:style.ink),style:StrokeStyle(lineWidth:points*0.077,lineCap:.round,lineJoin:.round))
                                    .frame(width:points*0.78,height:points*0.78)
                                    .paperInk(curl)
                                    .padding(.top,points*0.22).padding(.horizontal,1)
                                    .padding(.horizontal,6).padding(.vertical,3).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .background { if desktop { CursorArea(cursor:.pointingHand) } }
                                .padding(.horizontal,-6).padding(.vertical,-3)
                                .accessibilityLabel(checked ? "取消勾选" : "勾选")
                        } else if let bullet = line.bullet { Text(bullet).paperInk(curl) }
                        let attributed = try? AttributedString(markdown: line.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
                        Text(attributed ?? AttributedString(line.body))
                            .font(compact && style.sketch == .coffee ? .custom("BradleyHandITCTT-Bold",size:points*1.05) : style.face.font(line.heading == 0 ? points : points * (line.heading == 1 ? 1.18 : 1.10)))
                            .bold(line.heading > 0 && style.face == .system)
                            .tracking(style.face == .pen ? 0.9 : 0.3)
                            .paperInk(curl,text:true)
                            .overlay(alignment:.bottom) {
                                if line.heading == 1 {
                                    GeometryReader { proxy in
                                        let sheet = proxy.bounds(of:.named(PaperRelief.space)) ?? .zero
                                        let relief = PaperRelief(curl:curl,size:sheet.size)
                                        let origin = CGPoint(x:-sheet.minX,y:-sheet.minY)
                                        relief.stroke(width:proxy.size.width,origin:origin) { t in 4 - 11*t + 9*t*t }
                                            .stroke(Color(rgb:style.ink),style:StrokeStyle(lineWidth:1.55,lineCap:.round))
                                    }.frame(height:4).offset(y:4)
                                }
                            }.padding(.bottom,line.heading == 1 ? 9 : 0)
                            .fixedSize(horizontal:false, vertical:true)
                    }.font(style.face.font(points))
                        .frame(maxWidth:.infinity,alignment:centered ? .center : .leading)
                }
            }
            if style.sketch == .bicycle || style.sketch == .smile {
                InkSketch(kind:style.sketch ?? .smile).frame(width:drawingHeight * 4/3,height:drawingHeight)
                    .paperInk(curl)
                    .padding(.trailing,!compact && style.sketch == .bicycle ? 10 : 0)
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
