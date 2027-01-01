import SwiftUI
import FinderSync

private enum Chrome {
    static let accent = Color(rgb:0x37332F)
    static let selection = Color(rgb:0x49433E)
    static let toolbar = Color(rgb:0xFAF9F7)
    static let canvas = Color(rgb:0xF4F3F1)
    static let heading = Font.system(size:14,weight:.semibold)
}

struct Inspector: View {
    @ObservedObject var store: Workspace
    @ViewState private var exampleText = "# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 去花店"
    var target: Note? { store.styling.flatMap(store.note) }
    var style: Binding<PaperStyle> {
        Binding(get: { target?.style ?? store.library.defaults }, set: { value in
            if let id = target?.id {
                store.change(id) { $0.style = value }
            } else { store.library.defaults = value }
        })
    }
    enum Section: String, CaseIterable { case paper = "纸张", text = "文字", decoration = "装饰" }
    @ViewState private var section = Section.paper
    @ViewState private var expandedShapes = false
    @ViewState private var previous: PaperStyle?
    @ViewState private var resizing = false
    @ViewState private var customSize = false

    var body: some View {
        HStack(spacing:0) {
            VStack(spacing:0) {
                preview
                PresetShelf(style:style,previous:$previous)
            }.background(Chrome.canvas)
            Divider()
            VStack(spacing:0) {
                Picker("样式分类",selection:$section) {
                    ForEach(Section.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
                    .padding(.horizontal,22).padding(.vertical,13)
                ScrollView {
                    VStack(alignment:.leading,spacing:17) {
                        switch section {
                        case .paper: paperOptions
                        case .text: textOptions
                        case .decoration: decorations
                        }
                    }.padding(.horizontal,22).padding(.bottom,14)
                }.id(section).scrollBounceBehavior(.basedOnSize)
                Divider()
                HStack(spacing:6) {
                    Button {
                        previous = style.wrappedValue
                        style.wrappedValue = PaperStyle()
                    } label: {
                        Label("恢复初始样式",systemImage:"arrow.counterclockwise")
                    }.buttonStyle(LightActionStyle(compact:true))
                    Spacer()
                    if let target {
                        Button { store.library.defaults = target.style } label: {
                            Label("设为默认样式",systemImage:"star")
                        }.buttonStyle(LightActionStyle(compact:true))
                            .disabled(target.style == store.library.defaults)
                        Spacer()
                    }
                    Toggle("纸张投影",isOn:style.shadow).toggleStyle(.checkbox)
                }.controlSize(.small).padding(.horizontal,22).frame(height:46)
            }.font(.system(size:13)).frame(width:386).background(.white)
        }
    }

    private var preview: some View {
        let s = style.wrappedValue.fitted(to:availableArea)
        let example: String
        switch s.shape {
        case .strip, .ribbon: example = "下班记得取快递！"
        case .cloud: example = "今天也要开心"
        case .cat: example = "记得喂猫！"
        case .circle: example = "喝水！"
        case .ticket: example = "# 周末去看海\n周六  09:30 出发"
        case .bubble: example = "# 别忘了\n给小猫添水！"
        default: example = exampleText
        }
        let sample = target ?? Note(text:example,style:s)
        let curl = target?.curl ?? PaperCurl(corner:s.shape.curls ? .lower : nil)
        let size = s.paperSize
        return GeometryReader { area in
            let scale = min(area.size.width * 0.78 / size.width, area.size.height * 0.82 / size.height,
                            area.size.height * 0.68 / s.shape.size.height, 1.35)
            ZStack {
                Chrome.canvas
                Canvas { context, bounds in
                    var dots = Path()
                    for x in stride(from:10.0,to:bounds.width,by:18) {
                        for y in stride(from:10.0,to:bounds.height,by:18) {
                            dots.addEllipse(in:CGRect(x:x,y:y,width:1.5,height:1.5))
                        }
                    }
                    context.fill(dots,with:.color(.black.opacity(0.09)))
                }
                ScrollView {
                    MarkdownBody(note:sample,paperCurl:curl) { row in
                        if let id = target?.id { store.change(id) { $0.toggle(row) } }
                        else { var copy = sample; copy.toggle(row); exampleText = copy.text }
                    }.padding(.horizontal,6).background(PreviewScroller())
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(s.shape.centered && sample.lines.count == 1 ? .center : .top)
                .padding(PaperLayout(s,curl:curl).insets)
                .frame(width:size.width,height:size.height)
                .background(Paper(style:s,curl:curl))
                .coordinateSpace(.named(PaperRelief.space))
                .scaleEffect(scale)
                .frame(width:size.width*scale,height:size.height*scale)
                .overlay {
                    ForEach(ResizeCorner.allCases,id:\.self) { corner in
                        PreviewCorner(corner:corner,sheet:s,zoom:scale,scale:style.paperScale,resizing:$resizing)
                            .frame(width:30,height:30)
                            .offset(x:(corner.left ? -1 : 1)*size.width*scale/2,
                                    y:(corner.top ? -1 : 1)*size.height*scale/2)
                    }
                }
                .rotationEffect(.degrees(s.tilt)).offset(y:14)
            }.overlay(alignment:.top) {
                HStack {
                    Label(target == nil ? "新便签默认样式" : "当前便签样式",systemImage:"eye")
                        .font(.system(size:13,weight:.medium)).foregroundStyle(.secondary)
                    Spacer()
                    sizeMenu
                }.padding(.horizontal,22).padding(.top,15)
            }
        }
    }

    private var availableArea: CGSize {
        if let target { return store.bounds(for:target).size }
        return (store.main?.screen ?? NSScreen.main!).visibleFrame.insetBy(dx:4,dy:4).size
    }

    private var sizeMenu: some View {
        let requested = style.wrappedValue.paperScale
        let sheet = style.wrappedValue.fitted(to:availableArea)
        let dimensions = "\(Int(sheet.paperSize.width)) × \(Int(sheet.paperSize.height))"
        let title = requested.map { $0.x == $0.y ? "\(Int(($0.x * 100).rounded()))%" : dimensions } ?? "自动适配"
        return Menu {
            Button { style.paperScale.wrappedValue = nil } label: {
                if requested == nil { Label("自动适配",systemImage:"checkmark") } else { Text("自动适配") }
            }
            Divider()
            ForEach([75,100,125,150,200],id:\.self) { percent in
                let option = PaperScale(CGFloat(percent)/100)
                Button { style.paperScale.wrappedValue = option } label: {
                    if requested == option { Label("\(percent)%",systemImage:"checkmark") }
                    else { Text("\(percent)%") }
                }
            }
            Divider()
            Button("自定义大小…") { customSize = true }
        } label: {
            Label(resizing ? dimensions : title,systemImage:"arrow.up.left.and.arrow.down.right")
        }.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
            .font(.system(size:12,weight:.medium)).monospacedDigit().foregroundStyle(Chrome.selection)
            .padding(.horizontal,8).frame(height:26)
            .background(.white.opacity(0.85),in:RoundedRectangle(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(.black.opacity(0.07)))
            .accessibilityLabel("纸张大小，\(title)").help("拖动纸角调整大小，双击纸角恢复自动适配")
            .popover(isPresented:$customSize,arrowEdge:.bottom) {
                CustomSizeEditor(style:style,initial:sheet)
            }
    }

    private let four = Array(repeating:GridItem(.flexible(),spacing:6),count:4)
    private static let palette: [Tint] = [.snow,.cream,.lemon,.apricot,.coral,.peach,.rose,.kraft,
                                          .green,.sage,.mint,.lake,.blue,.slate,.violet,.lilac]

    private func heading(_ title:String,_ detail:String) -> some View {
        HStack {
            Text(title).font(Chrome.heading)
            Spacer()
            Text(detail).font(.system(size:12)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var paperOptions: some View {
        let s = style.wrappedValue
        VStack(alignment:.leading,spacing:7) {
            HStack {
                heading("纸张形状",s.shape.rawValue)
                Button { expandedShapes.toggle() } label: {
                    HStack(spacing:4) {
                        Text(expandedShapes ? "收起" : "全部 \(SheetShape.allCases.count) 款")
                        Image(systemName:expandedShapes ? "chevron.up" : "chevron.down").font(.system(size:10))
                    }
                }.controlSize(.small)
            }
            let shapes = SheetShape.allCases
            let visible = shapes.prefix(8).contains(s.shape) ? Array(shapes.prefix(8)) : Array(shapes.prefix(7)) + [s.shape]
            LazyVGrid(columns:four,spacing:7) {
                ForEach(expandedShapes ? shapes : visible,id:\.self) { kind in
                    let small = PaperStyle(shape:kind,tint:s.tint,fastener:.none,shadow:false)
                    let factor = min(53/kind.size.width,36/kind.size.height)
                    Button {
                        var next = s
                        next.shape = kind
                        next.paperScale = s.paperScale?.constrained(for:kind)
                        style.wrappedValue = next
                    } label: {
                        Paper(style:small,compact:true)
                            .frame(width:kind.size.width*factor,height:kind.size.height*factor)
                            .overlay(PaperEdge(kind:kind).stroke(.black.opacity(0.09),lineWidth:0.7))
                            .shadow(color:.black.opacity(0.09),radius:1,y:1)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.shape == kind))
                }
            }
        }
        VStack(alignment:.leading,spacing:9) {
            heading("纸张颜色",s.tint.rawValue)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:3),count:8),spacing:7) {
                ForEach(Self.palette,id:\.self) { tint in
                    let active = s.tint == tint
                    Button { style.tint.wrappedValue = tint } label: {
                        Circle().fill(Color(rgb:tint.hex)).frame(width:28,height:28)
                            .overlay(Circle().stroke(.black.opacity(0.1),lineWidth:0.7))
                            .padding(3).overlay(Circle().stroke(active ? Chrome.selection : .clear,lineWidth:1.5))
                            .overlay { if active { Image(systemName:"checkmark").font(.system(size:12,weight:.semibold)) } }
                            .frame(maxWidth:.infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(tint.rawValue).accessibilityLabel(tint.rawValue)
                        .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
        VStack(alignment:.leading,spacing:6) {
            heading("纸面底纹",s.ruling.rawValue)
            HStack(spacing:6) {
                ForEach(Ruling.allCases,id:\.self) { kind in
                    Button { style.ruling.wrappedValue = kind } label: {
                        patternSample(kind,nil)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.ruling == kind))
                }
            }
        }
        VStack(alignment:.leading,spacing:6) {
            heading("固定方式",s.fastener.rawValue)
            HStack(spacing:6) {
                ForEach(Fastener.allCases,id:\.self) { kind in
                    Button { style.fastener.wrappedValue = kind } label: {
                        PaperTexture(tint:s.tint).clipShape(RoundedRectangle(cornerRadius:2))
                            .frame(width:44,height:23)
                            .overlay(RoundedRectangle(cornerRadius:2).stroke(.black.opacity(0.09),lineWidth:0.7))
                            .overlay(alignment:.top) { PaperFastener(kind:kind,tint:s.tint,compact:true,thumbnail:true) }
                            .offset(y:4)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.fastener == kind))
                }
            }
        }
    }

    private func patternSample(_ ruling:Ruling,_ mark:Watermark?) -> some View {
        PaperTexture(tint:style.wrappedValue.tint).frame(width:52,height:34)
            .overlay(PaperPattern(ruling:ruling,watermark:mark,swatch:true))
            .clipShape(RoundedRectangle(cornerRadius:4))
            .overlay(RoundedRectangle(cornerRadius:4).stroke(.black.opacity(0.09),lineWidth:0.7))
    }

    @ViewBuilder private var textOptions: some View {
        let s = style.wrappedValue
        VStack(spacing:10) {
            heading("字体",s.face == .pen ? "手写体 · 翩翩体" : s.face.rawValue)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:7) {
                ForEach(Typeface.allCases,id:\.self) { face in
                    let selected = s.face == face
                    Button { style.face.wrappedValue = face } label: {
                        VStack(alignment:.leading,spacing:3) {
                            HStack {
                                Text(face == .pen ? "翩翩体" : face.rawValue).font(.system(size:11)).foregroundStyle(.secondary)
                                Spacer()
                                if selected { Image(systemName:"checkmark").font(.system(size:11,weight:.semibold)) }
                            }
                            Text(face.available ? "去花店  5 PM" : "此 Mac 未安装").font(face.font(19)).lineLimit(1).minimumScaleFactor(0.8)
                        }.padding(.horizontal,11).frame(height:53)
                            .background(RoundedRectangle(cornerRadius:8).fill(selected ? Chrome.selection.opacity(0.065) : Chrome.canvas.opacity(0.65)))
                            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(selected ? Chrome.selection : .clear,lineWidth:1.5))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!face.available).accessibilityLabel(face.rawValue)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        Divider()
        HStack { Text("字号").frame(width:66,alignment:.leading); FontSizeControl(size:style.size) }
        HStack { Text("文字颜色").frame(width:66,alignment:.leading); InkPalette(ink:style.ink) }
    }

    @ViewBuilder private var decorations: some View {
        let s = style.wrappedValue
        let columns = Array(repeating:GridItem(.flexible(),spacing:5),count:5)
        VStack(spacing:8) {
            heading("手绘图案",s.sketch?.rawValue ?? "无")
            LazyVGrid(columns:columns,spacing:6) {
                Button { style.sketch.wrappedValue = nil } label: {
                    Image(systemName:"circle.slash").font(.system(size:21,weight:.light)).foregroundStyle(.secondary)
                }.buttonStyle(SampleButton(title:"无",selected:s.sketch == nil)).help("无手绘图案")
                ForEach(Sketch.allCases,id:\.self) { kind in
                    Button { style.sketch.wrappedValue = kind } label: {
                        InkSketch(kind:kind).frame(width:48,height:36)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.sketch == kind))
                }
            }
        }
        Divider()
        VStack(spacing:9) {
            heading("纸面水印",s.watermark?.rawValue ?? "无")
            LazyVGrid(columns:columns,spacing:6) {
                Button { style.watermark.wrappedValue = nil } label: {
                    patternSample(.plain,nil)
                }.buttonStyle(SampleButton(title:"无",selected:s.watermark == nil)).help("无纸面水印")
                ForEach(Watermark.allCases,id:\.self) { mark in
                    Button { style.watermark.wrappedValue = mark } label: {
                        patternSample(.plain,mark)
                    }.buttonStyle(SampleButton(title:mark.rawValue,selected:s.watermark == mark))
                }
            }
        }
    }
}

private struct CustomSizeEditor: View {
    @Binding var style: PaperStyle
    @ViewState private var width: String
    @ViewState private var height: String
    @Environment(\.dismiss) private var dismiss
    init(style:Binding<PaperStyle>,initial:PaperStyle) {
        _style = style
        _width = ViewState(initialValue:String(Int(initial.paperSize.width)))
        _height = ViewState(initialValue:String(Int(initial.paperSize.height)))
    }
    private var scale: PaperScale? {
        let base = style.shape.size
        guard let w = Int(width), let h = Int(height) else { return nil }
        let desired = PaperScale(CGFloat(w)/base.width,CGFloat(h)/base.height).constrained(for:style.shape)
        guard Int((base.width*desired.x).rounded()) == w,
              !style.shape.freeResize || Int((base.height*desired.y).rounded()) == h else { return nil }
        return desired
    }
    private var linkedHeight: String {
        guard let scale else { return "—" }
        return String(Int((style.shape.size.height * scale.y).rounded()))
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("自定义大小").font(.headline)
            HStack(spacing:8) {
                TextField("宽",text:$width).frame(width:58)
                Image(systemName:style.shape.freeResize ? "multiply" : "link").foregroundStyle(.secondary)
                TextField("高",text:style.shape.freeResize ? $height : .constant(linkedHeight))
                    .frame(width:58).disabled(!style.shape.freeResize)
                Text("pt").foregroundStyle(.secondary)
            }.textFieldStyle(.roundedBorder).monospacedDigit()
            Text(style.shape.freeResize ? "宽高可分别调整 · 75%–200%" : "调整宽度时等比例缩放 · 75%–200%")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用") {
                    if let scale { style.paperScale = scale; dismiss() }
                }.keyboardShortcut(.defaultAction).disabled(scale == nil)
            }
        }.padding(16).fixedSize()
    }
}

// Track in window coordinates so moving the hit area while dragging never feeds
// the view's own displacement back into the next mouse event.
struct PreviewCorner: NSViewRepresentable {
    let corner: ResizeCorner
    let sheet: PaperStyle
    let zoom: CGFloat
    @Binding var scale: PaperScale?
    @Binding var resizing: Bool

    final class Grip: NSView {
        var control: PreviewCorner
        private var start: (point:CGPoint,control:PreviewCorner)?
        init(_ control:PreviewCorner) { self.control = control; super.init(frame:.zero) }
        required init?(coder:NSCoder) { fatalError() }
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds,cursor:control.corner.cursor) }
        override func mouseDown(with event:NSEvent) {
            if event.clickCount == 2 { control.scale = nil; return }
            start = (event.locationInWindow,control)
        }
        override func mouseDragged(with event:NSEvent) {
            guard let start else { return }
            let origin = start.control
            // The preview grows symmetrically around its center.
            let delta = CGSize(width:2*(event.locationInWindow.x-start.point.x)/origin.zoom,
                               height:2*(event.locationInWindow.y-start.point.y)/origin.zoom)
            let frame = CGRect(origin:.zero,size:origin.sheet.panelSize)
            let value = origin.corner.resized(frame,shape:origin.sheet.shape,delta:delta,in:.infinite).scale
            control.resizing = true
            control.scale = value
            origin.corner.cursor.set()
        }
        override func mouseUp(with event:NSEvent) { start = nil; control.resizing = false }
    }
    func makeNSView(context:Context) -> Grip { Grip(self) }
    func updateNSView(_ view:Grip,context:Context) { view.control = self }
}

struct PresetShelf: View {
    @Binding var style: PaperStyle
    @Binding var previous: PaperStyle?
    private static func thumbnail(_ preset:PaperStyle) -> PaperStyle {
        var copy = preset
        copy.fastener = .none
        return copy
    }
    static let presets: [(String,PaperStyle)] = [
        ("晨间咖啡",.init(tint:.cream,face:.journal,size:22,sketch:.coffee,ruling:.lines)),
        ("花店来信",.init(shape:.scallop,tint:.peach,face:.brush,size:22,ink:0x733647,fastener:.clip,sketch:.tulips,watermark:.meadow)),
        ("山野手札",.init(shape:.portrait,tint:.sage,face:.kai,size:21,ink:0x253E32,fastener:.pin,sketch:.mountain,ruling:.dots,watermark:.leaves)),
        ("海边车票",.init(shape:.ticket,tint:.blue,face:.poster,size:18,ink:0x24384E,fastener:.none,sketch:.boat,watermark:.post)),
        ("猫咪留言",.init(shape:.bubble,tint:.lemon,face:.doll,size:20,fastener:.none,sketch:.cat,watermark:.paws)),
        ("晚安星球",.init(shape:.torn,tint:.violet,face:.script,size:23,ink:0x3D304E,sketch:.planet,watermark:.stars)),
        ("晴空漫步",.init(shape:.cloud,tint:.snow,face:.round,size:23,ink:0x324961,fastener:.none,sketch:.sun,watermark:.stars)),
        ("蜜桃午茶",.init(shape:.rounded,tint:.apricot,face:.journal,size:20,ink:0x65382F,fastener:.clip,sketch:.cake,watermark:.plaid)),
        ("薄荷日记",.init(shape:.notebook,tint:.mint,face:.pen,size:22,ink:0x21493C,fastener:.none,sketch:.sprout,ruling:.grid)),
        ("猫猫值班",.init(shape:.cat,tint:.lilac,face:.doll,size:24,ink:0x432F56,fastener:.none,sketch:.heart,watermark:.paws)),
        ("樱桃汽水",.init(shape:.circle,tint:.rose,face:.poster,size:25,ink:0x71283B,fastener:.pin,sketch:.cherries)),
        ("沿海骑行",.init(shape:.strip,tint:.lake,face:.system,size:21,ink:0x123F49,fastener:.tape,sketch:.bicycle,watermark:.waves)),
        ("旧书拾光",.init(shape:.bookmark,tint:.kraft,face:.song,size:19,ink:0x49311A,fastener:.clip,sketch:.book,ruling:.lines)),
        ("月下山影",.init(shape:.arch,tint:.slate,face:.stone,size:21,ink:0x253651,fastener:.none,sketch:.moon,watermark:.peaks)),
        ("春日相册",.init(shape:.tag,tint:.green,face:.journal,size:20,ink:0x37441D,fastener:.pin,sketch:.camera,ruling:.dots)),
        ("一封情书",.init(shape:.ribbon,tint:.coral,face:.brush,size:19,ink:0x65232D,fastener:.none,sketch:.envelope,watermark:.hearts)),
        ("空邮便笺",.init(shape:.portrait,tint:.snow,face:.mono,size:20,ink:0x304762,fastener:.clip,sketch:.plane,ruling:.lines,watermark:.post)),
        ("散步时间",.init(shape:.square,tint:.lemon,face:.pen,size:22,ink:0x503322,fastener:.tape,sketch:.dog,watermark:.paws))
    ]
    static let pageSize = 6
    static var pageCount: Int { (presets.count + pageSize - 1)/pageSize }
    static func presets(on page:Int) -> ArraySlice<(String,PaperStyle)> {
        presets.dropFirst(page * pageSize).prefix(pageSize)
    }
    static func pageIndex(for style:PaperStyle) -> Int {
        (presets.firstIndex { $0.1 == appearance(of:style) } ?? 0) / pageSize
    }
    private static func appearance(of style:PaperStyle) -> PaperStyle {
        var result = style
        result.paperScale = nil
        return result
    }
    @ViewState private var page = 0

    private var pager: some View {
        HStack(spacing:0) {
            Button { page -= 1 } label: {
                Image(systemName:"chevron.left").frame(width:24,height:22).contentShape(Rectangle())
            }.disabled(page == 0).help("上一组搭配").accessibilityLabel("上一组搭配")
            Text("\(page + 1) / \(Self.pageCount)")
                .monospacedDigit().foregroundStyle(.secondary).frame(minWidth:34)
                .accessibilityLabel("第 \(page + 1) 组，共 \(Self.pageCount) 组")
            Button { page += 1 } label: {
                Image(systemName:"chevron.right").frame(width:24,height:22).contentShape(Rectangle())
            }.disabled(page + 1 == Self.pageCount).help("下一组搭配").accessibilityLabel("下一组搭配")
        }.buttonStyle(.borderless).font(.system(size:12,weight:.medium)).controlSize(.regular)
    }
    var body: some View {
        VStack(spacing:9) {
            HStack {
                Text("灵感搭配").font(.system(size:13,weight:.semibold))
                Spacer()
                if let previous {
                    Button {
                        style = previous
                        page = Self.pageIndex(for:previous)
                        self.previous = nil
                    } label: { Label("还原",systemImage:"arrow.uturn.backward") }
                        .buttonStyle(.plain).font(.system(size:12))
                        .help("还原之前的样式").accessibilityLabel("还原之前的样式")
                    Divider().frame(height:12)
                }
                pager
            }
            HStack(spacing:6) {
                ForEach(Self.presets(on:page),id:\.0) { title, preset in
                    let factor = min(63/preset.shape.size.width,51/preset.shape.size.height)
                    let width = preset.shape.size.width * factor, height = preset.shape.size.height * factor
                    Button {
                        var next = preset
                        next.paperScale = style.paperScale?.constrained(for:preset.shape)
                        if previous == nil && style != next { previous = style }
                        style = next
                    } label: {
                        Paper(style:Self.thumbnail(preset),compact:true)
                            .frame(width:preset.shape.size.width,height:preset.shape.size.height)
                            .scaleEffect(factor)
                            .frame(width:width,height:height)
                            .overlay(alignment:.top) {
                                PaperFastener(kind:preset.fastener,tint:preset.tint,compact:true,thumbnail:true)
                                    .scaleEffect(0.58,anchor:.top)
                            }
                            .overlay {
                                if let sketch = preset.sketch {
                                    let iconWidth = min(32,width * 0.8,height * 0.9)
                                    InkSketch(kind:sketch).frame(width:iconWidth,height:iconWidth * 0.75)
                                        .offset(y:preset.fastener == .none ? 0 : 3)
                                }
                            }
                            .rotationEffect(.degrees(preset.tilt*1.6))
                    }.buttonStyle(SampleButton(title:title,selected:Self.appearance(of:style) == preset,large:true))
                        .help("应用「\(title)」的纸张、文字和装饰")
                }
            }
        }.padding(.horizontal,20).padding(.top,12).padding(.bottom,15)
            .frame(maxWidth:680).background(.white.opacity(0.8),in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(.black.opacity(0.06)))
            .padding(.horizontal,20).padding(.bottom,18)
            .onAppear { page = Self.pageIndex(for:style) }
    }
}

private struct SampleButton: ButtonStyle {
    let title: String
    let selected: Bool
    var large = false
    @ViewState private var hovered = false
    func makeBody(configuration:Configuration) -> some View {
        let tile = RoundedRectangle(cornerRadius:9)
        VStack(spacing:4) {
            configuration.label.frame(maxWidth:.infinity).frame(height:large ? 65 : 44)
                .background(tile.fill(Chrome.selection.opacity(configuration.isPressed ? 0.13 : (hovered || selected ? 0.06 : 0))))
                .overlay(tile.strokeBorder(selected ? Chrome.selection : .clear,lineWidth:1.5))
            Text(title).font(.system(size:12,weight:selected ? .medium : .regular))
                .foregroundStyle(Color(rgb:selected ? 0x2A2724 : 0x655F59))
        }.frame(maxWidth:.infinity).contentShape(Rectangle())
            .onHover { hovered = $0 }.accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct InkPalette: View {
    @Binding var ink: Int
    private static let colors = [("墨黑",0x34312E),("咖啡棕",0x382C23),("深紫",0x3D304E),("墨绿",0x285744),("暗红",0x973C42)]
    var body: some View {
        HStack(spacing:10) {
            ForEach(Self.colors,id:\.1) { name, rgb in
                Button { ink = rgb } label: {
                    Circle().fill(Color(rgb:rgb)).frame(width:18,height:18).padding(2.5)
                        .overlay(Circle().stroke(rgb == ink ? Chrome.selection : .clear,lineWidth:1.4))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(name).accessibilityLabel(name)
                    .accessibilityAddTraits(rgb == ink ? .isSelected : [])
            }
            Divider().frame(height:16)
            ColorPicker("自定义文字颜色",selection:Binding(get:{ Color(rgb:ink) },set:{ color in
                guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                ink = [c.redComponent,c.greenComponent,c.blueComponent].reduce(0) { $0 * 256 + Int(($1 * 255).rounded()) }
            }),supportsOpacity:false).labelsHidden().help("自定义文字颜色")
        }
    }
}

struct FontSizeControl: View {
    @Binding var size: Double
    @ViewState private var draft: String?
    @FocusState private var focused: Bool
    static let limits = 13.0...32.0

    static func parsed(_ text:String) -> Double? {
        guard let number = Double(text.trimmingCharacters(in:.whitespacesAndNewlines)), number.isFinite else { return nil }
        return min(limits.upperBound,max(limits.lowerBound,number.rounded()))
    }

    private func commit() {
        if let draft, let value = Self.parsed(draft) { size = value }
        draft = nil
    }

    var body: some View {
        let value = Binding(get:{ size },set:{ newValue in
            draft = nil
            focused = false
            size = newValue.rounded()
        })
        Slider(value:value,in:Self.limits).accessibilityLabel("字号")
        TextField("字号",text:Binding(get:{ draft ?? String(Int(size)) },set:{ text in
            draft = text
            if let number = Double(text), Self.limits.contains(number) { size = number.rounded() }
        }))
        .textFieldStyle(.roundedBorder).multilineTextAlignment(.center).monospacedDigit().frame(width:39)
        .focused($focused).onSubmit { commit(); focused = false }
        .onChange(of:focused) { if !focused { commit() } }
        .onExitCommand { draft = nil; focused = false }
        .onChange(of:size) { if !focused { draft = nil } }
        Text("pt").foregroundStyle(.secondary)
        Stepper("字号",value:value,in:Self.limits,step:1).labelsHidden()
    }
}

// Scope the custom scroller to the paper, leaving the settings sidebar alone.
private struct PreviewScroller: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let scroll = enclosingScrollView { PaperScroller.install(in:scroll) }
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) {}
}

private struct UpdateSection: View {
    @ObservedObject var updates: UpdateChecker
    var body: some View {
        Section("软件更新") {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:40,height:40)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:4) {
                    Text("DeskPaper  \(updates.installed)").fontWeight(.medium)
                    status.font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if updates.hasUpdate {
                    Button { updates.offerUpdate() } label: {
                        Label("查看更新",systemImage:"arrow.down.circle")
                    }
                }
                Button { updates.check() } label: {
                    Label(updates.status == .checking ? "正在检测…" : "检测更新",systemImage:"arrow.clockwise")
                }.disabled(updates.status == .checking)
            }.buttonStyle(LightActionStyle()).padding(.vertical,3)
        }
    }
    @ViewBuilder private var status: some View {
        switch updates.status {
        case .idle: Text("启动时自动检测更新")
        case .checking: Text("正在查询最新版本…")
        case .current: Text("已是最新版本")
        case .available(let release): Text("发现新版本 \(release) · Apple 芯片版")
        case .failed: Text("暂时无法检测更新，请检查网络后重试")
        }
    }
}

struct Preferences: View {
    @ObservedObject var store: Workspace
    @ViewState private var enabled = FIFinderSyncController.isExtensionEnabled
    var body: some View {
        Form {
            UpdateSection(updates:store.updates)
            Section("启动与桌面") {
                Toggle("启动时打开样式编辑器",isOn:$store.library.openStyles)
                Toggle("在所有桌面空间显示同一组便签",isOn:$store.library.shareSpaces)
                    .onChange(of:store.library.shareSpaces) { store.relayout() }
            }
            Section("桌面右键新建 · 实验功能") {
                LabeledContent("访达扩展",value:enabled ? "已启用" : "未启用")
                Button("管理访达扩展…") { FIFinderSyncController.showExtensionManagementInterface() }
                Text("启用 DeskPaper 扩展后，在桌面或访达的桌面文件夹空白处点右键。菜单显示取决于 macOS 版本。").foregroundStyle(.secondary)
            }
            Section("本机数据") {
                if store.library.notes.contains(where: { $0.sample }) {
                    Button("移除未改动的示例便签") { store.remove(Set(store.library.notes.filter(\.sample).map(\.id))) }
                }
                Button("在访达中显示便签文件") { NSWorkspace.shared.activateFileViewerSelecting([store.file.url]) }
            }
        }.formStyle(.grouped).padding(.horizontal,60)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            enabled = FIFinderSyncController.isExtensionEnabled
        }
    }
}

// A folded corner ties the toolbar action to the paper on the canvas.
private struct PostNoteIcon: View {
    var body: some View {
        Canvas { context, _ in
            let sheet = Path { p in
                p.move(to:CGPoint(x:3.5,y:1))
                p.addLine(to:CGPoint(x:12.5,y:1))
                p.addQuadCurve(to:CGPoint(x:15,y:3.5),control:CGPoint(x:15,y:1))
                p.addLine(to:CGPoint(x:15,y:10))
                p.addLine(to:CGPoint(x:10,y:15))
                p.addLine(to:CGPoint(x:3.5,y:15))
                p.addQuadCurve(to:CGPoint(x:1,y:12.5),control:CGPoint(x:1,y:15))
                p.addLine(to:CGPoint(x:1,y:3.5))
                p.addQuadCurve(to:CGPoint(x:3.5,y:1),control:CGPoint(x:1,y:1))
                p.closeSubpath()
            }
            let fold = Path { p in
                p.move(to:CGPoint(x:10,y:15))
                p.addLine(to:CGPoint(x:15,y:10))
                p.addLine(to:CGPoint(x:10,y:10))
                p.closeSubpath()
            }
            let edge = Color(rgb:0x686664)
            context.fill(sheet,with:.color(.white))
            context.stroke(sheet,with:.color(edge),lineWidth:1)
            context.fill(fold,with:.color(edge))
            var plus = Path()
            plus.move(to:CGPoint(x:4.5,y:7)); plus.addLine(to:CGPoint(x:9.5,y:7))
            plus.move(to:CGPoint(x:7,y:4.5)); plus.addLine(to:CGPoint(x:7,y:9.5))
            context.stroke(plus,with:.foreground,style:StrokeStyle(lineWidth:1.4,lineCap:.round))
        }.frame(width:16,height:16).accessibilityHidden(true)
    }
}

private struct LightActionStyle: ButtonStyle {
    var compact = false
    @ViewState private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration:Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius:compact ? 7 : 9,style:.continuous)
        let pressed = configuration.isPressed
        let fill = Color.black.opacity(pressed ? 0.12 : (hovered && enabled ? 0.08 : 0.045))
        configuration.label
            .font(.system(size:compact ? 12 : 13,weight:.medium)).foregroundStyle(Chrome.accent)
            .padding(.horizontal,compact ? 9 : 13).frame(height:compact ? 26 : 30)
            .background(shape.fill(fill))
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration:0.12),value:hovered)
    }
}

struct MainView: View {
    @ObservedObject var store: Workspace
    private var toolbar: some View {
        HStack(spacing:10) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:25,height:25)
            Text("DeskPaper").font(.system(size:15,weight:.semibold))
            Divider().frame(height:15)
            Text(store.settingsVisible ? "设置" : "便签样式").foregroundStyle(.secondary)
            Spacer()
            if !store.settingsVisible {
                Button { store.showSettings() } label: {
                    Image(systemName:"gearshape").font(.system(size:16)).foregroundStyle(.secondary)
                        .frame(width:28,height:28).contentShape(Rectangle())
                }.buttonStyle(.plain).help("设置").accessibilityLabel("设置")
            }
            Button {
                if store.settingsVisible { store.settingsVisible = false }
                else if store.styling != nil { store.main?.close() }
                else { store.create() }
            } label: {
                if store.settingsVisible || store.styling != nil { Text("完成").frame(minWidth:54) }
                else {
                    HStack(spacing:7) {
                        PostNoteIcon()
                        Text("贴到桌面")
                    }
                }
            }.buttonStyle(LightActionStyle())
        }.padding(.leading,90).padding(.trailing,17).frame(height:50).background(Chrome.toolbar)
    }
    var body: some View {
        VStack(spacing:0) {
            toolbar
            Divider()
            if let message = store.errorMessage { Text(message).foregroundStyle(.red).padding() }
            ZStack {
                Inspector(store:store).id(store.styling)
                    .opacity(store.settingsVisible ? 0 : 1).allowsHitTesting(!store.settingsVisible)
                    .accessibilityHidden(store.settingsVisible).disabled(store.settingsVisible)
                if store.settingsVisible { Preferences(store:store) }
            }
        }.frame(minWidth:900,minHeight:560).background(Color.white)
            .onReceive(NotificationCenter.default.publisher(for:NSWindow.didChangeScreenNotification)) { event in
                if let window = event.object as? NSWindow, window === store.main { store.objectWillChange.send() }
            }
            .tint(Chrome.accent).accentColor(Chrome.accent).environment(\.colorScheme,.light)
    }
}
