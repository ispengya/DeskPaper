import AppKit
import SwiftUI
import CoreImage
import ImageIO

// Render the stock once per tint. Preserve the highlights and deep fold shading.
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
    static let pushPin = fastener("PushPin")
    static let paperClip = fastener("PaperClip")

    struct Stock {
        let curled: NSImage
        let flat: NSImage
    }
    static let sheets: [Tint:Stock] = {
        let source = CIImage(contentsOf: Bundle.main.url(forResource:"Paper",withExtension:"png")!)!
        let context = CIContext(options:[.workingColorSpace:NSNull()])
        var result = [Tint:Stock]()
        for tint in Tint.allCases {
            let image: CIImage
            if tint == .lemon { image = source }
            else {
                func channel(_ shift: Int) -> CIVector {
                    let v = CGFloat((tint.hex >> shift) & 255)/255
                    return CIVector(x:0.24*v,y:0.80*v,z:0.10*v,w:0)
                }
                image = source.applyingFilter("CIColorMatrix",parameters:["inputRVector":channel(16),"inputGVector":channel(8),"inputBVector":channel(0)])
            }
            let bitmap = context.createCGImage(image,from: CGRect(x:53,y:45,width:1147,height:1147))!
            let flat = bitmap.cropping(to:CGRect(x:0,y:0,width:760,height:bitmap.height))!
            result[tint] = Stock(curled:NSImage(cgImage:bitmap,size:NSSize(width:284,height:284)),
                                 flat:NSImage(cgImage:flat,size:NSSize(width:188,height:284)))
        }
        return result
    }()
}

struct PaperTexture: View {
    let tint: Tint
    let curl: PaperCurl

    var body: some View {
        let stock = Stationery.sheets[tint]!
        if curl == .flat {
            Image(nsImage:stock.flat).resizable().interpolation(.high)
        } else {
            // Keep the original highlight and underside together in the bottom corner.
            GeometryReader { geo in
                let fold = curl.extent(in:geo.size)
                let sx = fold.width / (stock.curled.size.width * 0.26)
                let sy = fold.height / (stock.curled.size.height * 0.26)
                if sx > 0 && sy > 0 {
                    Image(nsImage:stock.curled)
                        .resizable(capInsets:EdgeInsets(top:0,leading:0,bottom:96,trailing:96))
                        .interpolation(.high)
                        .frame(width:geo.size.width/sx,height:geo.size.height/sy)
                        .scaleEffect(x:sx,y:sy,anchor:.topLeading)
                }
            }.scaleEffect(x:mirrored ? -1 : 1, y:1)
        }
    }
    private var mirrored: Bool {
        if case .left = curl { return true }
        return false
    }
}

// The shadows are drawn independently of the sheet so the lower edge can lift.
struct CastShadow: View {
    var shape: PaperEdge
    var compact: Bool
    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin:.zero,size:size).insetBy(dx:24,dy:24)
            let w = bounds.width, h = bounds.height
            let edge = shape.path(in:CGRect(x:0,y:0,width:w,height:h)).cgPath
            context.withCGContext { cg in
                cg.translateBy(x:24,y:24)
                func layer(_ x:CGFloat,_ y:CGFloat,_ blur:CGFloat,_ strength:CGFloat,_ shrink:CGFloat,_ scale:CGFloat) {
                    cg.saveGState()
                    // Move the opaque caster out of the canvas. Only its soft shadow remains.
                    let d = w+80
                    cg.translateBy(x:shrink-d,y:h*(1-scale))
                    cg.scaleBy(x:(w-2*shrink)/w,y:scale)
                    cg.setShadow(offset:CGSize(width:d+x,height:y),blur:blur,
                                 color:CGColor(srgbRed:0.15,green:0.085,blue:0.035,alpha:strength))
                    cg.addPath(edge)
                    cg.setFillColor(CGColor(gray:0,alpha:1))
                    cg.fillPath()
                    cg.restoreGState()
                }
                layer(0.5,1.3,2.5,0.16,0.4,1)
                layer(2,compact ? 5:7,compact ? 8:11,0.22,2,0.86)
                layer(4,compact ? 9:12,compact ? 16:20,compact ? 0.21:0.27,5,0.52)
            }
        }.padding(-24)
    }
}
