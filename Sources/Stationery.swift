import SwiftUI

// Shared by the live preview, native editor, resting paper and overflow measurement.
struct PaperLayout {
    let insets: EdgeInsets
    let drawing: CGRect
    let viewport: CGSize

    init(_ style:PaperStyle, curl:PaperCurl, editing:Bool = false) {
        let shape = style.shape, size = style.paperSize
        let sx = size.width / shape.size.width, sy = size.height / shape.size.height
        let art = style.decorationScale
        let round = shape == .circle
        var side: CGFloat = round ? (editing ? 44 : 38) : (shape == .scallop || shape == .ticket ? 20 : 14)
        var top: CGFloat = round ? (editing ? 48 : 53) : (editing ? 34 : 37) + curl.topInset
        var bottom: CGFloat = round ? (editing ? 48 : 53) : (editing ? 18 : 21) + curl.bottomInset
        switch shape {
        case .bubble: bottom += shape.size.height * 0.09
        case .bookmark: bottom += shape.size.height * 0.11
        case .tag: top = 51; side = 21
        case .arch: top = 69; side = 24
        case .cloud: top = 74; side = 51; bottom = 48
        case .cat: top = 65; side = 38; bottom = 53
        case .ribbon: side = 39
        case .rounded: side = 20
        default: break
        }
        // Keep text inside curved outlines even when the font stays at its original size.
        if !shape.freeResize {
            side *= sx
            top = max(34,top * sy)
            bottom *= sy
        } else {
            side *= min(1.3,sx)
            top = min(top, size.height * 0.34)
            if shape == .notebook { top = max(top,size.width * 0.06 + 5) }
            bottom = min(bottom, size.height * 0.28)
        }
        var trailing = side
        if let sketch = style.sketch {
            if shape == .strip || shape == .ribbon {
                let width = 56 * art, height = 42 * art
                drawing = CGRect(x:size.width-max(24,side+3)-width,y:(size.height-height)/2,width:width,height:height)
                trailing = size.width - drawing.minX + 5
            } else {
                let height: CGFloat = (round || shape == .ticket ? 35 : (shape == .portrait ? 52 : 42)) * art
                let center = shape.centered || sketch == .smile || sketch == .coffee
                let x = center ? size.width/2 : (curl.corner == .lower && !curl.left ? 0.72 : 0.79)*size.width
                let y = shape.centered ? size.height-28*sy : size.height-bottom
                drawing = CGRect(x:x-height*2/3,y:y-height,width:height*4/3,height:height)
                bottom = size.height-drawing.minY+4
            }
        } else { drawing = .zero }
        insets = EdgeInsets(top:top,leading:side,bottom:bottom,trailing:trailing)
        viewport = CGSize(width:size.width-side-trailing,height:size.height-top-bottom)
    }
}

struct PaperPattern: View {
    let ruling: Ruling
    let watermark: Watermark?
    var curl = PaperCurl(corner:nil)
    var compact = false
    var swatch = false
    var artScale: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            draw(in:&context,size:size)
        }.accessibilityHidden(true)
    }

    private func draw(in context:inout GraphicsContext,size:CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if swatch {
            context.scaleBy(x:0.45,y:0.45)
        }
        let bounds = swatch ? CGSize(width:size.width/0.45,height:size.height/0.45) : size
        let ink = Color(rgb:0x473C37)
        if ruling != .plain { drawRuling(in:&context,bounds:bounds,ink:ink) }
        if let watermark { drawWatermark(watermark,in:&context,bounds:bounds,ink:ink) }
    }

    private func drawRuling(in context:inout GraphicsContext,bounds:CGSize,ink:Color) {
        let w = bounds.width, h = bounds.height
        let relief = PaperRelief(curl:curl,size:bounds)
        let step: CGFloat = ruling == .lines ? (swatch ? 18 : (compact ? 34 : 40)) : 16
        let pad: CGFloat = ruling == .lines ? 15 : 0
        var path = Path()
        for y in stride(from:ruling == .lines ? step : step/2,to:h-pad*0.6,by:step) {
            if ruling == .dots {
                for x in stride(from:step/2,to:w,by:step) {
                    path.addEllipse(in:CGRect(x:x-1,y:y-1,width:2,height:2))
                }
            } else if relief.creases.isEmpty {
                path.move(to:CGPoint(x:pad,y:y)); path.addLine(to:CGPoint(x:w-pad,y:y))
            } else {
                let rule = relief.stroke(width:max(0,w-pad*2),origin:CGPoint(x:pad,y:y)) { _ in 0 }
                path.addPath(rule.offsetBy(dx:pad,dy:y))
            }
        }
        if ruling == .grid {
            for x in stride(from:step/2,to:w,by:step) {
                path.move(to:CGPoint(x:x,y:0)); path.addLine(to:CGPoint(x:x,y:h))
            }
        }
        if ruling == .dots { context.fill(path,with:.color(ink.opacity(swatch ? 0.65 : 0.23))) }
        else { context.stroke(path,with:.color(ink.opacity(swatch ? 0.55 : 0.16)),lineWidth:swatch ? 1.7 : 0.8) }
    }

    private func drawWatermark(_ watermark:Watermark,in context:inout GraphicsContext,bounds:CGSize,ink:Color) {
        context.scaleBy(x:artScale,y:artScale)
        let w = bounds.width/artScale, h = bounds.height/artScale
        let color = GraphicsContext.Shading.color(ink)
        context.opacity = swatch ? 0.40 : 0.095
        switch watermark {
        case .plaid:
            for i in stride(from:0.0,to:max(w,h),by:32) {
                context.fill(Path(CGRect(x:i,y:0,width:12,height:h)),with:color)
                context.fill(Path(CGRect(x:0,y:i,width:w,height:12)),with:color)
            }
        case .waves:
            var p = Path()
            for row in 0...Int(h/11)+1 {
                for column in -1...Int(w/36)+1 {
                    let x = CGFloat(column*36 + (row%2)*18), y = CGFloat(row*11)
                    for r:CGFloat in [18,13,8] {
                        p.move(to:CGPoint(x:x-r,y:y))
                        p.addQuadCurve(to:CGPoint(x:x+r,y:y),control:CGPoint(x:x,y:y-r*1.25))
                    }
                }
            }
            context.stroke(p,with:color,lineWidth:1.25)
        case .peaks:
            let span = min(w,h)
            context.fill(Path(ellipseIn:CGRect(x:w*0.66,y:h*0.34,width:span*0.22,height:span*0.22)),with:color)
            for layer in 0..<3 {
                var ridge = Path()
                ridge.move(to:CGPoint(x:0,y:h))
                for i in 0...60 {
                    let t = CGFloat(i)/60, phase = CGFloat(layer)*2.1
                    let crest:CGFloat = 0.10*sin(t*10+phase) + 0.05*cos(t*19-phase)
                    let rise:CGFloat = crest + 0.015*sin(t*71)
                    ridge.addLine(to:CGPoint(x:w*t,y:h*(0.61+0.13*CGFloat(layer)+rise)))
                }
                ridge.addLine(to:CGPoint(x:w,y:h)); ridge.closeSubpath()
                context.fill(ridge,with:color)
            }
        case .post:
            let r = min(w,h)*0.25
            context.translateBy(x:w*0.68,y:h*0.37); context.rotate(by:.degrees(-16))
            for scale:CGFloat in [1,0.86] {
                let a = r*scale
                context.stroke(Path(ellipseIn:CGRect(x:-a,y:-a,width:a*2,height:a*2)),with:color,lineWidth:2)
            }
            for y:CGFloat in [-0.25,0,0.25] {
                var wave = Path()
                for i in 0...72 {
                    let t = CGFloat(i)/72
                    let waveY:CGFloat = y + 0.1*sin(t*10)
                    let pt = CGPoint(x:(-3+2*t)*r,y:waveY*r)
                    if i == 0 { wave.move(to:pt) } else { wave.addLine(to:pt) }
                }
                context.stroke(wave,with:color,lineWidth:2)
            }
            var stamp = Path()
            for i in 0..<10 {
                let angle = CGFloat(i)*0.2*CGFloat.pi - .pi/2, d = r * (i%2 == 0 ? 0.57 : 0.25)
                let pt = CGPoint(x:d*cos(angle),y:d*sin(angle))
                if i == 0 { stamp.move(to:pt) } else { stamp.addLine(to:pt) }
            }
            stamp.closeSubpath(); context.stroke(stamp,with:color,lineWidth:2)
        case .leaves, .meadow, .stars, .paws, .hearts:
            for row in 0...Int(h/42)+1 {
                for column in -1...Int(w/54)+1 {
                    var tile = context
                    tile.translateBy(x:CGFloat(column*54 + row%2*27 + 16),y:CGFloat(row*42+15))
                    tile.rotate(by:.degrees((column+row)%2 == 0 ? -19 : 19))
                    Self.motif(watermark,in:&tile,ink:color)
                }
            }
        }
    }

    private static func motif(_ type:Watermark,in context:inout GraphicsContext,ink:GraphicsContext.Shading) {
        func oval(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat) {
            context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),with:ink)
        }
        switch type {
        case .hearts:
            var p = Path(); p.move(to:CGPoint(x:0,y:10))
            p.addCurve(to:CGPoint(x:0,y:-6),control1:CGPoint(x:-22,y:-5),control2:CGPoint(x:-7,y:-16))
            p.addCurve(to:CGPoint(x:0,y:10),control1:CGPoint(x:7,y:-16),control2:CGPoint(x:22,y:-5))
            context.fill(p,with:ink)
        case .meadow:
            for _ in 0..<5 { oval(-3,-12,6,8); context.rotate(by:.degrees(72)) }
            oval(-2.5,-2.5,5,5); oval(17,10,3,3)
        case .paws:
            oval(-7,-1,14,10); oval(-11,-6,4,6); oval(-5.5,-10,4.5,7); oval(1,-10,4.5,7); oval(7,-6,4,6)
        case .stars:
            var p = Path(); p.move(to:CGPoint(x:0,y:-14))
            for end in [CGPoint(x:10,y:0),CGPoint(x:0,y:14),CGPoint(x:-10,y:0),CGPoint(x:0,y:-14)] {
                p.addQuadCurve(to:end,control:.zero)
            }
            context.fill(p,with:ink); oval(13,-9,4,4); oval(-16,8,3,3)
        case .leaves:
            var stem = Path(); stem.move(to:CGPoint(x:0,y:17));stem.addLine(to:CGPoint(x:0,y:-11))
            context.stroke(stem,with:ink,lineWidth:1.2)
            oval(-3,-18,6,12)
            for side in [-1.0,1.0] {
                for height:CGFloat in [2,12] {
                    var leaf = Path(); leaf.move(to:CGPoint(x:0,y:height))
                    leaf.addQuadCurve(to:CGPoint(x:12*side,y:height-10),control:CGPoint(x:2*side,y:height-10))
                    leaf.addQuadCurve(to:CGPoint(x:0,y:height),control:CGPoint(x:11*side,y:height-1))
                    context.fill(leaf,with:ink)
                }
            }
        default: break
        }
    }
}
