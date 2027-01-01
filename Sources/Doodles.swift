import SwiftUI

enum Sketch: String, Codable, CaseIterable {
    case coffee = "咖啡杯", bicycle = "自行车", smile = "笑脸"
    case cat = "小猫", dog = "小狗", tulips = "郁金香", sprout = "盆栽", cherries = "樱桃"
    case cake = "蛋糕", planet = "星球", moon = "月亮", boat = "帆船", mountain = "山峰"
    case book = "书本", camera = "相机", plane = "纸飞机"
    case sun = "太阳", heart = "爱心", envelope = "信封"
}

struct InkSketch: View {
    let kind: Sketch
    // Each decoration is identical on all papers. Draw it once at preview resolution.
    private static var images: [Sketch:CGImage] = [:]
    static func retainImages(for sketches: Set<Sketch>) {
        images = images.filter { sketches.contains($0.key) }
    }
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
            func pen(_ pairs:[CGFloat],_ width:CGFloat = 2.7) {
                line(stride(from:0,to:pairs.count,by:2).map { CGPoint(x:pairs[$0],y:pairs[$0+1]) },width)
            }
            func curve(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ c:CGFloat,_ d:CGFloat,_ u:CGFloat,_ v:CGFloat,_ width:CGFloat = 2.7) {
                var p = Path()
                p.move(to:CGPoint(x:x,y:y))
                p.addCurve(to:CGPoint(x:u,y:v),control1:CGPoint(x:a,y:b),control2:CGPoint(x:c,y:d))
                stroke(p,width)
            }
            func dot(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat) {
                context.fill(Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius)),with:.color(ink))
            }
            func sparkle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) {
                let s = r*0.26
                pen([x,y-r,x+s,y-s,x+r,y,x+s,y+s,x,y+r,x-s,y+s,x-r,y,x-s,y-s,x,y-r],2)
            }
            switch kind {
            case .sun:
                oval(50,30,60,60,2.6); dot(69,55,3); dot(91,55,3)
                curve(70,67,73,75,86,75,90,67)
                for i in 0..<12 {
                    let a = CGFloat(i)*CGFloat.pi/6
                    pen([80+38*cos(a),60+38*sin(a),80+52*cos(a),60+52*sin(a)])
                }
            case .heart:
                curve(80,106,2,53,33,-7,80,37,3.4);curve(80,37,127,-7,158,53,80,106,3.4)
                curve(46,48,46,39,53,33,61,34,2.4);sparkle(134,82,10);sparkle(20,15,7)
            case .envelope:
                stroke(Path(roundedRect:CGRect(x:18,y:25,width:124,height:76),cornerRadius:7),2.6)
                pen([21,29,80,72,139,29]);pen([21,98,63,60]);pen([139,98,97,60]);sparkle(142,14,9);sparkle(15,79,6)
            case .cat:
                curve(39,54, 30,6, 30,7, 63,29)
                curve(63,29, 80,25, 84,26, 98,29)
                curve(98,29, 130,4, 132,7, 123,54)
                curve(123,54, 152,122, 8,119, 39,54)
                dot(59,61,4); dot(102,61,4); dot(81,70,3)
                curve(69,76, 74,81, 79,77, 81,71); curve(81,71, 81,78, 89,81, 93,75)
                for i in 0..<3 {
                    let y = 67.0+Double(i)*7
                    pen([13,y*1.6-43, 48,y]); pen([113,y, 146,y*1.6-43],1.7)
                }
                pen([45,38,43,25,54,33],1.7); pen([109,33,119,25,117,39],1.7)
            case .tulips:
                for (x,y,a) in [(42.0,35.0,0.35),(83,17,0.0),(122,35,-0.35)] {
                    curve(x,y+29, x+4,y+59, 79,83, 80,114)
                    curve(x-16,y,x-16,y+40,x+15,y+40,x+16,y)
                    pen([x-16,y,x-6,y+9,x+a*9,y-4,x+6,y+9,x+16,y])
                }
                curve(78,103,54,98,36,90,26,69); curve(26,69,53,73,64,79,78,103)
                curve(82,104,103,98,117,82,126,70); curve(126,70,99,74,92,84,82,104)
            case .planet:
                oval(46,22,70,72,2.7)
                curve(47,52,-45,125,202,23,113,44)
                curve(47,58,1,94,155,37,114,51,1.7)
                curve(65,32,55,36,54,40,53,45,1.6)
                curve(59,84,70,93,100,84,108,70,1.6)
                sparkle(25,27,12); sparkle(128,88,13); sparkle(144,70,5); dot(47,102,2.6)
            case .boat:
                pen([20,77,140,76,116,98,42,99,20,77]); pen([78,77,77,9,23,68,76,68]); pen([86,21,131,67,86,67,86,21]); pen([77,9,104,13,77,21])
                for i in 0..<8 { let x=41.0+Double(i)*10; pen([x,82,x+7,92],1.1) }
                curve(9,106,40,94,34,116,62,105); curve(62,105,88,96,89,117,111,105); curve(111,105,131,96,137,115,153,105)
            case .camera:
                stroke(Path(roundedRect:CGRect(x:18,y:30,width:124,height:77),cornerRadius:12),2.9)
                pen([55,30,62,14,99,14,106,30]); pen([29,29,29,21,45,21,45,29])
                oval(54,39,57,58,2.6); oval(62,47,41,42,1.9); oval(115,40,12,8,2.5)
                curve(70,64,70,59,76,54,83,54,2.6); pen([20,54,55,54],1.7); pen([20,87,58,87],1.7)
                for i in 0..<7 {let x=25.0+Double(i)*4; pen([x,61,x-1,81],1.1)}
            case .mountain:
                pen([5,95,54,22,93,83]); pen([76,59,104,29,154,97,5,95]); pen([36,50,50,45,57,54,63,43,69,48]); pen([86,49,96,53,104,46,111,55,119,52]); oval(75,10,22,22,2.5)
                for i in 0..<7 { let d=Double(i)*4; pen([51-d,52+d*1.45,32-d*0.4,86+d*0.2],1.2) }
                curve(33,105,50,101,101,105,126,104,1.6)
            case .book:
                curve(80,40,61,25,36,21,16,24); curve(80,40,92,27,115,19,143,24)
                pen([16,24,16,87]); pen([143,24,144,87]); pen([80,40,80,102]); curve(16,87,41,84,60,89,80,102); curve(80,102,99,89,125,85,144,87)
                pen([15,34,8,36,8,96,41,97,80,106,119,96,152,95,151,35,144,33],1.9)
                for i in 0..<5 {let y=39.0+Double(i)*8; curve(28,y,42,y,57,y+2,68,y+9,1.3);curve(93,y+8,107,y+1,116,y,131,y,1.3)}
                pen([111,25,111,55,117,48,123,53,123,23],2.1)
            case .plane:
                pen([14,43,147,9,104,105,76,72,53,94,47,57,14,43]); pen([47,57,147,9,64,66,53,94]); pen([64,66,76,72])
                for i in 0..<6 {let x=54.0+Double(i)*4; pen([x,56-(x-54)*0.5,x+3,65-(x-54)*0.7],1.3)}
                pen([13,81,26,71]); pen([28,106,42,95]); pen([8,104,15,98],1.5)
            case .cherries:
                curve(51,68,68,55,86,32,90,9); curve(90,9,94,31,106,49,108,69)
                curve(91,12,55,7,41,18,33,36);curve(33,36,57,40,81,35,91,12);curve(45,31,58,24,71,22,89,13,1.5)
                for x in [49.0,109.0] {
                    curve(x,66,x-37,47,x-33,109,x-3,108);curve(x-3,108,x+25,115,x+38,49,x,66)
                    curve(x-18,82,x-18,76,x-14,72,x-9,72,3.3)
                }
            case .moon:
                curve(90,11,15,4,17,121,95,103);curve(95,103,112,99,121,88,126,73)
                curve(126,73,81,94,50,34,90,11)
                sparkle(107,36,17);sparkle(136,54,7);sparkle(19,71,8);dot(22,32,3);dot(131,18,2.5)
                curve(44,66,44,79,56,93,73,96,1.8)
            case .dog:
                curve(42,38,58,10,110,12,119,39);curve(42,37,40,62,29,104,80,103);curve(80,103,128,105,123,71,119,37)
                curve(50,30,13,10,1,104,38,75);curve(110,30,146,9,159,106,121,75)
                dot(61,56,4);dot(100,56,4);oval(73,65,15,10,4);dot(80,70,5)
                curve(65,82,72,87,81,84,80,73);curve(80,73,81,85,88,87,96,81)
                curve(73,86,73,100,88,103,88,86);pen([81,84,81,92],1.6)
            case .sprout:
                pen([48,70,112,70,105,110,56,110,48,70]);pen([43,70,43,61,117,61,117,70,110,70]);pen([78,62,80,32]);
                curve(80,46,77,14,51,13,26,16);curve(26,16,35,40,54,53,80,46);curve(80,39,86,15,106,6,131,10);curve(131,10,118,34,105,44,80,39)
                pen([43,24,80,46],1.4);pen([81,38,115,18],1.4);dot(69,84,2.8);dot(91,84,2.8);curve(73,93,76,100,84,99,87,93)
            case .cake:
                pen([28,60,83,22,132,58,131,99,29,99,28,60,132,58]);pen([30,83,131,82]);oval(74,14,24,22,2.5);curve(87,14,88,6,95,5,101,5)
                for i in 0..<5 {let x=30+Double(i)*20;curve(x,60,x+1,79,x+18,77,x+20,60);dot(x+8,91,1.7)}
                curve(15,104,28,113,132,112,145,103);sparkle(126,25,9);sparkle(22,37,7)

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
