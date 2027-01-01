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
        if NSApp.isActive { main?.orderOut(nil) }
        raise(id)
        panel.level = .normal
        editing = id
        panel.makeKeyAndOrderFront(nil)
    }
    func finish() {
        guard let id = editing else { return }
        editing = nil
        if let panel = panels[id] {
            panel.makeFirstResponder(nil)
            // Esc and Done must also return keyboard focus to the active app.
            if panel.isKeyWindow { panel.orderOut(nil) }
            panel.level = StickyWindow.restingLevel
            panel.orderFrontRegardless()
        }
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
        for id in ids {
            NoteCursor.leave(id)
            panels.removeValue(forKey:id)?.close()
        }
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
            if hidden {
                NoteCursor.leave(n.id)
                panels[n.id]?.orderOut(nil)
            } else { panels[n.id]?.orderFrontRegardless() }
        }
    }
    func screen(at point: CGPoint) -> CGRect {
        (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main!).visibleFrame.insetBy(dx: 4, dy: 4)
    }
    func install(_ n: Note) {
        let panel = StickyWindow()
        let hover = NoteHover()
        panel.contentView = StickyHost(rootView: DesktopNote(store:self, id:n.id, hover:hover))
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

final class StickyWindow: NSPanel, NSWindowDelegate {
    static let restingLevel = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
    fileprivate let cursorAreas = NSHashTable<CursorArea.Region>.weakObjects()
    var onBlur: (() -> Void)?
    var onDrag: (() -> Void)?
    override var canBecomeKey: Bool { level == .normal }
    override var canBecomeMain: Bool { false }
    init() {
        // Take keyboard focus for editing without switching Stage Manager sets.
        super.init(contentRect: NSRect(x:0,y:0,width:300,height:320), styleMask:[.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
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

final class NoteHover: ObservableObject {
    @Published var inside = false
}

// Only change the ink. AppKit retains the full hit area, dragging and overlay fades.
final class PaperScroller: NSScroller {
    private var hoverArea: NSTrackingArea?
    private var hovered = false { didSet { needsDisplay = true } }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect:.zero, options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited], owner:self)
        addTrackingArea(area)
        hoverArea = area
    }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with:event); hovered = true }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with:event); hovered = false }

    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    override func drawKnob() {
        let knob = rect(for: .knob)
        guard knob.height > 4 else { return }
        let mark = NSRect(x:knob.midX-1, y:knob.minY+2, width:2, height:knob.height-4)
        NSColor(srgbRed:0.21, green:0.17, blue:0.13, alpha:hovered ? 0.32 : 0.17).setFill()
        NSBezierPath(roundedRect:mark, xRadius:1, yRadius:1).fill()
    }

    static func install(in scroll: NSScrollView) {
        guard let original = scroll.verticalScroller, !(original is PaperScroller) else { return }
        let scroller = PaperScroller(frame:original.frame)
        scroller.controlSize = original.controlSize
        scroll.verticalScroller = scroller
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}

// Track the panel even when SwiftUI suppresses hover events in an inactive app.
private final class StickyHost: NSHostingView<DesktopNote> {
    private var tracking: NSTrackingArea?
    override func layout() {
        super.layout()
        // Switching between Markdown and TextEditor replaces the native scroll view.
        func styleScrollView(in view: NSView) {
            if let scroll = view as? NSScrollView { PaperScroller.install(in:scroll) }
            else { view.subviews.forEach(styleScrollView) }
        }
        styleScrollView(in:self)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard tracking == nil else { return }
        let area = NSTrackingArea(rect:.zero, options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited,.mouseMoved], owner:self)
        tracking = area
        addTrackingArea(area)
    }
    override func mouseEntered(with event:NSEvent) { updatePointer(event) }
    override func mouseMoved(with event:NSEvent) { updatePointer(event) }
    override func mouseExited(with event:NSEvent) {
        rootView.hover.inside = false
        NoteCursor.leave(rootView.id)
    }
    private func updatePointer(_ event:NSEvent) {
        let note = rootView
        if !note.hover.inside { note.hover.inside = true }
        NoteCursor.enter(note.id)
        (window as? StickyWindow)?.noteCursor(at:event.locationInWindow).set()
    }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}

extension StickyWindow {
    func noteCursor(at point: CGPoint) -> NSCursor {
        var cursor = NSCursor.iBeam
        for area in cursorAreas.allObjects where area.window === self && !area.isHiddenOrHasHiddenAncestor {
            let local = area.convert(point, from:nil)
            guard area.bounds.contains(local), area.visibleRect.contains(local) else { continue }
            // Toolbar buttons overlap the drag handle.
            if area.cursor == .pointingHand { return .pointingHand }
            cursor = area.cursor
        }
        return cursor
    }
}

// AppKit alone only updates the app-local cursor on inactive panels. This optional
// WindowServer property lets our connection set the system cursor without focus.
@MainActor private enum NoteCursor {
    private typealias ConnectionID = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFBoolean) -> Int32
    private static let allowBackground: ((Bool) -> Void)? = {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        defer { dlclose(handle) }
        guard let connection = dlsym(handle, "CGSMainConnectionID"),
              let property = dlsym(handle, "CGSSetConnectionProperty") else { return nil }
        let id = unsafeBitCast(connection, to: ConnectionID.self)()
        let set = unsafeBitCast(property, to: SetProperty.self)
        return { enabled in
            _ = set(id, id, "SetsCursorInBackground" as CFString, enabled ? kCFBooleanTrue : kCFBooleanFalse)
        }
    }()
    private static var owner: UUID?

    static func enter(_ id: UUID) {
        if owner == nil { allowBackground?(true) }
        owner = id
    }

    static func leave(_ id: UUID) {
        guard owner == id else { return }
        owner = nil
        NSCursor.arrow.set()
        allowBackground?(false)
    }
}

// Use the rendered control bounds, including paper rotation and scrolling.
struct CursorArea: NSViewRepresentable {
    let cursor: NSCursor
    final class Region: NSView {
        var cursor = NSCursor.pointingHand
        override func hitTest(_ point:NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            (window as? StickyWindow)?.cursorAreas.add(self)
        }
    }
    func makeNSView(context:Context) -> Region { Region() }
    func updateNSView(_ view:Region,context:Context) { view.cursor = cursor }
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
    @ObservedObject var hover: NoteHover
    @FocusState private var focused: Bool

    var body: some View {
        if let n = store.note(id) {
            let round = n.style.shape == .circle
            let editing = store.editing == id
            ZStack {
                // WindowServer hit-tests the backing surface of transparent panels.
                // A SwiftUI contentShape alone leaves holes between the ink strokes.
                PaperEdge(kind:n.style.shape,curl:n.curl).fill(Color.white.opacity(0.01))
                    .onTapGesture { if !editing { store.edit(id) } }
                Paper(style:n.style,curl:n.curl)
                if editing {
                    TextEditor(text:Binding(get:{store.note(id)?.text ?? ""},set:{ text in store.change(id){ $0.text = text } }))
                        .scrollContentBackground(.hidden).font(.system(size:min(n.style.size,20)))
                        .foregroundStyle(Color(rgb:n.style.ink)).focused($focused)
                        .onAppear { DispatchQueue.main.async { if store.editing == id { focused = true } } }
                        .onExitCommand { store.finish() }
                        .padding(.horizontal,round ? 44 : 14).padding(.top,round ? 48 : 34).padding(.bottom,round ? 48 : 18)
                } else {
                    ScrollView {
                        MarkdownBody(note:n, desktop:true) { index in store.change(id) { $0.toggle(index) } }
                            .padding(.horizontal,6)
                    }.scrollBounceBehavior(.basedOnSize)
                        .defaultScrollAnchor((round || n.style.shape == .strip) && n.lines.count == 1 ? .center:.top)
                        .contentShape(Rectangle()).onTapGesture { store.edit(id) }
                        .padding(.horizontal,round ? 38 : 14).padding(.top,round ? 53 : 37).padding(.bottom,round ? 53 : 21)
                }
            }
            .overlay(alignment:.top) {
                Handle().frame(height:41).background(CursorArea(cursor:.openHand)).padding(.top,-17).padding(.horizontal,round ? 53 : 0)
                if hover.inside || editing {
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
            .contextMenu { NoteActions(store:store,note:n) }
            .environment(\.colorScheme,.light)
        }
    }
    func control(_ symbol:String, _ title:String, action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:12,weight:.medium)).frame(width:23,height:23)
                .background(.white.opacity(0.68),in:Circle())
        }.buttonStyle(.plain).background(CursorArea(cursor:.pointingHand)).help(title).accessibilityLabel(title)
    }
}
