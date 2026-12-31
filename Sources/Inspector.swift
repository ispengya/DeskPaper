import SwiftUI
import FinderSync

struct Inspector: View {
    @ObservedObject var store: Workspace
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
        let sample = target ?? Note(text:"# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 去花店",style:s)
        let inset:CGFloat = s.shape == .circle ? 45 : 20
        HStack(spacing:0) {
            ZStack {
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
                    }
                }.scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal,inset).padding(.top,max(inset+8,37)).padding(.bottom,inset)
                .frame(width:s.shape.size.width,height:s.shape.size.height)
                .background(Paper(style:s)).environment(\.colorScheme,.light)
            }.overlay(alignment:.topLeading) {
                Text(target == nil ? "实时预览 · 新便签默认样式" : "实时预览 · 当前便签").font(.headline).foregroundStyle(.secondary).padding(24)
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:23) {
                    Text("纸张形状").font(.title3.bold())
                    HStack(spacing:12) {
                        ForEach(SheetShape.allCases,id:\.self) { kind in
                            Button { style.shape.wrappedValue = kind } label: {
                                VStack(spacing:10) {
                                    PaperEdge(kind:kind).fill(Color(rgb:s.tint.hex))
                                        .frame(width:kind == .strip ? 58 : 48,height:kind == .strip ? 31 : 48)
                                        .shadow(color:.black.opacity(0.19),radius:2,y:2)
                                        .frame(width:71,height:69)
                                        .overlay(RoundedRectangle(cornerRadius:10).stroke(s.shape == kind ? Color.accentColor : .clear,lineWidth:2))
                                    Text(kind.rawValue)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                    Text("纸张颜色").font(.title3.bold())
                    HStack(spacing:16) {
                        ForEach(Tint.allCases,id:\.self) { tint in
                            Button { style.tint.wrappedValue = tint } label: {
                                Circle().fill(Color(rgb:tint.hex)).frame(width:39,height:39)
                                    .overlay(Circle().stroke(.black.opacity(0.08)))
                                    .padding(3).overlay(Circle().stroke(s.tint == tint ? Color.accentColor : .clear,lineWidth:2))
                            }.buttonStyle(.plain).help(tint.rawValue).accessibilityLabel(tint.rawValue)
                        }
                    }
                    Divider()
                    HStack {
                        Text("字体").frame(width:85,alignment:.leading)
                        Picker("字体",selection:style.face) {
                            ForEach(Typeface.allCases,id:\.self) { f in Text(f.rawValue).tag(f) }
                        }.labelsHidden()
                    }
                    HStack {
                        Text("字号").frame(width:85,alignment:.leading)
                        Slider(value:style.size,in:13...32,step:1)
                        Text("\(Int(s.size)) pt").monospacedDigit().frame(width:50)
                    }
                    HStack {
                        Text("文字颜色").frame(width:85,alignment:.leading)
                        ColorPicker("文字颜色",selection:Binding(get: {Color(rgb:s.ink)}, set:{ color in
                            guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                            style.ink.wrappedValue = Int(c.redComponent*255)*65536 + Int(c.greenComponent*255)*256 + Int(c.blueComponent*255)
                        }),supportsOpacity:false).labelsHidden()
                    }
                    Divider()
                    Toggle("顶部胶带",isOn:style.tape)
                    Toggle("纸张投影",isOn:style.shadow)
                    HStack {
                        Button("恢复初始样式") { style.wrappedValue = PaperStyle() }
                        Spacer()
                        if target != nil { Button("设为默认样式") { store.library.defaults = s } }
                    }
                }.toggleStyle(.switch).padding(32)
            }.frame(width:428).background(.background)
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
    var body: some View {
        VStack(spacing:0) {
            ZStack {
                HStack(spacing:10) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:34,height:34)
                    Text("DeskPaper").font(.system(size:18,weight:.semibold))
                    Spacer()
                    Button { store.show(2) } label: { Image(systemName:"gearshape").font(.title3) }.buttonStyle(.plain).help("设置")
                    Button {
                        if store.tab == 1, store.styling != nil { store.show() } else { store.create() }
                    } label: {
                        if store.tab == 1, store.styling != nil { Text("完成").frame(minWidth:79) }
                        else { Label(store.tab == 1 ? "贴到桌面" : "新建便签",systemImage:"plus") }
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }
                Picker("页面",selection:Binding(get:{store.tab},set:{store.show($0)})) {
                    Text("总览").tag(0)
                    Text("样式").tag(1)
                    if store.tab == 2 { Text("设置").tag(2) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:store.tab == 2 ? 264 : 195).controlSize(.large)
            }.padding(.horizontal,24).frame(height:62).background(.bar)
            Divider()
            if let message = store.errorMessage { Text(message).foregroundStyle(.red).padding() }
            switch store.tab {
            case 1: Inspector(store:store)
            case 2: Preferences(store:store)
            default: Dashboard(store:store)
            }
        }.frame(minWidth:900,minHeight:560).background(Color(nsColor:.windowBackgroundColor))
    }
}
