import SwiftUI

enum Sketch: String, Codable, CaseIterable {
    case coffee = "咖啡杯", bicycle = "自行车", smile = "笑脸"
}

struct InkSketch: View {
    let kind: Sketch
    // Each decoration is identical on all papers. Draw it once at preview resolution.
    private static var images: [Sketch:CGImage] = [:]
    private var image: CGImage {
        if let cached = Self.images[kind] { return cached }
        let renderer = ImageRenderer(content:drawing.frame(width:160,height:120))
        renderer.scale = 2
        let cg = CGContext(data:nil,width:320,height:240,bitsPerComponent:8,bytesPerRow:0,
                           space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.scaleBy(x:2,y:2)
        renderer.render(rasterizationScale:2) { _, draw in draw(cg) }
        let result = cg.makeImage()!
        Self.images[kind] = result
        return result
    }
    var body: some View {
        Image(decorative:image,scale:2).resizable().interpolation(.high)
    }
    private var drawing: some View {
        Canvas { context, size in
            context.scaleBy(x:size.width/160,y:size.height/120)
            let ink = Color(rgb:0x302B27)
            func stroke(_ p:Path, _ width:Double = 1.65) {
                context.stroke(p,with:.color(ink),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
                context.stroke(p.offsetBy(dx:0.65,dy:0.7),with:.color(ink.opacity(0.35)),lineWidth:0.7)
            }
            func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ pen:Double = 1.6) {
                stroke(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),pen)
            }
            func line(_ points:[CGPoint],_ pen:Double = 1.65) { stroke(Path { $0.addLines(points) },pen) }
            switch kind {
            case .coffee:
                var cup = Path()
                cup.move(to:.init(x:32,y:57))
                cup.addCurve(to:.init(x:72,y:98),control1:.init(x:36,y:90),control2:.init(x:53,y:99))
                cup.addCurve(to:.init(x:117,y:55),control1:.init(x:100,y:98),control2:.init(x:115,y:79))
                cup.move(to:.init(x:115,y:63))
                cup.addCurve(to:.init(x:105,y:85),control1:.init(x:148,y:42),control2:.init(x:142,y:81))
                cup.move(to:.init(x:114,y:68))
                cup.addCurve(to:.init(x:109,y:80),control1:.init(x:141,y:51),control2:.init(x:131,y:79))
                cup.move(to:.init(x:45,y:85))
                cup.addCurve(to:.init(x:99,y:111),control1:.init(x:-16,y:93),control2:.init(x:44,y:119))
                cup.addCurve(to:.init(x:123,y:81),control1:.init(x:151,y:107),control2:.init(x:164,y:87))
                stroke(cup)
                oval(32,44,85,23,2.1); oval(37,47,75,17,1.25)
                let coffee = Path(ellipseIn:CGRect(x:41,y:53,width:65,height:11))
                context.fill(coffee,with:.color(ink.opacity(0.81)))
                for i in 0..<12 {
                    let x = Double(i)*1.7
                    line([.init(x:39+x,y:66+x*0.2),.init(x:46+x,y:81+x*0.58)],0.73)
                }
                for i in 0..<3 {
                    let x = 54+Double(i)*19
                    var steam = Path()
                    steam.move(to:.init(x:x,y:38))
                    steam.addCurve(to:.init(x:x+2,y:i==1 ? 3:13),control1:.init(x:x+14,y:27),control2:.init(x:x-14,y:24))
                    stroke(steam,1.55)
                }
                for i in 0..<7 {
                    let x = Double(i)*2
                    line([.init(x:35+x,y:95+x*0.55),.init(x:96+x,y:101+x*0.24)],0.45)
                }
            case .bicycle:
                oval(7,53,54,54,2.6); oval(98,53,54,54,2.6)
                let a=CGPoint(x:34,y:80), b=CGPoint(x:125,y:80), c=CGPoint(x:72,y:81)
                let d=CGPoint(x:57,y:41), e=CGPoint(x:108,y:40)
                line([a,d,e,c,a],2.6); line([c,.init(x:53,y:29)],2.7)
                line([.init(x:43,y:28),.init(x:63,y:27)],4)
                line([b,e,.init(x:101,y:21),.init(x:121,y:19),.init(x:119,y:27)],2.9)
                oval(64,73,16,16,2); line([c,.init(x:78,y:94),.init(x:85,y:94)],2)
                for center in [a,b] {
                    for i in 0..<12 {
                        let angle = Double(i)*Double.pi/6
                        line([center,.init(x:center.x+26*cos(angle),y:center.y+26*sin(angle))],0.48)
                    }
                }
                line([.init(x:1,y:110),.init(x:96,y:108),.init(x:157,y:109)],1.1)
            case .smile:
                var smile = Path()
                for x in [47.0,94.0] {
                    smile.move(to:.init(x:x,y:37)); smile.addQuadCurve(to:.init(x:x+17,y:36),control:.init(x:x+8,y:18))
                }
                smile.move(to:.init(x:34,y:62)); smile.addQuadCurve(to:.init(x:124,y:60),control:.init(x:75,y:119)); stroke(smile,5)
            }
        }.accessibilityHidden(true)
    }
}
