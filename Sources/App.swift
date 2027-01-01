import SwiftUI

@main @MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    var workspace: Workspace!
    var main: NSWindow!
    var status: NSStatusItem!
    var requests: [CGPoint] = []
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let directory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DeskPaper")
        let file = LibraryFile(url:directory.appendingPathComponent("notes.json"))
        do { workspace = try Workspace(file:file) }
        catch {
            let alert = NSAlert(error:error)
            alert.messageText = "无法读取便签，已保留原文件"
            alert.informativeText = file.url.path + "\n" + error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        installMenus()
        let frame = NSScreen.main!.visibleFrame
        let rect = NSRect(x:0,y:0,width:min(1150,frame.width-60),height:min(671,frame.height-55))
        main = NSWindow(contentRect:rect,styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        main.title = "DeskPaper"
        main.collectionBehavior = [.primary]
        main.titleVisibility = .hidden
        main.titlebarAppearsTransparent = true
        main.isReleasedWhenClosed = false
        main.isMovableByWindowBackground = true
        main.delegate = self
        main.contentView = nil
        main.setContentSize(rect.size)
        main.center()
        main.setFrameAutosaveName("DeskPaperWorkspace")
        workspace.main = main
        workspace.library.notes.forEach(workspace.install)
        if requests.isEmpty {
            if workspace.library.openBoard || workspace.library.notes.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.workspace.editing == nil else { return }
                    self.workspace.show()
                }
            }
        } else { for p in requests { workspace.create(at:p) }; requests.removeAll() }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "deskpaper" && url.host == "new" {
            let items = URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems ?? []
            func number(_ key:String) -> CGFloat? {
                guard let raw = items.first(where:{$0.name == key})?.value,let x = Double(raw),x.isFinite,abs(x)<100000 else { return nil }
                return x
            }
            var point = NSEvent.mouseLocation
            if let x = number("x"), let y = number("y") { point = CGPoint(x:x,y:y) }
            if let workspace { workspace.create(at:point) } else { requests.append(point) }
        }
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) { workspace?.relayout() }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        workspace?.show()
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let workspace, !workspace.flush() {
            let alert = NSAlert()
            alert.messageText = "便签尚未保存"
            alert.informativeText = workspace.errorMessage ?? ""
            alert.addButton(withTitle:"取消退出")
            alert.addButton(withTitle:"放弃修改并退出")
            return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
        }
        return .terminateNow
    }
    @objc func newNote() { workspace.create() }
    @objc func board() { workspace.show() }
    @objc func styles() { workspace.show(1) }
    @objc func preferences() { workspace.show(2) }
    @objc func visibility() { workspace.toggleVisibility() }
    @objc func restore() { workspace.undoRemoval() }
    func windowWillClose(_ notification: Notification) {
        main.contentView = nil
        // Return unused layout allocations once AppKit finishes closing the board.
        DispatchQueue.main.async { malloc_zone_pressure_relief(nil,0) }
    }
    @objc func closeWindow() {
        if workspace.editing != nil { workspace.finish() } else { main.close() }
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        for item in menu.items {
            if item.action == #selector(visibility) { item.title = workspace.hidden ? "显示所有便签" : "隐藏所有便签" }
            if item.action == #selector(restore) { item.isEnabled = !workspace.deleted.isEmpty }
        }
    }
    func installMenus() {
        let top = NSMenu()
        func submenu(_ name:String) -> NSMenu {
            let menu = NSMenu(title:name)
            top.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu = menu
            return menu
        }
        func add(_ menu:NSMenu,_ name:String,_ action:Selector,_ key:String = "",icon:String? = nil) {
            let item = menu.addItem(withTitle:name,action:action,keyEquivalent:key)
            item.target = self
            if let icon { item.image = NSImage(systemSymbolName:icon,accessibilityDescription:nil) }
        }
        let app = submenu("DeskPaper")
        app.addItem(withTitle:"关于 DeskPaper",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        add(app,"设置…",#selector(preferences),",")
        app.addItem(.separator())
        app.addItem(withTitle:"隐藏 DeskPaper",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出 DeskPaper",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let file = submenu("文件")
        add(file,"新建便利贴",#selector(newNote),"n")
        add(file,"关闭窗口",#selector(closeWindow),"w")
        let edit = submenu("编辑")
        for (title,action,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:title,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        let windows = submenu("窗口")
        add(windows,"打开总览",#selector(board),"1")
        add(windows,"便签样式…",#selector(styles),"2")
        windows.delegate = self
        windows.autoenablesItems = false
        add(windows,"隐藏所有便签",#selector(visibility))
        add(windows,"撤销移除便签",#selector(restore))
        NSApp.mainMenu = top
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = Self.monogram()
        status.button?.toolTip = "DeskPaper"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        add(menu,"新建便利贴",#selector(newNote),icon:"plus")
        add(menu,"打开总览",#selector(board),icon:"rectangle.split.3x1")
        add(menu,"便签样式…",#selector(styles),icon:"paintpalette")
        menu.addItem(.separator())
        add(menu,"隐藏所有便签",#selector(visibility),icon:"square.stack")
        add(menu,"撤销移除便签",#selector(restore),icon:"arrow.uturn.backward")
        menu.addItem(.separator())
        add(menu,"设置…",#selector(preferences),icon:"gearshape")
        menu.addItem(withTitle:"退出 DeskPaper",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"")
        status.menu = menu
    }
    static func monogram() -> NSImage {
        let logo = NSImage(size:NSSize(width:20,height:19), flipped:true) { _ in
            let p = NSBezierPath()
            p.move(to:.init(x:4,y:4)); p.curve(to:.init(x:5,y:16.6),controlPoint1:.init(x:19,y:-4),controlPoint2:.init(x:26,y:14))
            p.line(to:.init(x:8.5,y:3.1))
            p.move(to:.init(x:1.5,y:11)); p.line(to:.init(x:5,y:16)); p.line(to:.init(x:13,y:8))
            p.lineWidth = 2.1
            p.lineCapStyle = .round
            p.lineJoinStyle = .round
            NSColor.black.setStroke()
            p.stroke()
            return true
        }
        logo.isTemplate = true
        return logo
    }
}
