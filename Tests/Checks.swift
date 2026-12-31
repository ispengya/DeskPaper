import SwiftUI

@main struct Checks {
    @MainActor static func main() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:tmp) }
        let file = LibraryFile(url:tmp.appendingPathComponent("test.json"))
        var note = Note(text:"# 测试 🎨\r\n\r\n  * [X] 第一项\r\n- [ ] 花店 **玫瑰**\r\n- 普通列表\r\n1. 有序列表")
        precondition(note.lane == .active && note.progress == (1,2))
        note.toggle(3)
        precondition(note.lane == .done && note.text.contains("\r\n- [x] 花店 **玫瑰**\r\n"))
        note.toggle(2)
        note.toggle(3)
        precondition(note.lane == .todo && note.lines[0].heading == 1 && note.lines.last?.bullet == "1.")
        note.toggle(7)
        note.toggle(0)
        note.text = "纯文本 [x]"
        note.manual = .memo
        precondition(note.lane == .memo)
        print("PASS Markdown, Unicode, CRLF, lanes")
        _ = NSApplication.shared
        let store = try Workspace(file:file)
        let original = store.library
        precondition(original.notes.count == 7)
        let id = original.notes[0].id
        store.library.notes.forEach(store.install)
        let main = NSWindow(contentRect:NSRect(x:0,y:0,width:1130,height:671),styleMask:[.titled,.closable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        NSApp.applicationIconImage = NSImage(contentsOfFile:"design/icon/DeskPaper-D-Joined.icns")
        main.titlebarAppearsTransparent = true
        main.titleVisibility = .hidden
        main.contentView = NSHostingView(rootView:MainView(store:store).ignoresSafeArea())
        main.setContentSize(CGSize(width:1130,height:671))
        store.main = main
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.25)) }
        func render(_ window:NSWindow, _ name:String) throws {
            wait()
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
        }
        store.show()
        try render(main,"board")
        store.show(1)
        try render(main,"styles")
        try render(store.panels[id]!,"sticky")
        for (i, shape) in SheetShape.allCases.enumerated() {
            store.library.defaults.shape = shape
            store.library.defaults.tint = Tint.allCases[i]
            try render(main,"shape-"+String(i))
        }
        store.library.defaults = original.defaults
        store.change(id) { $0.toggle(2); $0.toggle(3) }
        precondition(store.note(id)?.lane == .done && store.note(id)?.origin == original.notes[0].origin)
        let moving = store.panels[id]!
        let destination = CGPoint(x:220,y:325)
        moving.setFrameOrigin(destination)
        moving.onDrag?()
        precondition(store.note(id)?.origin == moving.frame.origin)
        precondition(store.library.notes.last?.id == id && store.library.notes.first?.origin == original.notes[1].origin)
        print("PASS drag completion, independent positions and stacking")
        store.remove([id])
        precondition(store.note(id) == nil && store.panels.count == 6)
        store.undoRemoval()
        precondition(store.note(id)?.lane == .done && store.panels.count == 7)
        store.toggleVisibility()
        precondition(store.panels.values.allSatisfy { !$0.isVisible })
        store.create(at:CGPoint(x:270,y:560))
        wait()
        let fresh = store.editing!
        let window = store.panels[fresh]!
        precondition(window.firstResponder is NSTextView)
        precondition(window.level == .normal && !store.hidden && store.library.notes.count == 8)
        store.change(fresh) { $0.text = "# 便签\n- [ ] 验证"; $0.style.tint = .peach }
        store.finish()
        precondition(window.level == StickyWindow.restingLevel)
        let restored = try file.read()
        precondition(restored == store.library)
        let restarted = try Workspace(file:file)
        precondition(restarted.library == store.library)
        print("PASS create, toggle, remove, restore, windows, disk roundtrip")
        try Data("invalid".utf8).write(to:file.url)
        do { _ = try Workspace(file:file); fatalError("Bad file overwritten") } catch is DecodingError {}
        let unchanged = try String(contentsOf:file.url,encoding:.utf8)
        precondition(unchanged == "invalid")
        print("PASS corrupt file preserved")
    }
}
