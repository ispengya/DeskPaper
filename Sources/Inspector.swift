import SwiftUI
import FinderSync

struct Inspector: View {
    @ObservedObject var store: Workspace
    @ViewState private var exampleText = "# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 去花店"
    var target: Note? { store.styling.flatMap(store.note) }
    var style: Binding<PaperStyle> {
        Binding(get: { target?.style ?? store.library.defaults }, set: { value in
            if let id = target?.id {
                store.change(id) { $0.style = value }
                store.layout(id)
            } else { store.library.defaults = value }
        })
    }
    var body: some View {
        let s = style.wrappedValue
        let example = s.shape == .strip ? "下班记得取快递！" : (s.shape == .circle ? "喝水！" : exampleText)
        let sample = target ?? Note(text:example,style:s)
        let inset:CGFloat = s.shape == .circle ? 45 : 20
        GeometryReader { area in
        let width = max(408, area.size.width * 0.45)
        let scale = min((area.size.width-width)*0.59/284,(area.size.height-125)/s.shape.size.height)
        HStack(spacing:0) {
            ZStack {
                Color(rgb:0xF4F2F0)
                Canvas { context, size in
                    for x in stride(from:10.0,to:size.width,by:16) {
                        for y in stride(from:10.0,to:size.height,by:16) {
                            context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:1.6,height:1.6)),with:.color(.secondary.opacity(0.22)))
                        }
                    }
                }
                ScrollView {
                    MarkdownBody(note: sample) { row in
                        if let id = target?.id { store.change(id){ $0.toggle(row) } }
                        else { var copy = sample; copy.toggle(row); exampleText = copy.text }
                    }.background(PreviewScroller())
                }.scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor((s.shape == .strip || s.shape == .circle) && sample.lines.count == 1 ? .center:.top)
                .padding(.horizontal,inset).padding(.top,max(inset+8,37)).padding(.bottom,inset)
                .frame(width:s.shape.size.width,height:s.shape.size.height)
                .background(Paper(style:s,curl:target?.curl ?? .right(1))).environment(\.colorScheme,.light)
                .scaleEffect(scale).rotationEffect(.degrees(s.tilt)).offset(y:9)
            }.overlay(alignment:.topLeading) {
                Text(target == nil ? "实时预览" : "实时预览 · 当前便签").font(.system(size:16,weight:.medium)).foregroundStyle(.secondary).padding(24)
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Text("纸张形状").font(.system(size:19,weight:.semibold))
                    HStack(spacing:0) {
                        ForEach(SheetShape.allCases,id:\.self) { kind in
                            let small = PaperStyle(shape:kind,tint:s.tint,fastener:.none,shadow:false)
                            Button { style.shape.wrappedValue = kind } label: {
                                VStack(spacing:7) {
                                    Paper(style:small,compact:true)
                                        .frame(width:kind == .strip ? 75:62,height:kind == .strip ? 39:62)
                                        .background(PaperEdge(kind:kind).fill(.black.opacity(0.09)).offset(y:2))
                                        .frame(width:84,height:80)
                                        .overlay(RoundedRectangle(cornerRadius:11).stroke(s.shape == kind ? Color.blue : .clear,lineWidth:2))
                                    Text(kind.rawValue).font(.system(size:15))
                                }.frame(maxWidth:.infinity)
                            }.buttonStyle(.plain)
                        }
                    }
                    Text("纸张颜色").font(.system(size:19,weight:.semibold))
                    HStack(spacing:0) {
                        ForEach(Tint.allCases,id:\.self) { tint in
                            Button { style.tint.wrappedValue = tint } label: {
                                Image(nsImage:Stationery.sheets[tint]!.flat).resizable().scaledToFill().scaleEffect(1.3)
                                    .frame(width:47,height:47).clipShape(Circle())
                                    .overlay(Circle().stroke(.black.opacity(0.07)))
                                    .padding(3).overlay(Circle().stroke(s.tint == tint ? Color.blue : .clear,lineWidth:2))
                                    .frame(maxWidth:.infinity)
                            }.buttonStyle(.plain).help(tint.rawValue).accessibilityLabel(tint.rawValue)
                        }
                    }
                    FastenerPicker(selection:style.fastener, tint:s.tint)
                    Divider()
                    HStack {
                        Text("字体").frame(width:105,alignment:.leading)
                        Menu {
                            ForEach(Typeface.allCases,id:\.self) { f in Button(f.rawValue) { style.face.wrappedValue = f } }
                        } label: {
                            HStack { Text(s.face.rawValue); Spacer(); Image(systemName:"chevron.down").foregroundStyle(.blue) }
                                .padding(.horizontal,12).frame(height:32)
                                .overlay(RoundedRectangle(cornerRadius:7).stroke(.black.opacity(0.16)))
                        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                    }
                    HStack(spacing:8) {
                        Text("字号").frame(width:105,alignment:.leading)
                        Slider(value:Binding(get:{s.size},set:{style.size.wrappedValue = $0.rounded()}),in:13...32)
                        Text("\(Int(s.size)) pt").monospacedDigit().frame(width:70,height:31)
                            .overlay(RoundedRectangle(cornerRadius:7).stroke(.black.opacity(0.16)))
                    }
                    HStack {
                        Text("文字颜色").frame(width:105,alignment:.leading)
                        ColorPicker("文字颜色",selection:Binding(get: {Color(rgb:s.ink)}, set:{ color in
                            guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                            style.ink.wrappedValue = Int(c.redComponent*255)*65536 + Int(c.greenComponent*255)*256 + Int(c.blueComponent*255)
                        }),supportsOpacity:false).labelsHidden()
                    }
                    Divider()
                    HStack { Text("纸张投影"); Spacer(); Toggle("纸张投影",isOn:style.shadow).labelsHidden() }
                    Divider()
                    HStack {
                        Text("手绘装饰")
                        Spacer()
                        Picker("手绘装饰",selection:style.sketch) {
                            Text("无").tag(Sketch?.none)
                            ForEach(Sketch.allCases,id:\.self) { f in Text(f.rawValue).tag(Optional(f)) }
                        }.labelsHidden()
                    }
                    HStack { Text("横线纸"); Spacer(); Toggle("横线纸",isOn:Binding(get:{s.ruled == true},set:{style.ruled.wrappedValue = $0})).labelsHidden() }
                    HStack {
                        Button("恢复初始样式") { style.wrappedValue = PaperStyle() }
                        Spacer()
                        if target != nil { Button("设为默认样式") { store.library.defaults = s } }
                    }.font(.callout).buttonStyle(.borderless)
                }.toggleStyle(PaperSwitch()).font(.system(size:17,weight:.medium)).padding(.horizontal,30).padding(.vertical,23)
            }.frame(width:width).background(Color.white)
        }
        }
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

private struct FastenerPicker: View {
    @Binding var selection: Fastener
    let tint: Tint

    var body: some View {
        VStack(alignment:.leading, spacing:8) {
            Text("固定方式").font(.system(size:19,weight:.semibold))
            HStack(spacing:0) {
                ForEach(Fastener.allCases, id: \.self) { kind in
                    Button { selection = kind } label: {
                        VStack(spacing:5) {
                            PaperTexture(tint:tint, curl:.flat)
                                .clipShape(RoundedRectangle(cornerRadius:3))
                                .frame(width:58, height:29)
                                .shadow(color:.black.opacity(0.13), radius:1, y:1)
                                .overlay(alignment:.top) {
                                    PaperFastener(kind:kind, compact:true, thumbnail:true)
                                }
                                .padding(.top,10).frame(width:76, height:55)
                                .overlay(RoundedRectangle(cornerRadius:10).stroke(selection == kind ? Color.blue : .clear, lineWidth:2))
                            Text(kind.rawValue).font(.system(size:15))
                        }.frame(maxWidth:.infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selection == kind ? .isSelected : [])
                }
            }
        }
    }
}

struct Preferences: View {
    @ObservedObject var store: Workspace
    @ViewState private var enabled = FIFinderSyncController.isExtensionEnabled
    var body: some View {
        Form {
            Section("启动与桌面") {
                Toggle("启动时打开总览",isOn:$store.library.openBoard)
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

struct MainView: View {
    private var blue: LinearGradient { LinearGradient(colors:[Color(rgb:0x289BFF),Color(rgb:0x0473EF)],startPoint:.top,endPoint:.bottom) }
    @ObservedObject var store: Workspace
    var body: some View {
        VStack(spacing:0) {
            ZStack {
                HStack(spacing:12) {
                    Divider().frame(height:24)
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:34,height:34)
                    Text("DeskPaper").font(.system(size:19,weight:.semibold))
                    Spacer()
                    Button { store.show(2) } label: { Image(systemName:"gearshape").font(.title3) }.buttonStyle(.plain).help("设置")
                    Button {
                        if store.tab == 1, store.styling != nil { store.show() } else { store.create() }
                    } label: {
                        Group {
                            if store.tab == 1, store.styling != nil { Text("完成") }
                            else { Label(store.tab == 1 ? "贴到桌面" : "新建便签",systemImage:"plus") }
                        }.font(.system(size:15,weight:.medium)).foregroundStyle(.white)
                            .frame(width:115,height:34).background(blue,in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain)
                }.padding(.leading,86).padding(.trailing,22)
                HStack(spacing:0) {
                    ForEach(0..<(store.tab == 2 ? 3:2),id:\.self) { i in
                        Button { store.show(i) } label: {
                            Text(["总览","样式","设置"][i]).font(.system(size:15,weight:.medium))
                                .foregroundStyle(store.tab == i ? .white : .black)
                                .frame(width:96,height:32).contentShape(Rectangle())
                                .background { if store.tab == i { RoundedRectangle(cornerRadius:8).fill(blue) } }
                        }.buttonStyle(.plain)
                    }
                }.background(.white.opacity(0.36),in:RoundedRectangle(cornerRadius:8))
                    .overlay(RoundedRectangle(cornerRadius:8).stroke(.black.opacity(0.12)))
            }.frame(height:55).background(Color(rgb:0xF0EFF1))
            Divider()
            if let message = store.errorMessage { Text(message).foregroundStyle(.red).padding() }
            switch store.tab {
            case 1: Inspector(store:store)
            case 2: Preferences(store:store)
            default: Dashboard(store:store)
            }
        }.frame(minWidth:900,minHeight:560).background(Color.white).environment(\.colorScheme,.light)
    }
}

private struct PaperSwitch: ToggleStyle {
    func makeBody(configuration:Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(configuration.isOn ? Color(rgb:0x0B83FF) : Color(rgb:0xC6C7C9))
                .frame(width:51,height:28)
                .overlay(alignment:configuration.isOn ? .trailing:.leading) {
                    Circle().fill(.white).padding(2).shadow(color:.black.opacity(0.16),radius:1,y:1)
                }
        }.buttonStyle(.plain).accessibilityRepresentation { Toggle(isOn:configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
        .accessibilityValue(configuration.isOn ? "开" : "关")
    }
}
