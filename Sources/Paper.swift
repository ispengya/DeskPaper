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
        case .journal: return "HannotateSC-W5"
        case .brush: return "STXingkaiSC-Light"
        case .round: return "STYuanti-SC-Bold"
        case .doll: return "DFWaWaSC-W5"
        case .script: return "MLingWaiMedium-SC"
        case .poster: return "YuppySC-Regular"
        case .stone: return "WeibeiSC-Bold"
        case .system, .mono: return nil
        }
    }
    private static let installed = Set(allCases.filter { face in
        face.postScriptName.map { NSFont(name:$0,size:17) != nil } ?? true
    })
    var available: Bool { Self.installed.contains(self) }
    func font(_ points: CGFloat) -> Font {
        if let postScriptName, available { return .custom(postScriptName,size:points) }
        return .system(size:points,design:self == .mono ? .monospaced : .default)
    }
}

// Keep the paper grain upright. Only the outline and the light on it change sides.
struct PaperCurl: Hashable {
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
        return PaperCurl(corner:style.shape.curls ? corner : nil, left:b.1 < 128,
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
        if !kind.curls {
            var edge = Path()
            switch kind {
            case .rounded:
                return Path(roundedRect:rect,cornerRadius:min(w,h)*0.16)
            case .arch:
                edge.move(to:CGPoint(x:0,y:h))
                edge.addLine(to:CGPoint(x:0,y:w/2))
                edge.addArc(center:CGPoint(x:w/2,y:w/2),radius:w/2,startAngle:.degrees(180),endAngle:.degrees(360),clockwise:false)
                edge.addLine(to:CGPoint(x:w,y:h))
            case .bookmark:
                edge.move(to:.zero); edge.addLine(to:CGPoint(x:w,y:0))
                edge.addLine(to:CGPoint(x:w,y:h));edge.addLine(to:CGPoint(x:w/2,y:h*0.89));edge.addLine(to:CGPoint(x:0,y:h))
            case .tag:
                let cut = min(w,h)*0.19
                edge.move(to:CGPoint(x:0,y:cut));edge.addLine(to:CGPoint(x:cut,y:0))
                edge.addLine(to:CGPoint(x:w-cut,y:0));edge.addLine(to:CGPoint(x:w,y:cut))
                edge.addLine(to:CGPoint(x:w,y:h));edge.addLine(to:CGPoint(x:0,y:h))
            case .notebook:
                edge.addRect(CGRect(x:0,y:0,width:w,height:h))
                let n = w > 80 ? 10 : 6, step = w/CGFloat(n)
                for i in 0..<n {
                    let x = step*(CGFloat(i)+0.5), radius = step*0.14
                    // Opposite winding cuts the binding holes out of the paper and shadow.
                    edge.move(to:CGPoint(x:x+radius,y:step*0.46))
                    edge.addArc(center:CGPoint(x:x,y:step*0.46),radius:radius,startAngle:.degrees(360),endAngle:.zero,clockwise:true)
                    edge.closeSubpath()
                }
            case .cloud:
                edge.move(to:CGPoint(x:0.18*w,y:0.85*h))
                edge.addCurve(to:CGPoint(x:0.2*w,y:0.22*h),control1:CGPoint(x:-0.055*w,y:0.85*h),control2:CGPoint(x:-0.055*w,y:0.22*h))
                edge.addCurve(to:CGPoint(x:0.61*w,y:0.12*h),control1:CGPoint(x:0.23*w,y:0.02*h),control2:CGPoint(x:0.46*w,y:-0.10*h))
                edge.addCurve(to:CGPoint(x:0.83*w,y:0.28*h),control1:CGPoint(x:0.72*w,y:0.05*h),control2:CGPoint(x:0.84*w,y:0.12*h))
                edge.addCurve(to:CGPoint(x:0.79*w,y:0.85*h),control1:CGPoint(x:1.055*w,y:0.27*h),control2:CGPoint(x:1.055*w,y:0.89*h))
                edge.addCurve(to:CGPoint(x:0.48*w,y:0.94*h),control1:CGPoint(x:0.74*w,y:1.03*h),control2:CGPoint(x:0.56*w,y:h))
                edge.addCurve(to:CGPoint(x:0.18*w,y:0.85*h),control1:CGPoint(x:0.34*w,y:1.04*h),control2:CGPoint(x:0.22*w,y:0.98*h))
            case .cat:
                edge.move(to:CGPoint(x:w*0.04,y:h*0.33))
                edge.addQuadCurve(to:CGPoint(x:w*0.08,y:0),control:CGPoint(x:w*0.02,y:h*0.04))
                edge.addQuadCurve(to:CGPoint(x:w*0.30,y:h*0.13),control:CGPoint(x:w*0.13,y:0))
                edge.addQuadCurve(to:CGPoint(x:w*0.70,y:h*0.13),control:CGPoint(x:w*0.5,y:h*0.07))
                edge.addQuadCurve(to:CGPoint(x:w*0.92,y:0),control:CGPoint(x:w*0.87,y:0))
                edge.addQuadCurve(to:CGPoint(x:w*0.96,y:h*0.33),control:CGPoint(x:w*0.98,y:h*0.04))
                edge.addCurve(to:CGPoint(x:0.5*w,y:h),control1:CGPoint(x:1.11*w,y:0.83*h),control2:CGPoint(x:0.8*w,y:h))
                edge.addCurve(to:CGPoint(x:w*0.04,y:h*0.33),control1:CGPoint(x:0.2*w,y:h),control2:CGPoint(x:-0.11*w,y:0.83*h))
            case .ribbon:
                edge.move(to:.zero); edge.addLine(to:CGPoint(x:w,y:0))
                edge.addLine(to:CGPoint(x:w*0.91,y:h/2));edge.addLine(to:CGPoint(x:w,y:h))
                edge.addLine(to:CGPoint(x:0,y:h));edge.addLine(to:CGPoint(x:w*0.09,y:h/2))
            case .bubble:
                let base = h * 0.91
                let r = min(w,h) * 0.14
                edge.move(to:CGPoint(x:r,y:0))
                edge.addLine(to:CGPoint(x:w-r,y:0))
                edge.addQuadCurve(to:CGPoint(x:w,y:r),control:CGPoint(x:w,y:0))
                edge.addLine(to:CGPoint(x:w,y:base-r))
                edge.addQuadCurve(to:CGPoint(x:w-r,y:base),control:CGPoint(x:w,y:base))
                edge.addLine(to:CGPoint(x:w*0.34,y:base))
                edge.addQuadCurve(to:CGPoint(x:w*0.15,y:h),control:CGPoint(x:w*0.26,y:h))
                edge.addQuadCurve(to:CGPoint(x:w*0.20,y:base),control:CGPoint(x:w*0.2,y:h*0.96))
                edge.addLine(to:CGPoint(x:r,y:base))
                edge.addQuadCurve(to:CGPoint(x:0,y:base-r),control:CGPoint(x:0,y:base))
                edge.addLine(to:CGPoint(x:0,y:r))
                edge.addQuadCurve(to:CGPoint(x:r,y:0),control:.zero)
            case .ticket:
                let r = min(w,h)*0.065
                edge.move(to:CGPoint(x:r,y:0))
                edge.addLine(to:CGPoint(x:w-r,y:0))
                edge.addQuadCurve(to:CGPoint(x:w,y:r),control:CGPoint(x:w-r,y:r))
                for side in [1.0,-1.0] {
                    let x = side > 0 ? w : 0, y = side > 0 ? h : 0
                    edge.addLine(to:CGPoint(x:x,y:h/2-r*side))
                    edge.addCurve(to:CGPoint(x:x,y:h/2+r*side),control1:CGPoint(x:x-1.25*r*side,y:h/2-r*side),control2:CGPoint(x:x-1.25*r*side,y:h/2+r*side))
                    edge.addLine(to:CGPoint(x:x,y:y-r*side))
                    edge.addQuadCurve(to:CGPoint(x:x-r*side,y:y),control:CGPoint(x:x-r*side,y:y-r*side))
                    if side > 0 {
                        edge.addLine(to:CGPoint(x:r,y:h))
                        edge.addQuadCurve(to:CGPoint(x:0,y:h-r),control:CGPoint(x:r,y:h-r))
                    }
                }
            case .scallop:
                let n = w > 80 ? 13 : 7
                let r = w / CGFloat(2*n+2)
                edge.move(to:CGPoint(x:r,y:r))
                for side in 0..<4 {
                    func point(_ t:CGFloat,_ lift:CGFloat) -> CGPoint {
                        let v = r + t*(w-2*r)
                        switch side {
                        case 0: return CGPoint(x:v,y:r-lift)
                        case 1: return CGPoint(x:w-r+lift,y:v)
                        case 2: return CGPoint(x:w-v,y:h-r+lift)
                        default: return CGPoint(x:r-lift,y:h-v)
                        }
                    }
                    for i in 0..<n {
                        let a = CGFloat(i)/CGFloat(n), b = CGFloat(i+1)/CGFloat(n)
                        edge.addCurve(to:point(b,0),control1:point(a,1.33*r),control2:point(b,1.33*r))
                    }
                }
            default: break
            }
            edge.closeSubpath()
            return edge.offsetBy(dx:rect.minX,dy:rect.minY)
        }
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

// Shared by desktop snapshots and live SwiftUI views.
struct PaperShadow: View {
    let shape: PaperEdge
    let tint: Tint
    var compact = false

    var body: some View {
        let scale: CGFloat = compact ? 0.68 : 1
        shape.fill(Color(rgb:tint.hex))
            .shadow(color:Color(rgb:0x68513E).opacity(0.13),radius:1.8*scale,y:scale)
            .shadow(color:Color(rgb:0x725B45).opacity(0.17),radius:6*scale,y:3.5*scale)
    }
}

struct Paper: View {
    var style: PaperStyle
    var curl = PaperCurl()
    var compact = false
    var body: some View {
        let shape = PaperEdge(kind:style.shape,curl:curl)
        ZStack {
            if style.shadow { PaperShadow(shape:shape,tint:style.tint,compact:compact) }
            PaperTexture(tint:style.tint)
                .clipShape(shape)
            if style.ruling != .plain || style.watermark != nil {
                PaperPattern(ruling:style.ruling,watermark:style.watermark,curl:curl,compact:compact,artScale:style.decorationScale).clipShape(shape)
            }
            if !compact, let sketch = style.sketch {
                let rect = PaperLayout(style,curl:curl).drawing
                InkSketch(kind:sketch).frame(width:rect.width,height:rect.height)
                    .position(x:rect.midX,y:rect.midY).clipShape(shape)
            }
            PaperLighting(shape:shape,tint:style.tint).clipShape(shape)
        }
        .overlay(alignment:.top) {
            PaperFastener(kind:style.fastener, tint:style.tint, magnification:style.decorationScale, compact:compact)
                .offset(y:style.shape == .cat ? style.paperSize.height*0.10 : 0)
        }.allowsHitTesting(false)
    }
}

// All attachments use the top edge of the sheet as their origin.
struct PaperFastener: View {
    let kind: Fastener
    let tint: Tint
    var magnification: CGFloat = 1
    var compact = false
    var thumbnail = false

    var body: some View {
        GeometryReader { geo in
            let scale: CGFloat = thumbnail ? 0.62 : (compact ? 0.7 : magnification)
            let center = geo.size.width / 2
            switch kind {
            case .tape:
                let width = thumbnail ? 37 : geo.size.width * 0.39
                TapeStrip().fill(LinearGradient(colors:[Color(rgb:0xE5DDCA),Color(rgb:0xD1C9B3)], startPoint:.top, endPoint:.bottom))
                    .overlay(Image(nsImage:Stationery.sheet(.cream)).resizable().opacity(0.22).clipShape(TapeStrip()))
                    .overlay(TapeStrip().stroke(.white.opacity(0.68),lineWidth:0.65))
                    .frame(width:width,height:min(28*scale,width * (thumbnail ? 0.34 : 0.215)))
                    .opacity(0.58)
                    .rotationEffect(.degrees(compact ? -2 : -3))
                    .position(x:center,y:1)
            case .pin:
                PushPin(tint:tint).scaleEffect(scale).position(x:center,y:6*scale)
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
    let tint: Tint
    private var tone: Color {
        switch tint {
        case .lemon,.cream,.apricot,.kraft: return Color(rgb:0xC78243)
        case .coral,.peach,.rose: return Color(rgb:0xC36572)
        case .lilac,.violet: return Color(rgb:0x8A75BA)
        case .mint,.green,.sage: return Color(rgb:0x548771)
        case .blue,.slate,.snow,.lake: return Color(rgb:0x577E9C)
        }
    }
    var body: some View {
        ZStack {
            Circle().fill(tone).brightness(-0.16).offset(y:2)
                .shadow(color:.black.opacity(0.24),radius:2,x:1,y:2)
            Circle().fill(tone)
                .overlay(Circle().fill(LinearGradient(colors:[.white.opacity(0.42),.white.opacity(0.04),.black.opacity(0.05)],startPoint:.topLeading,endPoint:.bottomTrailing)))
                .overlay(Circle().strokeBorder(.white.opacity(0.27),lineWidth:0.7))
        }.frame(width:21,height:21)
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
    var desktop = false
    var paperCurl: PaperCurl? = nil
    var toggle: (Int) -> Void
    var body: some View {
        let style = note.style
        let curl = paperCurl ?? note.curl
        let points = style.size
        let centered = style.shape.centered && note.lines.count == 1
        let manualDone = note.manual == .done && note.progress.total == 0
        VStack(alignment: .leading, spacing: style.sketch == nil ? 11 : 6) {
            if note.text.isEmpty { Text("点此开始书写…").opacity(0.52).font(style.face.font(points)).paperInk(curl,text:true) }
            else {
                ForEach(note.lines) { line in
                    HStack(alignment: line.checked != nil ? .firstTextBaseline : .top, spacing:13) {
                        if manualDone && line.id == 0 {
                            Image(systemName:"checkmark").bold().foregroundStyle(Color(rgb:0x439441)).paperInk(curl)
                        }
                        if let checked = line.checked {
                            Button { toggle(line.id) } label: {
                                PenCheck(checked:checked).stroke(Color(rgb:style.ink),style:StrokeStyle(lineWidth:points*0.077,lineCap:.round,lineJoin:.round))
                                    .frame(width:points*0.78,height:points*0.78)
                                    .paperInk(curl)
                                    .padding(.horizontal,1)
                                    .padding(.horizontal,6).padding(.vertical,3).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .background { if desktop { CursorArea(cursor:.pointingHand) } }
                                .padding(.horizontal,-6).padding(.vertical,-3)
                                .alignmentGuide(.firstTextBaseline) { $0.height/2 + points*0.32 }
                                .accessibilityLabel(checked ? "取消勾选" : "勾选")
                        } else if let bullet = line.bullet { Text(bullet).paperInk(curl) }
                        let attributed = try? AttributedString(markdown: line.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
                        Text(attributed ?? AttributedString(line.body))
                            .font(style.face.font(line.heading == 0 ? points : points * (line.heading == 1 ? 1.18 : 1.10)))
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
