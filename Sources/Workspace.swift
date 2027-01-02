import SwiftUI
import IOSurface
import Compression

@MainActor final class Workspace: ObservableObject {
    @Published var library: Library {
        didSet {
            let previous = Dictionary(oldValue.notes.map { ($0.id,$0) }, uniquingKeysWith:{ first,_ in first })
            for note in library.notes {
                guard let panel = panels[note.id], let old = previous[note.id], old != note else { continue }
                if old.origin != note.origin || old.style.shape != note.style.shape || old.style.paperScale != note.style.paperScale {
                    layout(note.id)
                } else {
                    panel.surface?.update(displayNote(note,in:bounds(for:note)))
                }
            }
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
    @Published var settingsVisible = false
    @Published var deleted: [[Note]] = []
    @Published var errorMessage: String?
    var panels: [UUID: StickyWindow] = [:]
    weak var main: NSWindow?
    let updates = UpdateChecker()
    let file: LibraryFile
    private var pending: Task<Void, Never>?

    init(file: LibraryFile) throws {
        self.file = file
        let existing = try file.read()
        library = existing ?? Library()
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
    func releasePreviewCaches() {
        // Desktop surfaces own their rendered pixels. Keep only the source art
        // that will be needed again by notes still on the desktop.
        Stationery.retainSheets(for:Set(library.notes.map { $0.style.tint }).union([.cream]))
        InkSketch.retainImages(for:Set(library.notes.compactMap { $0.style.sketch }))
        ShadowCache.clear()
    }
    func show(for id: UUID? = nil) {
        styling = id
        settingsVisible = false
        showWindow()
    }
    func showSettings() {
        if main?.isVisible != true { styling = nil }
        settingsVisible = true
        showWindow()
    }
    private func showWindow() {
        finish()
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
        let size = library.defaults.fitted(to:bounds.size).panelSize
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
        panel.contentView = NoteSurface(store:self,note:displayNote(n,in:bounds(for:n)))
        panels[n.id] = panel
        let id = n.id
        panel.onBlur = { [weak self] in if self?.editing == id { self?.finish() } }
        panel.onAutomaticSize = { [weak self] in self?.change(id) { $0.style.paperScale = nil } }
        panel.onResize = { [weak self] frame,corner,delta,area in
            self?.resize(id,from:frame,corner:corner,delta:delta,in:area)
        }
        panel.onDrag = { [weak self,weak panel] in
            guard let self, let panel else { return }
            guard let note = self.note(id) else { return }
            let area = self.screen(at:NSEvent.mouseLocation)
            let size = note.style.fitted(to:area.size).panelSize
            let p = clamped(panel.frame.origin,size:size,in:area)
            self.raise(id)
            panel.setFrameOrigin(p)
            self.change(id) { $0.origin = p }
        }
        layout(n.id)
        panel.surface?.refresh()
        if !hidden { panel.orderFrontRegardless() }
    }
    func bounds(for note: Note) -> CGRect {
        // A saved origin stays on its own screen even if the requested paper grows across a seam.
        if NSScreen.screens.contains(where:{ $0.frame.contains(note.origin) }) { return screen(at:note.origin) }
        let size = note.style.panelSize
        return screen(at:CGPoint(x:note.origin.x+size.width/2,y:note.origin.y+size.height/2))
    }
    func displayNote(_ note:Note, in area:CGRect) -> Note {
        var copy = note
        copy.style = note.style.fitted(to:area.size)
        return copy
    }
    func layout(_ id: UUID) {
        guard let n = note(id), let panel = panels[id] else { return }
        let area = bounds(for:n)
        let display = displayNote(n,in:area)
        let size = display.style.panelSize
        let p = clamped(n.origin,size:size,in:area)
        panel.collectionBehavior = library.shareSpaces ? [.stationary,.ignoresCycle,.canJoinAllSpaces,.canJoinAllApplications] : [.stationary,.ignoresCycle,.canJoinAllApplications]
        let frame = CGRect(origin:p,size:size)
        if panel.frame != frame { panel.setFrame(frame,display:false) }
        panel.surface?.update(display)
    }
    func restoreSize(_ id:UUID) {
        change(id) { note in note.style.paperScale = library.defaults.paperScale?.constrained(for:note.style.shape) }
    }
    func resize(_ id:UUID, from frame:CGRect, corner:ResizeCorner, delta:CGSize, in area:CGRect) {
        guard let n = note(id) else { return }
        let result = corner.resized(frame,shape:n.style.shape,delta:delta,in:area)
        change(id) {
            $0.style.paperScale = result.scale
            $0.origin = result.origin
        }
    }
    func relayout() { library.notes.forEach { layout($0.id) } }
}

// AppKit coordinates start in the bottom-left. Each drag uses the original
// frame and the total mouse displacement so rounding can't accumulate.
enum ResizeCorner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    var left: Bool { self == .topLeft || self == .bottomLeft }
    var top: Bool { self == .topLeft || self == .topRight }
    var cursor: NSCursor {
        if #available(macOS 15,*) {
            let position: NSCursor.FrameResizePosition = top ? (left ? .topLeft : .topRight) : (left ? .bottomLeft : .bottomRight)
            return .frameResize(position:position,directions:.all)
        }
        return left == top ? Self.downCursor : Self.upCursor
    }
    private static let downCursor = diagonal("arrow.up.left.and.arrow.down.right")
    private static let upCursor = diagonal("arrow.up.right.and.arrow.down.left")
    private static func diagonal(_ name:String) -> NSCursor {
        guard let icon = NSImage(systemSymbolName:name,accessibilityDescription:nil) else { return .crosshair }
        return NSCursor(image:icon,hotSpot:CGPoint(x:icon.size.width/2,y:icon.size.height/2))
    }
    func point(in size:CGSize) -> CGPoint {
        CGPoint(x:left ? 30 : size.width-30, y:top ? size.height-33 : 33)
    }
    func resized(_ frame:CGRect, shape:SheetShape, delta:CGSize, in area:CGRect) -> (scale:PaperScale,origin:CGPoint) {
        let base = shape.size
        let w = frame.width - 60 + (left ? -delta.width : delta.width)
        let h = frame.height - 66 + (top ? delta.height : -delta.height)
        let maxW = (left ? frame.maxX-area.minX : area.maxX-frame.minX) - 60
        let maxH = (top ? area.maxY-frame.minY : frame.maxY-area.minY) - 66
        let common = (w*base.width+h*base.height)/(base.width*base.width+base.height*base.height)
        let raw = shape.freeResize ? PaperScale(w/base.width,h/base.height) : PaperScale(common)
        let requested = raw.constrained(for:shape)
        let x = min(requested.x,max(1,maxW)/base.width), y = min(requested.y,max(1,maxH)/base.height)
        let scale = shape.freeResize ? PaperScale(x,y) : PaperScale(min(x,y))
        let size = PaperStyle(shape:shape,paperScale:scale).panelSize
        return (scale, CGPoint(x:left ? frame.maxX-size.width : frame.minX, y:top ? frame.minY : frame.maxY-size.height))
    }
}

// Keep a barely opaque hit surface for WindowServer on transparent corners.
private struct ResizeHitAreas: View {
    @ObservedObject var hover: NoteHover
    var body: some View {
        if hover.inside {
            GeometryReader { proxy in
                ForEach(ResizeCorner.allCases,id:\.self) { corner in
                    let pt = corner.point(in:proxy.size)
                    Color.white.opacity(0.01).frame(width:24,height:24)
                        .position(x:pt.x,y:proxy.size.height-pt.y)
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

final class StickyWindow: NSPanel, NSWindowDelegate {
    static let restingLevel = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
    fileprivate let cursorAreas = NSHashTable<CursorArea.Region>.weakObjects()
    fileprivate var surface: NoteSurface? { contentView as? NoteSurface }
    private var resizeDrag: (corner:ResizeCorner, frame:CGRect, start:CGPoint, area:CGRect)?
    var onAutomaticSize: (() -> Void)?
    var onResize: ((CGRect,ResizeCorner,CGSize,CGRect) -> Void)?
    private func resizeCorner(at point:CGPoint) -> ResizeCorner? {
        ResizeCorner.allCases.first { corner in
            let p = corner.point(in:frame.size)
            return abs(point.x-p.x) <= 12 && abs(point.y-p.y) <= 12
        }
    }
    private func handleResize(_ event:NSEvent) -> Bool {
        if event.type == .leftMouseDown, let corner = resizeCorner(at:event.locationInWindow) {
            if event.clickCount == 2 { onAutomaticSize?(); return true }
            let area = (screen ?? NSScreen.main!).visibleFrame.insetBy(dx:4,dy:4)
            resizeDrag = (corner,frame,convertPoint(toScreen:event.locationInWindow),area)
            surface?.dragging = true
            corner.cursor.set()
            return true
        }
        guard let drag = resizeDrag, event.type == .leftMouseDragged || event.type == .leftMouseUp else { return false }
        let point = convertPoint(toScreen:event.locationInWindow)
        let delta = CGSize(width:point.x-drag.start.x,height:point.y-drag.start.y)
        if event.type == .leftMouseDragged { onResize?(drag.frame,drag.corner,delta,drag.area) }
        else {
            resizeDrag = nil
            surface?.dragging = false
            if let corner = resizeCorner(at:event.locationInWindow) { corner.cursor.set() }
            else { NSCursor.arrow.set() }
        }
        return true
    }
    override func sendEvent(_ event: NSEvent) {
        if handleResize(event) { return }
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .scrollWheel: surface?.activate()
        case .keyDown where isKeyWindow:
            if !(firstResponder is NSTextView) { surface?.focusEditor() }
            if event.characters == "\r", event.modifierFlags.isDisjoint(with:[.command,.control,.option,.shift]),
               let editor = firstResponder as? NSTextView, !editor.hasMarkedText(),
               let edit = MarkdownFormat.continueList(editor.string,selection:editor.selectedRange()) {
                editor.applyMarkdownEdit(edit)
                return
            }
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

// Cache only the unmarked paper silhouette. Resizing back to a previous size,
// typing and toggling a task can reuse the exact same two blurred shadows.
@MainActor private enum ShadowCache {
    struct Key: Hashable {
        let size: CGSize
        let scale: CGFloat
        let stride: Int
        let shape: SheetShape
        let curl: PaperCurl
        let tint: Tint
    }
    // FIFO across all notes. Do not retain full-size buffers for old dimensions.
    private static var images: [Key:Data] = [:]
    private static var order: [Key] = []
    private static var bytes = 0
    private static let limit = 4 * 1024 * 1024

    static func clear() {
        images.removeAll()
        order.removeAll()
        bytes = 0
    }

    static func restore(_ key: Key, into surface: IOSurface) -> Bool {
        guard let data = images[key] else { return false }
        let count = surface.bytesPerRow * surface.height
        let pixels = surface.baseAddress.assumingMemoryBound(to:UInt8.self)
        let written = data.withUnsafeBytes { source in
            compression_decode_buffer(pixels,count,source.baseAddress!.assumingMemoryBound(to:UInt8.self),source.count,nil,COMPRESSION_LZ4)
        }
        guard written == count else {
            memset(pixels,0,count)
            return false
        }
        return true
    }

    static func save(_ key: Key, from surface: IOSurface) {
        guard images[key] == nil else { return }
        let count = surface.bytesPerRow * surface.height
        let pixels = surface.baseAddress.assumingMemoryBound(to:UInt8.self)
        // Limit temporary space too. Oversize results simply bypass the cache.
        var buffer = Data(count:128 * 1024)
        let used = buffer.withUnsafeMutableBytes { dst in
            compression_encode_buffer(dst.baseAddress!.assumingMemoryBound(to:UInt8.self),dst.count,pixels,count,nil,COMPRESSION_LZ4)
        }
        guard used > 0 else { return }
        while bytes + used > limit || order.count >= 96 {
            let oldest = order.removeFirst()
            if let dropped = images.removeValue(forKey:oldest) { bytes -= dropped.count }
        }
        order.append(key)
        // Copy the compressed prefix so a small entry never holds the scratch buffer.
        images[key] = buffer.withUnsafeBytes { Data(bytes:$0.baseAddress!,count:used) }
        bytes += used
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
            // Cap idle backing stores at 1.5 pixels/point. Editing uses the full display scale.
            let scale = min(window?.backingScaleFactor ?? 2,1.5)
            // Leave the drag and hover bounds intact, but omit transparent margins.
            let inset = CGSize(width:10,height:8)
            layer?.contentsScale = scale
            layer?.contentsGravity = .center
            if let surface = renderSurface(scale:scale,inset:inset) { layer?.contents = surface }
            else {
                let renderer = ImageRenderer(content:RestingNote(note:note).frame(width:bounds.width,height:bounds.height))
                renderer.scale = scale
                if let image = renderer.cgImage { layer?.contents = image }
            }
            renderedSize = bounds.size
        }
    }

    // Draw into the compositor's BGRA buffer to avoid retaining a second CGImage per panel.
    private func renderSurface(scale: CGFloat, inset: CGSize) -> IOSurface? {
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
        var foreground = note
        if note.style.shadow {
            drawShadow(in:cg,surface:surface,scale:scale)
            foreground.style.shadow = false
        }
        let content = RestingNote(note:foreground).frame(width:bounds.width,height:bounds.height)
        let renderer = ImageRenderer(content:content)
        renderer.scale = scale
        renderer.render(rasterizationScale:scale) { _, draw in draw(cg) }
        cg.flush()
        return surface
    }

    // Always composite at the original size and scale. A resize that misses the
    // cache uses the same SwiftUI shadows as the live paper, including mid-drag.
    private func drawShadow(in cg: CGContext, surface: IOSurface, scale: CGFloat) {
        let key = ShadowCache.Key(size:bounds.size,scale:scale,stride:surface.bytesPerRow,
                                  shape:note.style.shape,curl:note.curl,tint:note.style.tint)
        if ShadowCache.restore(key,into:surface) { return }
        let edge = PaperEdge(kind:note.style.shape,curl:note.curl)
        let shadow = PaperShadow(shape:edge,tint:note.style.tint)
            .rotationEffect(.degrees(note.style.tilt))
            .padding(.horizontal,30).padding(.vertical,33)
            .environment(\.colorScheme,.light)
            .frame(width:bounds.width,height:bounds.height)
        let background = ImageRenderer(content:shadow)
        background.scale = scale
        cg.saveGState()
        background.render(rasterizationScale:scale) { _, draw in draw(cg) }
        cg.restoreGState()
        cg.flush()
        ShadowCache.save(key,from:surface)
    }

    private func needsScrolling() -> Bool {
        // Measure with the same width and padding as the viewport, including line wraps.
        let viewport = PaperLayout(note.style,curl:note.curl).viewport
        let body = MarkdownBody(note:note) { _ in }
            .padding(.horizontal,6).fixedSize(horizontal:false,vertical:true)
            .environment(\.colorScheme,.light)
        let measurement = ImageRenderer(content:body)
        measurement.proposedSize = ProposedViewSize(width:viewport.width, height:nil)
        var height: CGFloat = 0
        measurement.render { size, _ in height = size.height }
        return height > viewport.height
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
    func apply(_ format: MarkdownFormat) {
        // SwiftUI can restore the old TextEditor binding during the button action.
        DispatchQueue.main.async { [weak self] in
            guard let self, editing, let editor = host?.editor, !editor.hasMarkedText() else { return }
            editor.applyMarkdownEdit(format.edit(editor.string,selection:editor.selectedRange()))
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
        let center = note.style.shape.centered && note.lines.count == 1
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
                .padding(PaperLayout(note.style,curl:note.curl).insets)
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

private extension NSTextView {
    func applyMarkdownEdit(_ edit: MarkdownEdit) {
        if let window, window.firstResponder !== self { window.makeFirstResponder(self) }
        insertText(edit.replacement,replacementRange:edit.range)
        setSelectedRange(edit.selection)
        scrollRangeToVisible(edit.selection)
    }
}

extension StickyWindow {
    func noteCursor(at point: CGPoint) -> NSCursor {
        if let corner = resizeCorner(at:point) { return corner.cursor }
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
                    .padding(PaperLayout(n.style,curl:n.curl,editing:true).insets)
            } else {
                ScrollView {
                    MarkdownBody(note:n, desktop:true) { index in store.change(id) { $0.toggle(index) } }
                        .padding(.horizontal,6)
                }.scrollBounceBehavior(.basedOnSize)
                    .defaultScrollAnchor(n.style.shape.centered && n.lines.count == 1 ? .center:.top)
                    .contentShape(Rectangle()).onTapGesture { store.edit(id) }
                    .padding(PaperLayout(n.style,curl:n.curl).insets)
            }
        }
        .overlay(alignment:.top) {
            PaperToolbar(store:store,note:n,editing:editing,hover:hover)
        }
        .coordinateSpace(.named(PaperRelief.space))
        .rotationEffect(.degrees(editing ? 0 : n.style.tilt))
        .padding(.horizontal,30).padding(.vertical,33)
        .overlay { ResizeHitAreas(hover:hover) }
        .contextMenu {
            Button("编辑原文") { store.edit(id) }
            Button("便签样式…") { store.show(for:id) }
            Button("恢复默认大小") { store.restoreSize(id) }
            if n.progress.total == 0 {
                Button(n.manual == .done ? "标为未完成" : "标为完成") {
                    store.change(id) { $0.manual = n.manual == .done ? .memo : .done }
                }
            }
            Divider()
            Button("新建便利贴") { store.create() }
            Button("移除便签",role:.destructive) { store.remove([id]) }
        }
        .environment(\.colorScheme,.light)
    }
}

private extension MarkdownFormat {
    var control: (symbol:String, title:String) {
        switch self {
        case .task: return ("checklist", "待办")
        case .bullet: return ("list.bullet", "无序列表")
        case .numbered: return ("list.number", "编号列表")
        case .heading: return ("number", "标题")
        }
    }
}

// Pointer changes must not refresh TextEditor while the input method has marked text.
private struct PaperToolbar: View {
    let store: Workspace
    let note: Note
    let editing: Bool
    @ObservedObject var hover: NoteHover
    private let dragGap: CGFloat = 12

    var body: some View {
        let shape = note.style.shape
        let round = [.circle,.cat,.cloud,.arch,.tag].contains(shape)
        let factor = note.style.paperSize.height / shape.size.height
        let width = note.style.paperSize.width
        let spacing: CGFloat = round && editing ? 0 : 4
        let step = PaperControl.size + spacing
        let controlInset = editing ? min(68,width*0.22,(width-4*step-dragGap)/2) : min(68,width*0.23)
        let gripHeight: CGFloat = shape == .cat ? 71*factor : (shape == .cloud ? 60*factor : 41)
        let id = note.id
        let curl = note.curl
        let inset = curl.corner == .upper ? 7 + curl.extent(in:note.style.paperSize).width * 0.36 : 7
        let leading = round ? controlInset : (curl.left ? inset : 7)
        let trailing = round ? controlInset : (curl.left ? 7 : inset)
        ZStack(alignment:.top) {
            Handle().frame(height:gripHeight).background(CursorArea(cursor:.openHand)).padding(.top,-17).padding(.horizontal,round ? min(53,note.style.paperSize.width*0.15) : 0)
            if hover.inside || editing {
                HStack(spacing:spacing) {
                    if editing {
                        PaperControl("checkmark", "完成编辑") { store.finish() }
                        let slots = Int((width-leading-trailing-dragGap)/step) - 3
                        formatControls(slots:max(1,slots))
                    } else { PaperControl("plus", "新建便利贴") { store.create() } }
                    Spacer(minLength:dragGap)
                    PaperControl("paintpalette", "便签样式") { store.show(for:id) }
                    PaperControl("trash", "移除便签") { store.remove([id]) }
                }
                .padding(.leading,leading)
                .padding(.trailing,trailing)
                .padding(.top,shape == .cat || shape == .cloud ? 36*factor : (round ? 21*factor : 4 + curl.topInset))
            }
        }
    }

    @ViewBuilder private func formatControls(slots:Int) -> some View {
        let formats = MarkdownFormat.allCases
        let visible = slots >= formats.count ? formats.count : slots-1
        ForEach(formats.prefix(visible),id:\.self) { format in
            PaperControl(format.control.symbol,format.control.title) { store.panels[note.id]?.surface?.apply(format) }
        }
        if visible < formats.count {
            Menu {
                ForEach(formats.dropFirst(visible),id:\.self) { format in
                    Button(format.control.title,systemImage:format.control.symbol) { store.panels[note.id]?.surface?.apply(format) }
                }
            } label: {
                Image(systemName:"ellipsis.circle").font(.system(size:13,weight:.medium))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .foregroundStyle(Color(rgb:0x382C23).opacity(0.76)).frame(width:PaperControl.size,height:PaperControl.size)
            .background(CursorArea(cursor:.pointingHand)).help("Markdown 格式").accessibilityLabel("Markdown 格式")
        }
    }
}

private struct PaperControl: View {
    static let size: CGFloat = 27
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
                .frame(width:Self.size,height:Self.size)
                .background(.white.opacity(hovered ? 0.50 : 0),in:Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).background(CursorArea(cursor:.pointingHand))
        .onHover { hovered = $0 }.help(title).accessibilityLabel(title)
    }
}
