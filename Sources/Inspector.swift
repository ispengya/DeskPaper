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
                store.layout(id)
            } else { store.library.defaults = value }
        })
    }
    var body: some View {
        HStack(spacing:0) {
            preview
            Divider()
            GeometryReader { area in
                ScrollView {
                    VStack(alignment:.leading,spacing:13) {
                        paperOptions
                        Divider()
                        textOptions
                        Divider()
                        decorations
                        Spacer(minLength:0)
                        HStack {
                            Button("恢复初始样式") { style.wrappedValue = PaperStyle() }
                            Spacer()
                            if let target {
                                Button("设为默认样式") { store.library.defaults = target.style }
                            }
                        }.controlSize(.small)
                    }
                    .font(.system(size:13))
                    .padding(.horizontal,22).padding(.vertical,19)
                    .frame(minHeight:area.size.height,alignment:.top)
                }.scrollBounceBehavior(.basedOnSize)
            }.frame(width:356).background(.white)
        }
    }

    private var preview: some View {
        let s = style.wrappedValue
        let example = s.shape == .strip ? "下班记得取快递！" : (s.shape == .circle ? "喝水！" : exampleText)
        let sample = target ?? Note(text:example,style:s)
        let curl = target?.curl ?? PaperCurl(corner:s.shape == .circle ? nil : .lower)
        let round = s.shape == .circle
        let size = s.shape.size
        return GeometryReader { area in
            let scale = min(area.size.width * 0.72 / size.width, area.size.height * 0.67 / size.height, 1.65)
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
                .defaultScrollAnchor((round || s.shape == .strip) && sample.lines.count == 1 ? .center : .top)
                .padding(.horizontal,round ? 38 : 14)
                .padding(.top,round ? 53 : 37 + curl.topInset)
                .padding(.bottom,round ? 53 : 21 + curl.bottomInset)
                .frame(width:size.width,height:size.height)
                .background(Paper(style:s,curl:curl))
                .coordinateSpace(.named(PaperRelief.space))
                .scaleEffect(scale).rotationEffect(.degrees(s.tilt)).offset(y:6)
            }.overlay(alignment:.topLeading) {
                Label(target == nil ? "新便签默认样式" : "当前便签样式",systemImage:"eye")
                    .font(.system(size:13,weight:.medium)).foregroundStyle(.secondary).padding(22)
            }
        }
    }

    @ViewBuilder private var paperOptions: some View {
        let s = style.wrappedValue
        VStack(alignment:.leading,spacing:9) {
            Text("纸张形状").font(Chrome.heading)
            HStack(spacing:6) {
                ForEach(SheetShape.allCases,id:\.self) { kind in
                    let small = PaperStyle(shape:kind,tint:s.tint,fastener:.none,shadow:false)
                    Button { style.shape.wrappedValue = kind } label: {
                        Paper(style:small,compact:true)
                            .frame(width:kind == .strip ? 49 : 36,height:kind == .strip ? 22 : 36)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.shape == kind))
                }
            }
        }
        VStack(alignment:.leading,spacing:11) {
            Text("纸张颜色").font(Chrome.heading)
            HStack(spacing:0) {
                ForEach(Tint.allCases,id:\.self) { tint in
                    let active = s.tint == tint
                    Button { style.tint.wrappedValue = tint } label: {
                        Image(nsImage:Stationery.sheet(tint)).resizable().scaledToFill().scaleEffect(1.3)
                            .frame(width:31,height:31).clipShape(Circle())
                            .overlay(Circle().stroke(.black.opacity(0.09),lineWidth:0.6))
                            .padding(3).overlay(Circle().stroke(active ? Chrome.selection : .clear,lineWidth:1.5))
                            .overlay {
                                if active { Image(systemName:"checkmark").font(.system(size:12,weight:.semibold)) }
                            }
                            .frame(maxWidth:.infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(tint.rawValue).accessibilityLabel(tint.rawValue)
                        .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
        VStack(alignment:.leading,spacing:8) {
            Text("固定方式").font(Chrome.heading)
            HStack(spacing:6) {
                ForEach(Fastener.allCases,id:\.self) { kind in
                    Button { style.fastener.wrappedValue = kind } label: {
                        PaperTexture(tint:s.tint).clipShape(RoundedRectangle(cornerRadius:2))
                            .frame(width:44,height:23)
                            .overlay(alignment:.top) { PaperFastener(kind:kind,compact:true,thumbnail:true) }
                            .offset(y:4)
                    }.buttonStyle(SampleButton(title:kind.rawValue,selected:s.fastener == kind))
                }
            }
        }
    }

    private func row(_ label:String,@ViewBuilder content:() -> some View) -> some View {
        HStack(spacing:8) {
            Text(label).frame(width:68,alignment:.leading)
            content()
        }.frame(height:25)
    }

    private var textOptions: some View {
        VStack(alignment:.leading,spacing:9) {
            Text("文字").font(Chrome.heading)
            row("字体") {
                StyleMenu(label:"字体",selection:style.face,options:Typeface.allCases,
                          title:{ $0 == .pen ? "手写体 · 翩翩体" : $0.rawValue },sample:{ $0.sampleFont })
            }
            row("字号") { FontSizeControl(size:style.size) }
            row("文字颜色") { InkPalette(ink:style.ink) }
        }
    }

    private var decorations: some View {
        VStack(alignment:.leading,spacing:9) {
            Text("装饰").font(Chrome.heading)
            row("手绘图案") {
                StyleMenu(label:"手绘图案",selection:style.sketch,options:[nil] + Sketch.allCases.map(Optional.some),
                          title:{ $0?.rawValue ?? "无" })
            }
            HStack {
                Toggle("纸张投影",isOn:style.shadow).frame(width:143,alignment:.leading)
                Toggle("横线纸",isOn:Binding(get:{ style.ruled.wrappedValue == true },set:{ style.ruled.wrappedValue = $0 }))
            }.toggleStyle(.checkbox).frame(height:23)
        }
    }
}

private struct SampleButton: ButtonStyle {
    let title: String
    let selected: Bool
    @ViewState private var hovered = false
    func makeBody(configuration:Configuration) -> some View {
        let tile = RoundedRectangle(cornerRadius:9)
        VStack(spacing:4) {
            configuration.label.frame(width:64,height:50)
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

// Use the menu's real fonts only while tracking. The closed control keeps its system label.
private struct StyleMenu<Value:Equatable>: NSViewRepresentable {
    let label: String
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String
    var sample: ((Value) -> NSFont)? = nil

    final class Coordinator: NSObject, NSMenuDelegate {
        var parent: StyleMenu
        init(_ parent:StyleMenu) { self.parent = parent }
        @objc func choose(_ sender:NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            if parent.options.indices.contains(index) { parent.selection = parent.options[index] }
        }
        func menuWillOpen(_ menu:NSMenu) {
            guard let sample = parent.sample else { return }
            let paragraph = NSMutableParagraphStyle()
            paragraph.tabStops = [NSTextTab(textAlignment:.left,location:105)]
            for (item, value) in zip(menu.items,parent.options) {
                let text = NSMutableAttributedString(string:parent.title(value) + "\t",attributes:[
                    .font:NSFont.systemFont(ofSize:13),.paragraphStyle:paragraph
                ])
                text.append(NSAttributedString(string:"周五 18:30 去花店",attributes:[.font:sample(value)]))
                item.attributedTitle = text
            }
        }
        func menuDidClose(_ menu:NSMenu) {
            guard parent.sample != nil else { return }
            for (item, value) in zip(menu.items,parent.options) {
                item.attributedTitle = nil
                item.title = parent.title(value)
            }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSPopUpButton {
        let popup = NSPopUpButton(frame:.zero,pullsDown:false)
        popup.setAccessibilityLabel(label)
        popup.addItems(withTitles:options.map(title))
        popup.setContentHuggingPriority(.defaultLow,for:.horizontal)
        // The wider font samples must not change the inspector's layout while tracking.
        popup.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        popup.target = context.coordinator
        popup.action = #selector(Coordinator.choose(_:))
        popup.menu?.delegate = context.coordinator
        return popup
    }
    func updateNSView(_ popup:NSPopUpButton,context:Context) {
        context.coordinator.parent = self
        if let index = options.firstIndex(of:selection), popup.indexOfSelectedItem != index {
            popup.selectItem(at:index)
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
    @ObservedObject var store: Workspace
    private var editingStyle: Bool { store.tab == 1 && store.styling != nil }
    private var toolbar: some View {
        ZStack {
            HStack(spacing:10) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:25,height:25)
                Text("DeskPaper").font(.system(size:15,weight:.semibold))
                Spacer()
                Button { store.show(2) } label: {
                    Image(systemName:"gearshape").font(.system(size:16)).foregroundStyle(.secondary)
                        .frame(width:28,height:28).contentShape(Rectangle())
                }.buttonStyle(.plain).help("设置").accessibilityLabel("设置")
                Button {
                    if editingStyle { store.show() } else { store.create() }
                } label: {
                    Group {
                        if editingStyle { Text("完成").frame(minWidth:64) }
                        else { Label(store.tab == 1 ? "贴到桌面" : "新建便签",systemImage:"plus") }
                    }.padding(.horizontal,4)
                }.buttonStyle(.borderedProminent).controlSize(.large).font(.system(size:13,weight:.medium))
            }.padding(.leading,90).padding(.trailing,17)
            Picker("页面",selection:Binding(get:{store.tab},set:{store.show($0)})) {
                Text("总览").tag(0)
                Text("样式").tag(1)
                if store.tab == 2 { Text("设置").tag(2) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large).frame(width:store.tab == 2 ? 240 : 162)
        }.frame(height:50).background(Chrome.toolbar)
    }
    var body: some View {
        VStack(spacing:0) {
            toolbar
            Divider()
            if let message = store.errorMessage { Text(message).foregroundStyle(.red).padding() }
            switch store.tab {
            case 1: Inspector(store:store).id(store.styling)
            case 2: Preferences(store:store)
            default: Dashboard(store:store)
            }
        }.frame(minWidth:900,minHeight:560).background(Color.white)
            .tint(Chrome.accent).accentColor(Chrome.accent).environment(\.colorScheme,.light)
    }
}
