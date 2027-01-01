import SwiftUI
import IOSurface

@MainActor final class Workspace: ObservableObject {
    @Published var library: Library {
        didSet {
            for note in library.notes { panels[note.id]?.surface?.update(note) }
            scheduleSave()
        }
    }
    @Published var hidden = false
    @Published var editing: UUID? {
        didSet {
            guard editing != oldValue else { return }
            if let oldValue { panels[oldValue]?.surface?.setEditing(false) }
            if let editing { panels[editing]?.surface?.setEditing(true) }
        }
    }
    @Published var styling: UUID?
    @Published var search = ""
    @Published var tab = 0 {
        didSet { if oldValue == 0 && tab != 0 { search = "" } }
    }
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
        do {
            try file.write(library)
            if errorMessage != nil { errorMessage = nil }
            return true
        }
        catch {
            errorMessage = "保存失败：" + error.localizedDescription
            return false
        }
    }
    func show(_ page: Int = 0, for id: UUID? = nil) {
        finish()
        styling = id
        tab = page
        if let main, main.contentView == nil {
            let size = main.frame.size
            main.contentView = NSHostingView(rootView:MainView(store:self).ignoresSafeArea())
            main.setContentSize(size)
        }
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
        if NSApp.isActive, main?.isVisible == true { main?.close() }
        raise(id)
        panel.level = .normal
        editing = id
        panel.makeKeyAndOrderFront(nil)
        panel.surface?.focusEditor()
    }
    func finish() {
        guard let id = editing else { return }
        editing = nil
        if let panel = panels[id] {
            panel.makeFirstResponder(nil)
            // Return focus without unmapping the paper, even for a single frame.
            if panel.isKeyWindow { panel.resignKey() }
            panel.level = StickyWindow.restingLevel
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
        panel.contentView = NoteSurface(store:self,note:n)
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
        panel.surface?.refresh()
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
    fileprivate var surface: NoteSurface? { contentView as? NoteSurface }
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .scrollWheel: surface?.activate()
        case .keyDown where isKeyWindow && !(firstResponder is NSTextView):
            // A toolbar click can leave the panel key without a text responder.
            surface?.focusEditor()
        default: break
        }
        super.sendEvent(event)
    }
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
    func windowDidBecomeKey(_ notification: Notification) { surface?.focusEditor() }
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

// Keep the same paper and ink on screen while hover controls come and go.
// Editors and overflowing notes keep a native viewport instead.
private final class NoteSurface: NSView {
    private weak var store: Workspace?
    private var note: Note
    private let hover = NoteHover()
    private var host: StickyHost?
    private var editing = false
    // A fast drag can carry the pointer outside the panel before the next move.
    // Keep AppKit's mouse-down target attached until it receives mouseUp.
    var dragging = false {
        didSet { if !dragging { restIfPossible() } }
    }
    private var scrollable = false
    private var live: Bool { editing || scrollable }
    private var renderedSize: CGSize?

    init(store: Workspace, note: Note) {
        self.store = store
        self.note = note
        super.init(frame:.zero)
        wantsLayer = true
        layer?.contentsFormat = .RGBA8Uint
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        addTrackingArea(NSTrackingArea(rect:.zero, options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited,.mouseMoved],owner:self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        renderedSize = nil
        needsDisplay = true
    }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        guard !bounds.isEmpty else { return }
        guard !live else { layer?.contents = nil; renderedSize = nil; return }
        guard renderedSize != bounds.size || layer?.contents == nil else { return }
        autoreleasepool {
            let content = RestingNote(note:note).frame(width:bounds.width,height:bounds.height)
            let renderer = ImageRenderer(content:content)
            // Cap idle backing stores at 1.5 pixels/point. Editing uses the full display scale.
            renderer.scale = min(window?.backingScaleFactor ?? 2,1.5)
            // Leave the drag and hover bounds intact, but omit clear pixels outside the paper.
            let inset = CGSize(width:10,height:8)
            layer?.contentsScale = renderer.scale
            layer?.contentsGravity = .center
            if let surface = renderSurface(renderer,inset:inset) { layer?.contents = surface }
            else if let image = renderer.cgImage { layer?.contents = image }
            renderedSize = bounds.size
        }
    }

    // Draw into the compositor's BGRA buffer to avoid retaining a second CGImage per panel.
    private func renderSurface(_ renderer: ImageRenderer<some View>, inset: CGSize) -> IOSurface? {
        let scale = renderer.scale
        let w = Int((bounds.width-2*inset.width)*scale), h = Int((bounds.height-2*inset.height)*scale)
        guard w > 0, h > 0 else { return nil }
        let properties: [IOSurfacePropertyKey:Any] = [.width:w,.height:h,.bytesPerElement:4,.pixelFormat:0x42475241]
        guard let surface = IOSurface(properties:properties),
              surface.lock(options:[],seed:nil) == 0 else { return nil }
        defer { surface.unlock(options:[],seed:nil) }
        let format = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let cg = CGContext(data:surface.baseAddress,width:w,height:h,bitsPerComponent:8,
                                 bytesPerRow:surface.bytesPerRow,space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                 bitmapInfo:format) else { return nil }
        cg.scaleBy(x:scale,y:scale)
        cg.translateBy(x:-inset.width,y:-inset.height)
        renderer.render(rasterizationScale:scale) { _, draw in draw(cg) }
        cg.flush()
        return surface
    }

    private func needsScrolling() -> Bool {
        // Measure with the same width and padding as the viewport, including line wraps.
        let round = note.style.shape == .circle
        let size = note.style.shape.size
        let available = size.height - (round ? 106 : 58) - note.curl.topInset - note.curl.bottomInset
        let body = MarkdownBody(note:note) { _ in }
            .padding(.horizontal,6).fixedSize(horizontal:false,vertical:true)
            .environment(\.colorScheme,.light)
        let measurement = ImageRenderer(content:body)
        measurement.proposedSize = ProposedViewSize(width:size.width - (round ? 76 : 28), height:nil)
        var height: CGFloat = 0
        measurement.render { size, _ in height = size.height }
        return height > available
    }
    func update(_ newNote: Note) {
        guard newNote.text != note.text || newNote.style != note.style || newNote.manual != note.manual else { return }
        note = newNote
        // Keep the live TextEditor and its marked text intact while typing.
        if editing {
            if host?.rootView.note.style != note.style { host?.rootView.note = note }
        } else { refresh() }
    }
    func setEditing(_ value: Bool) {
        editing = value
        refresh()
    }
    func focusEditor() {
        guard editing, let window, window.isKeyWindow, let host else { return }
        host.layoutSubtreeIfNeeded()
        if let editor = host.editor, window.firstResponder !== editor {
            window.makeFirstResponder(editor)
        }
    }
    func refresh() {
        renderedSize = nil
        if !editing { scrollable = needsScrolling() }
        if let host {
            var content = host.rootView
            content.note = note
            content.editing = editing
            content.live = live
            host.rootView = content
            host.layoutSubtreeIfNeeded()
        } else if live { activate() }
        needsDisplay = true
        restIfPossible()
    }
    func activate() {
        guard host == nil, let store else { return }
        let view = StickyHost(rootView:DesktopNote(store:store,note:note,editing:editing,live:live,hover:hover))
        view.sizingOptions = []
        view.frame = bounds
        view.autoresizingMask = [.width,.height]
        host = view
        addSubview(view)
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
    }
    private func restIfPossible() {
        guard !live, !hover.inside, !dragging, let host else { return }
        host.removeFromSuperview()
        self.host = nil
    }
    override func mouseEntered(with event:NSEvent) { updatePointer(event) }
    override func mouseMoved(with event:NSEvent) { updatePointer(event) }
    override func mouseExited(with event:NSEvent) {
        hover.inside = false
        NoteCursor.leave(note.id)
        restIfPossible()
    }
    private func updatePointer(_ event:NSEvent) {
        if !hover.inside { hover.inside = true }
        NoteCursor.enter(note.id)
        (window as? StickyWindow)?.noteCursor(at:event.locationInWindow).set()
    }
}

private struct RestingNote: View {
    let note: Note
    var body: some View {
        let round = note.style.shape == .circle
        let center = (round || note.style.shape == .strip) && note.lines.count == 1
        ZStack {
            Paper(style:note.style,curl:note.curl)
            // Match the ScrollView viewport. A fixed-height paragraph must never
            // enlarge the ZStack and move the paper or its fastener offscreen.
            GeometryReader { viewport in
                MarkdownBody(note:note) { _ in }
                    .padding(.horizontal,6).fixedSize(horizontal:false,vertical:true)
                    .frame(width:viewport.size.width,height:viewport.size.height,alignment:center ? .center:.top)
                    .clipped()
            }
                .padding(.horizontal,round ? 38 : 14).padding(.top,round ? 53 : 37 + note.curl.topInset).padding(.bottom,round ? 53 : 21 + note.curl.bottomInset)
        }
        .coordinateSpace(.named(PaperRelief.space))
        .rotationEffect(.degrees(note.style.tilt))
        .padding(.horizontal,30).padding(.vertical,33)
        .environment(\.colorScheme,.light)
    }
}

private final class StickyHost: NSHostingView<DesktopNote> {
    weak var editor: NSTextView?
    override func layout() {
        super.layout()
        editor = nil
        // Switching between Markdown and TextEditor replaces the native scroll view.
        func styleScrollView(in view: NSView) {
            if let scroll = view as? NSScrollView {
                if let text = scroll.documentView as? NSTextView { editor = text }
                PaperScroller.install(in:scroll)
                // Hide only the composited pixels. SwiftUI opacity would also
                // disable first-click handling for checkboxes and links.
                scroll.wantsLayer = true
                scroll.layer?.opacity = rootView.live ? 1 : 0
            } else { view.subviews.forEach(styleScrollView) }
        }
        styleScrollView(in:self)
    }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}

extension StickyWindow {
    func noteCursor(at point: CGPoint) -> NSCursor {
        surface?.activate()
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
            (window as? StickyWindow)?.surface?.dragging = true
        }
        private var offset = CGPoint.zero
        override func mouseDragged(with event: NSEvent) {
            let mouse = NSEvent.mouseLocation
            window?.setFrameOrigin(CGPoint(x:mouse.x-offset.x, y:mouse.y-offset.y))
        }
        override func mouseUp(with event: NSEvent) {
            guard let panel = window as? StickyWindow else { return }
            panel.onDrag?()
            panel.surface?.dragging = false
        }
    }
    func makeNSView(context:Context) -> Grip { Grip() }
    func updateNSView(_ view:Grip,context:Context) {}
}

struct DesktopNote: View {
    let store: Workspace
    var note: Note
    var editing: Bool
    var live: Bool
    var id: UUID { note.id }
    let hover: NoteHover

    var body: some View {
        let n = note
        let round = n.style.shape == .circle
        ZStack {
            // WindowServer hit-tests the backing surface of transparent panels.
            // A SwiftUI contentShape alone leaves holes between the ink strokes.
            let edge = PaperEdge(kind:n.style.shape,curl:n.curl)
            edge.fill(Color.white.opacity(live ? 0.01 : 0)).contentShape(edge)
                .onTapGesture { if !editing { store.edit(id) } }
            if live { Paper(style:n.style,curl:n.curl) }
            if editing {
                TextEditor(text:Binding(get:{store.note(id)?.text ?? ""},set:{ text in store.change(id){ $0.text = text } }))
                    .scrollContentBackground(.hidden).font(.system(size:min(n.style.size,20)))
                    .foregroundStyle(Color(rgb:n.style.ink))
                    .onExitCommand { store.finish() }
                    .padding(.horizontal,round ? 44 : 14).padding(.top,round ? 48 : 34 + n.curl.topInset).padding(.bottom,round ? 48 : 18 + n.curl.bottomInset)
            } else {
                ScrollView {
                    MarkdownBody(note:n, desktop:true) { index in store.change(id) { $0.toggle(index) } }
                        .padding(.horizontal,6)
                }.scrollBounceBehavior(.basedOnSize)
                    .defaultScrollAnchor((round || n.style.shape == .strip) && n.lines.count == 1 ? .center:.top)
                    .contentShape(Rectangle()).onTapGesture { store.edit(id) }
                    .padding(.horizontal,round ? 38 : 14).padding(.top,round ? 53 : 37 + n.curl.topInset).padding(.bottom,round ? 53 : 21 + n.curl.bottomInset)
            }
        }
        .overlay(alignment:.top) {
            PaperToolbar(store:store,note:n,editing:editing,hover:hover)
        }
        .coordinateSpace(.named(PaperRelief.space))
        .rotationEffect(.degrees(editing ? 0 : n.style.tilt))
        .padding(.horizontal,30).padding(.vertical,33)
        .contextMenu { NoteActions(store:store,note:n) }
        .environment(\.colorScheme,.light)
    }
}

// Pointer changes must not refresh TextEditor while the input method has marked text.
private struct PaperToolbar: View {
    let store: Workspace
    let note: Note
    let editing: Bool
    @ObservedObject var hover: NoteHover

    var body: some View {
        let round = note.style.shape == .circle
        let id = note.id
        let curl = note.curl
        let inset = curl.corner == .upper ? 7 + curl.extent(in:note.style.shape.size).width * 0.36 : 7
        ZStack(alignment:.top) {
            Handle().frame(height:41).background(CursorArea(cursor:.openHand)).padding(.top,-17).padding(.horizontal,round ? 53 : 0)
            if hover.inside || editing {
                HStack(spacing:4) {
                    if editing { PaperControl("checkmark", "完成编辑") { store.finish() } }
                    else { PaperControl("plus", "新建便利贴") { store.create() } }
                    Spacer()
                    PaperControl("paintpalette", "便签样式") { store.show(1,for:id) }
                    PaperControl("trash", "移除便签") { store.remove([id]) }
                }
                .padding(.leading,round ? 68 : (curl.left ? inset : 7))
                .padding(.trailing,round ? 68 : (curl.left ? 7 : inset))
                .padding(.top,round ? 21 : 4 + curl.topInset)
            }
        }
    }
}

private struct PaperControl: View {
    let symbol: String
    let title: String
    let action: () -> Void
    @ViewState private var hovered = false

    init(_ symbol: String, _ title: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action:action) {
            Image(systemName:symbol)
                .font(.system(size:13,weight:symbol == "checkmark" ? .bold : .medium))
                .foregroundStyle(hovered && symbol == "trash" ? Color(rgb:0xB23D31) : Color(rgb:0x382C23).opacity(hovered ? 1 : 0.76))
                .frame(width:27,height:27)
                .background(.white.opacity(hovered ? 0.50 : 0),in:Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).background(CursorArea(cursor:.pointingHand))
        .onHover { hovered = $0 }.help(title).accessibilityLabel(title)
    }
}
