import SwiftUI

@MainActor final class Workspace: ObservableObject {
    @Published var library: Library { didSet { scheduleSave() } }
    @Published var hidden = false
    @Published var editing: UUID?
    @Published var styling: UUID?
    @Published var tab = 0
    @Published var deleted: [[Note]] = []
    @Published var errorMessage: String?
    var panels: [UUID: StickyWindow] = [:]
    weak var main: NSWindow?
    let file: LibraryFile
    private var pending: Task<Void, Never>?

    init(file: LibraryFile) throws {
        self.file = file
        let existing = try file.read()
        library = existing ?? Library.examples(in: NSScreen.main!.visibleFrame)
        if existing == nil { try file.write(library) }
    }
    func note(_ id: UUID) -> Note? { library.notes.first { $0.id == id } }
    func change(_ id: UUID, _ update: (inout Note) -> Void) {
        guard let index = library.notes.firstIndex(where: { $0.id == id }) else { return }
        var n = library.notes[index]
        update(&n)
        if n != library.notes[index] {
            n.sample = false
            library.notes[index] = n
        }
    }
    func scheduleSave() {
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.flush()
        }
    }
    @discardableResult func flush() -> Bool {
        pending?.cancel()
        do { try file.write(library); errorMessage = nil; return true }
        catch {
            errorMessage = "保存失败：" + error.localizedDescription
            return false
        }
    }
    func show(_ page: Int = 0, for id: UUID? = nil) {
        finish()
        styling = id
        tab = page
        NSApp.activate(ignoringOtherApps:true)
        main?.makeKeyAndOrderFront(nil)
    }
    func create(at point: CGPoint? = nil) {
        let mouse = point ?? NSEvent.mouseLocation
        let bounds = screen(at: mouse)
        let size = library.defaults.shape.size
        let shift = CGFloat((library.notes.count % 7) - 3)*23
        let start = point.map { CGPoint(x:$0.x-54,y:$0.y-size.height-9) }
            ?? CGPoint(x:bounds.midX-size.width/2+shift,y:bounds.midY-size.height/2-shift)
        let n = Note(style: library.defaults, origin:clamped(start,size:size,in:bounds))
        library.notes.append(n)
        install(n)
        edit(n.id)
    }
    func edit(_ id: UUID) {
        guard let panel = panels[id] else { return }
        if hidden { toggleVisibility() }
        if editing != id { finish() }
        main?.orderOut(nil)
        raise(id)
        panel.level = .normal
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
        editing = id
    }
    func finish() {
        guard let id = editing else { return }
        editing = nil
        panels[id]?.makeFirstResponder(nil)
        panels[id]?.level = StickyWindow.restingLevel
        panels[id]?.orderFront(nil)
        flush()
    }
    func raise(_ id: UUID) {
        guard let i = library.notes.firstIndex(where: { $0.id == id }) else { return }
        if i != library.notes.count-1 {
            var notes = library.notes
            notes.append(notes.remove(at:i))
            library.notes = notes
        }
        panels[id]?.orderFront(nil)
    }
    func remove(_ ids: Set<UUID>) {
        let removed = library.notes.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        if let editing, ids.contains(editing) { finish() }
        if let styling, ids.contains(styling) { self.styling = nil }
        deleted.append(removed)
        for id in ids { panels.removeValue(forKey:id)?.close() }
        library.notes.removeAll { ids.contains($0.id) }
    }
    func undoRemoval() {
        guard let restored = deleted.popLast() else { return }
        library.notes += restored
        restored.forEach(install)
    }
    func toggleVisibility() {
        finish()
        hidden.toggle()
        for n in library.notes {
            if hidden { panels[n.id]?.orderOut(nil) } else { panels[n.id]?.orderFrontRegardless() }
        }
    }
    func screen(at point: CGPoint) -> CGRect {
        (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main!).visibleFrame.insetBy(dx: 4, dy: 4)
    }
    func install(_ n: Note) {
        let panel = StickyWindow()
        panel.contentView = StickyHost(rootView: DesktopNote(store:self, id:n.id))
        panels[n.id] = panel
        let id = n.id
        panel.onBlur = { [weak self] in if self?.editing == id { self?.finish() } }
        panel.onDrag = { [weak self,weak panel] in
            guard let self, let panel else { return }
            self.raise(id)
            let p = clamped(panel.frame.origin, size:panel.frame.size, in:self.screen(at:NSEvent.mouseLocation))
            panel.setFrameOrigin(p)
            self.change(id) { $0.origin = p }
        }
        layout(n.id)
        if !hidden { panel.orderFrontRegardless() }
    }
    func layout(_ id: UUID) {
        guard let n = note(id), let panel = panels[id] else { return }
        let paper = n.style.shape.size
        let size = CGSize(width:paper.width+60, height:paper.height+66)
        let center = CGPoint(x:n.origin.x+size.width/2, y:n.origin.y+size.height/2)
        let p = clamped(n.origin,size:size,in:screen(at:center))
        panel.collectionBehavior = library.shareSpaces ? [.stationary,.ignoresCycle,.canJoinAllSpaces,.canJoinAllApplications] : [.stationary,.ignoresCycle,.canJoinAllApplications]
        panel.setFrame(CGRect(origin:p,size:size),display:true)
    }
    func relayout() { library.notes.forEach { layout($0.id) } }
}

final class StickyWindow: NSWindow, NSWindowDelegate {
    static let restingLevel = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
    var onBlur: (() -> Void)?
    var onDrag: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    init() {
        super.init(contentRect: NSRect(x:0,y:0,width:300,height:320), styleMask:.borderless, backing:.buffered, defer:false)
        delegate = self
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = Self.restingLevel
        title = "DeskPaper 便签"
        acceptsMouseMovedEvents = true
    }
    func windowDidResignKey(_ notification: Notification) { onBlur?() }
}

private final class StickyHost: NSHostingView<DesktopNote> {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}

private struct Handle: NSViewRepresentable {
    class Grip: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
        override func mouseDown(with event:NSEvent) {
            offset = event.locationInWindow
        }
        private var offset = CGPoint.zero
        override func mouseDragged(with event: NSEvent) {
            let mouse = NSEvent.mouseLocation
            window?.setFrameOrigin(CGPoint(x:mouse.x-offset.x, y:mouse.y-offset.y))
        }
        override func mouseUp(with event: NSEvent) {
            (window as? StickyWindow)?.onDrag?()
        }
    }
    func makeNSView(context:Context) -> Grip { Grip() }
    func updateNSView(_ view:Grip,context:Context) {}
}

struct DesktopNote: View {
    @ObservedObject var store: Workspace
    let id: UUID
    @ViewState private var hover = false
    @FocusState private var focused: Bool
    var body: some View {
        if let n = store.note(id) {
            let round = n.style.shape == .circle
            let editing = store.editing == id
            ZStack {
                Paper(style:n.style)
                if editing {
                    TextEditor(text:Binding(get:{store.note(id)?.text ?? ""},set:{ text in store.change(id){ $0.text = text } }))
                        .scrollContentBackground(.hidden).font(.system(size:min(n.style.size,20)))
                        .foregroundStyle(Color(rgb:n.style.ink)).focused($focused)
                        .onAppear { DispatchQueue.main.async { focused = true } }
                        .onExitCommand { store.finish() }
                        .padding(.horizontal,round ? 44 : 14).padding(.top,round ? 48 : 34).padding(.bottom,round ? 48 : 18)
                } else {
                    Color.clear.contentShape(PaperEdge(kind:n.style.shape)).onTapGesture { store.edit(id) }
                    ScrollView {
                        MarkdownBody(note:n) { index in store.change(id) { $0.toggle(index) } }
                    }.scrollBounceBehavior(.basedOnSize)
                        .defaultScrollAnchor((round || n.style.shape == .strip) && n.lines.count == 1 ? .center:.top)
                        .contentShape(Rectangle()).onTapGesture { store.edit(id) }
                        .padding(.horizontal,round ? 44 : 20).padding(.top,round ? 53 : 37).padding(.bottom,round ? 53 : 21)
                }
            }
            .overlay(alignment:.top) {
                Handle().frame(height:34).padding(.top,-10).padding(.horizontal,round ? 53 : 0)
                if hover || editing {
                    HStack(spacing:5) {
                        if editing { control("checkmark", "完成编辑") { store.finish() } }
                        else { control("plus", "新建便利贴") { store.create() } }
                        Spacer()
                        control("paintpalette", "便签样式") { store.show(1,for:id) }
                        control("trash", "移除便签") { store.remove([id]) }
                    }.padding(.horizontal,round ? 52 : 6).padding(.top,round ? 19 : 5)
                }
            }
            .rotationEffect(.degrees(editing ? 0 : n.style.tilt))
            .padding(.horizontal,30).padding(.vertical,33)
            .onHover { hover = $0 }
            .contextMenu { NoteActions(store:store,note:n) }
            .environment(\.colorScheme,.light)
        }
    }
    func control(_ symbol:String, _ title:String, action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:12,weight:.medium)).frame(width:23,height:23)
                .background(.white.opacity(0.68),in:Circle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}
