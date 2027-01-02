import SwiftUI
import IOSurface

@main struct Checks {
    @MainActor static func main() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:tmp) }
        let file = LibraryFile(url:tmp.appendingPathComponent("test.json"))
        var note = Note(text:"# 测试 🎨\r\n\r\n  * [X] 第一项\r\n- [ ] 花店 **玫瑰**\r\n- 普通列表\r\n1. 有序列表")
        precondition(note.progress == (1,2))
        note.toggle(3)
        precondition(note.progress == (2,2) && note.text.contains("\r\n- [x] 花店 **玫瑰**\r\n"))
        note.toggle(2)
        note.toggle(3)
        precondition(note.progress == (0,2) && note.lines[0].heading == 1 && note.lines.last?.bullet == "1.")
        note.toggle(7)
        note.toggle(0)
        note.text = "纯文本 [x]"
        precondition(note.progress == (0,0))
        print("PASS Markdown, Unicode, CRLF, checklists")
        func formatted(_ format:MarkdownFormat, _ text:String, _ selection:NSRange? = nil) -> String {
            let edit = format.edit(text,selection:selection ?? NSRange(location:0,length:text.utf16.count))
            return (text as NSString).replacingCharacters(in:edit.range,with:edit.replacement)
        }
        let numbered = "1. 写代码\n2. 看综艺"
        let tasks = "- [ ] 写代码\n- [ ] 看综艺"
        precondition(formatted(.task,numbered) == tasks)
        precondition(formatted(.task,tasks) == "写代码\n看综艺")
        precondition(formatted(.numbered,tasks) == numbered)
        precondition(formatted(.bullet,"# 周末\n买花") == "- 周末\n- 买花")
        precondition(formatted(.heading,"  - 出门") == "  # 出门")
        let mixed = "  * [X] 拍照 📷\r\n\r\n寄信\r\n"
        precondition(formatted(.task,mixed + "明天",NSRange(location:0,length:mixed.utf16.count)) == "  * [X] 拍照 📷\r\n\r\n- [ ] 寄信\r\n明天")
        let caret = MarkdownFormat.task.edit("📷买花",selection:NSRange(location:2,length:0))
        precondition(caret.selection == NSRange(location:8,length:0))
        let blank = MarkdownFormat.task.edit("📷\n",selection:NSRange(location:3,length:0))
        precondition(blank.replacement == "- [ ] " && blank.selection == NSRange(location:9,length:0))
        print("PASS Markdown toolbar formats, selection, preserved checks and line endings")
        func pressingReturn(_ text:String) -> String? {
            let end = NSRange(location:text.utf16.count,length:0)
            guard let edit = MarkdownFormat.continueList(text,selection:end) else { return nil }
            let result = (text as NSString).replacingCharacters(in:edit.range,with:edit.replacement)
            precondition(edit.selection == NSRange(location:result.utf16.count,length:0))
            return result
        }
        precondition(pressingReturn("  * [x] 买花") == "  * [x] 买花\n  - [ ] ")
        precondition(pressingReturn("出发\r\n- 📷") == "出发\r\n- 📷\r\n- ")
        precondition(pressingReturn("9. 游泳") == "9. 游泳\n10. ")
        precondition(pressingReturn("- 买花\n- ") == "- 买花\n")
        precondition(pressingReturn("# 标题") == nil)
        precondition(pressingReturn("普通文本") == nil)
        print("PASS Return continues lists, resets checks and exits empty items")
        func paperID(_ prefix: String) -> UUID {
            UUID(uuidString:prefix + "-4000-8000-000000000000")!
        }
        let upper = Note(id:paperID("00FF0000-0000")).curl
        let lower = Note(id:paperID("0300FFFF-FFFF")).curl
        let plain = Note(id:paperID("06000000-0000")).curl
        precondition(upper.corner == .upper && !upper.left && lower.corner == .lower && lower.left)
        precondition(plain.corner == nil && plain.extent(in:SheetShape.square.size) == .zero)
        let large = Note(id:paperID("00FFFF00-0000")).curl
        precondition(large.extent(in:SheetShape.square.size).width > upper.extent(in:SheetShape.square.size).width)
        precondition(Note(id:paperID("0300FFFF-FFFF"), style:PaperStyle(shape:.circle)).curl.corner == nil)
        let shallow = PaperBend(curl:upper,size:SheetShape.square.size)
        let turned = PaperBend(curl:lower,size:SheetShape.square.size)
        precondition(shallow.reverse.isEmpty && !turned.reverse.isEmpty)
        for bend in [shallow,turned] {
            precondition(bend.edge(1,horizontal:true) == bend.edge(1,horizontal:false))
            precondition(bend.edge(0,horizontal:true) == CGPoint(x:bend.span.width,y:0))
            precondition(bend.edge(0,horizontal:false) == CGPoint(x:0,y:bend.span.height))
        }
        let tip = turned.axisPoint(1), ridge = turned.axisPoint(turned.tangent)
        precondition(tip.x > ridge.x && tip.y > ridge.y)
        for kind in [SheetShape.square, .strip, .torn] {
            let rect = CGRect(origin:CGPoint(x:12,y:16),size:kind.size)
            for curl in [upper,lower,plain,large] {
                let path = PaperEdge(kind:kind,curl:curl).path(in:rect)
                precondition(rect.insetBy(dx:-0.01,dy:-0.01).contains(path.boundingRect))
                precondition(path.contains(CGPoint(x:rect.midX,y:rect.minY+1)))
                precondition(path.contains(CGPoint(x:rect.midX,y:rect.midY)))
                if kind == .torn { precondition(!path.contains(CGPoint(x:rect.midX,y:rect.maxY-1))) }
            }
        }
        print("PASS variable paper edges and upper and lower curls")
        let page = SheetShape.square.size
        let flat = PaperRelief(curl:PaperCurl(),size:page)
        let relief = PaperRelief(curl:PaperCurl(wrinkle:1),size:page)
        let crease = relief.creases[0]
        let ridgePoint = CGPoint(x:(crease.start.x + crease.end.x)/2,y:(crease.start.y + crease.end.y)/2)
        precondition(flat.offset(at:ridgePoint) == .zero && relief.offset(at:.zero) == .zero)
        let glyph = CGRect(x:20,y:10,width:16,height:18)
        let center = CGPoint(x:glyph.midX,y:glyph.midY)
        let offset = relief.offset(at:ridgePoint)
        let origin = CGPoint(x:ridgePoint.x-center.x,y:ridgePoint.y-center.y)
        let ink = relief.transform(for:glyph,origin:origin)
        precondition(offset.height < -0.5 && offset.height >= -1.8)
        precondition(abs(center.applying(ink).y-center.y-offset.height) < 0.001)
        precondition(abs(ink.b) <= 0.055 && flat.transform(for:glyph,origin:origin).isIdentity)
        print("PASS ink follows the local ridge and stays level on flat paper")
        for tape in [true, false] {
            let legacy = """
            {"shape":"圆形","tint":"浅绿","face":"手写体","size":15,"ink":123,"tape":\(tape),"shadow":false}
            """
            let style = try JSONDecoder().decode(PaperStyle.self,from:Data(legacy.utf8))
            precondition(style == PaperStyle(shape:.circle,tint:.green,size:15,ink:123,fastener:tape ? .tape : .none,shadow:false))
        }
        for fastener in Fastener.allCases {
            let style = PaperStyle(fastener:fastener)
            let decoded = try JSONDecoder().decode(PaperStyle.self,from:JSONEncoder().encode(style))
            precondition(decoded == style)
        }
        print("PASS legacy tape settings and fastener roundtrip")
        let presets = PresetShelf.presets
        precondition(PresetShelf.pageCount == 3 && presets.count == 18)
        precondition(Set(presets.map(\.0)).count == presets.count)
        precondition(Set(presets.map { $0.1.shape }) == Set(SheetShape.allCases))
        precondition(Set(presets.map { $0.1.tint }) == Set(Tint.allCases))
        precondition(Set(presets.map { $0.1.face }) == Set(Typeface.allCases))
        let pages = (0..<PresetShelf.pageCount).map { PresetShelf.presets(on:$0) }
        precondition(pages.flatMap { $0.map(\.0) } == presets.map(\.0))
        for (index,group) in pages.enumerated() {
            precondition(group.count == 6)
            for (_,style) in group {
                let saved = try JSONDecoder().decode(PaperStyle.self,from:JSONEncoder().encode(style))
                precondition(saved == style && PresetShelf.pageIndex(for:saved) == index)
                precondition(presets.filter { $0.1 == style }.count == 1)
            }
        }
        precondition(PresetShelf.pageIndex(for:PaperStyle(shadow:false)) == 0)
        print("PASS inspiration preset coverage, pagination and saved style lookup")
        let smallArea = CGSize(width:1024,height:672), largeArea = CGSize(width:2560,height:1380)
        let autoStyle = PaperStyle()
        precondition(autoStyle.fitted(to:smallArea).paperSize.width < autoStyle.paperSize.width)
        precondition(autoStyle.fitted(to:largeArea).paperSize.width > autoStyle.paperSize.width)
        for shape in SheetShape.allCases {
            for factor in [0.75,1.0,1.5,2.0] {
                let style = PaperStyle(shape:shape,size:22,sketch:.camera,paperScale:PaperScale(factor))
                let fitted = style.fitted(to:smallArea)
                precondition(fitted.panelSize.height <= smallArea.height && fitted.panelSize.width <= smallArea.width)
                precondition(style.fitted(to:largeArea) == style && fitted.size == style.size)
                let restoredStyle = try JSONDecoder().decode(PaperStyle.self,from:JSONEncoder().encode(style))
                precondition(restoredStyle == style)
                for curl in [upper,lower,plain,large] {
                    for editing in [false,true] {
                        let metrics = PaperLayout(style,curl:curl,editing:editing)
                        let text = CGRect(x:metrics.insets.leading,y:metrics.insets.top,width:metrics.viewport.width,height:metrics.viewport.height)
                        precondition(text.width > 90 && text.height > 35 && !text.intersects(metrics.drawing))
                        let path = PaperEdge(kind:shape,curl:curl).path(in:CGRect(origin:.zero,size:style.paperSize))
                        precondition(path.contains(CGPoint(x:metrics.drawing.midX,y:metrics.drawing.midY)))
                    }
                }
            }
            let area = CGRect(x:-1400,y:100,width:1400,height:960)
            let frame = CGRect(origin:CGPoint(x:-900,y:380),size:PaperStyle(shape:shape).panelSize)
            for corner in ResizeCorner.allCases {
                for amount:CGFloat in [-900,90,900] {
                    let delta = CGSize(width:corner.left ? -amount : amount,height:corner.top ? amount/2 : -amount/2)
                    let result = corner.resized(frame,shape:shape,delta:delta,in:area)
                    let new = CGRect(origin:result.origin,size:PaperStyle(shape:shape,paperScale:result.scale).panelSize)
                    precondition(area.contains(new))
                    precondition(corner.left ? new.maxX == frame.maxX : new.minX == frame.minX)
                    precondition(corner.top ? new.minY == frame.minY : new.maxY == frame.maxY)
                    if !shape.freeResize { precondition(result.scale.x == result.scale.y) }
                    if amount == 90 && shape.freeResize { precondition(new.width == frame.width+90 && new.height == frame.height+45) }
                }
            }
        }
        print("PASS screen fit, fixed type size, four corner anchors and aspect ratios")
        let firstLaunch = try Workspace(file:file)
        let saved = try file.read()
        precondition(firstLaunch.library == Library() && firstLaunch.panels.isEmpty && saved == firstLaunch.library)
        let reopened = try Workspace(file:file)
        precondition(reopened.library.notes.isEmpty)
        var legacy = Library.examples(in:CGRect(x:0,y:0,width:1440,height:900))
        legacy.openStyles = false
        legacy.notes.append(Note(text:"自己的便签"))
        try file.write(legacy)
        let upgraded = try Workspace(file:file)
        precondition(upgraded.library == legacy && upgraded.library.notes.filter { $0.sample }.count == 7)
        print("PASS empty first launch, empty restart and existing notes and preferences preserved")
        // The remaining checks require a foreground desktop and real windows.
        if CommandLine.arguments.contains("--headless") { return }
        _ = NSApplication.shared
        for face in [Typeface.pen, .system, .kai] where face.available {
            let task = Note(text:"- [ ] 看电影",style:PaperStyle(face:face,size:20))
            let renderer = ImageRenderer(content:MarkdownBody(note:task,paperCurl:PaperCurl()) { _ in }
                .frame(width:160).padding(8))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage:renderer.cgImage!)
            func inkCenter(_ columns: Range<Int>) -> CGFloat {
                let rows = (0..<bitmap.pixelsHigh).filter { y in
                    columns.contains { bitmap.colorAt(x:$0,y:y)!.alphaComponent > 0.5 }
                }
                return CGFloat(rows.first! + rows.last!) / (2 * renderer.scale)
            }
            let delta = inkCenter(0..<60) - inkCenter(70..<240)
            precondition(abs(delta) <= 1.5,"\(face.rawValue) checkbox offset \(delta) pt")
        }
        print("PASS checkbox and first-line ink alignment")
        try file.write(Library.examples(in:NSScreen.main!.visibleFrame))
        let store = try Workspace(file:file)
        // Cover all four corners and bare edges in the same sample set each run.
        let papers = ["03ECE987-D9D1", "071C5321-E0FE", "01348BAE-8656", "0605CF43-CB07",
                      "02DFC23D-A8D7", "042A4748-A914", "07ED81A3-764B"]
        for (index,prefix) in papers.enumerated() {
            var bytes = paperID(prefix).uuid
            // Exercise hover, scrolling, editing and checkbox hit tests on wrinkled paper.
            bytes.10 = index == 0 ? 0 : UInt8(index + 1)
            bytes.11 = 210
            store.library.notes[index].id = UUID(uuid:bytes)
            // Fixed mouse-event coordinates below are in the original paper geometry.
            store.library.notes[index].style.paperScale = PaperScale(1)
        }
        let original = store.library
        precondition(original.notes[0].curl.wrinkle > 0)
        precondition(original.notes.count == 7)
        let id = original.notes[0].id
        store.library.notes.forEach(store.install)
        let main = NSWindow(contentRect:NSRect(x:0,y:0,width:1130,height:671),styleMask:[.titled,.closable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        NSApp.applicationIconImage = NSImage(contentsOfFile:"design/icon/DeskPaper-Tulip.icns")
        main.titlebarAppearsTransparent = true
        main.titleVisibility = .hidden
        main.isReleasedWhenClosed = false
        main.contentView = nil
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
        let panel = store.panels[id]!
        wait()
        precondition(panel.styleMask.contains(.nonactivatingPanel) && !panel.hidesOnDeactivate)
        precondition(panel.collectionBehavior.contains(.canJoinAllApplications))
        let frontApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
        func click(_ id: UUID, at point: CGPoint, settle: Bool = true) {
            let panel = store.panels[id]!
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let click = NSEvent.mouseEvent(with:type, location:point,
                    modifierFlags:[], timestamp:ProcessInfo.processInfo.systemUptime, windowNumber:panel.windowNumber,
                    context:nil, eventNumber:1, clickCount:1, pressure:1)!
                NSApp.sendEvent(click)
            }
            if settle { wait() }
        }
        func clickNote(_ id: UUID) {
            let panel = store.panels[id]!
            click(id, at:CGPoint(x:panel.frame.width/2,y:panel.frame.height/2))
            precondition(store.editing == id && panel.isKeyWindow && panel.firstResponder is NSTextView)
            precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontApp)
        }
        func key(_ panel: StickyWindow, _ text: String, _ code: UInt16) {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                windowNumber:panel.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,isARepeat:false,keyCode:code)!
            NSApp.sendEvent(event)
            wait()
        }
        // Directly dispatched events bypass WindowServer's transparent-pixel hit test.
        // Briefly uncover the test panel to check the empty box and blank paper too.
        let box = CGPoint(x:61,y:156)
        let surface = panel.contentView!
        func paperScroller(in view:NSView) -> PaperScroller? {
            if let scroller = view as? PaperScroller { return scroller }
            for child in view.subviews {
                if let scroller = paperScroller(in:child) { return scroller }
            }
            return nil
        }
        func hover(_ type: NSEvent.EventType) {
            let event = NSEvent.enterExitEvent(with:type, location:box, modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime, windowNumber:panel.windowNumber,
                context:nil,eventNumber:1,trackingNumber:0,userData:nil)!
            if type == .mouseEntered { surface.mouseEntered(with:event) }
            else { surface.mouseExited(with:event) }
            precondition(panel.isVisible && (surface.layer?.contents != nil || !surface.subviews.isEmpty))
            wait()
        }
        hover(.mouseExited)
        let paper = surface.layer?.contents as AnyObject?
        precondition(paper != nil)
        hover(.mouseEntered)
        precondition(surface.layer?.contents as AnyObject? === paper)
        precondition(paperScroller(in:surface)?.superview?.layer?.opacity == 0)
        precondition(panel.noteCursor(at:box) == .pointingHand)
        precondition(panel.noteCursor(at:CGPoint(x:139,y:156)) == .iBeam)
        precondition(panel.noteCursor(at:CGPoint(x:170,y:304)) == .openHand)
        for point in [CGPoint(x:44,y:293),CGPoint(x:256,y:304),CGPoint(x:287,y:306)] {
            precondition(panel.noteCursor(at:point) == .pointingHand)
        }
        hover(.mouseExited)
        precondition(surface.layer?.contents as AnyObject? === paper && surface.subviews.isEmpty)
        store.change(original.notes[1].id) { $0.text += "!" }
        wait()
        precondition(surface.layer?.contents as AnyObject? === paper)
        store.library = original
        print("PASS hover, static paper and independent updates")
        panel.level = .floating
        panel.orderFrontRegardless()
        wait()
        for point in [box, CGPoint(x:128,y:66)] {
            let screenPoint = panel.convertPoint(toScreen:point)
            precondition(NSWindow.windowNumber(at:screenPoint,belowWindowWithWindowNumber:0) == panel.windowNumber)
        }
        panel.level = StickyWindow.restingLevel
        // Compare only visible BGRA bytes, excluding row padding. Unchecking a
        // task must reproduce the original paper even when a shadow is reused.
        func pixels() -> Data {
            let buffer = surface.layer!.contents as! IOSurface
            precondition(buffer.lock(options:.readOnly,seed:nil) == 0)
            defer { buffer.unlock(options:.readOnly,seed:nil) }
            var result = Data(capacity:buffer.height * buffer.width * 4)
            for row in 0..<buffer.height {
                let start = buffer.baseAddress.advanced(by:row * buffer.bytesPerRow)
                result.append(start.assumingMemoryBound(to:UInt8.self),count:buffer.width * 4)
            }
            return result
        }
        let unchecked = pixels()
        for (point,checked) in [(box,true),(CGPoint(x:48,y:156),false)] {
            let previous = surface.layer?.contents as AnyObject?
            click(id, at:point)
            precondition(surface.layer?.contents != nil && surface.layer?.contents as AnyObject? !== previous)
            precondition(store.note(id)!.lines[2].checked == checked)
            precondition((pixels() != unchecked) == checked)
            precondition(store.editing == nil && !panel.isKeyWindow && panel.level == StickyWindow.restingLevel)
            precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontApp)
        }
        print("PASS paper hit testing, checkbox center and edge without taking focus")
        // Send the first key in the same run-loop turn as the click.
        click(id,at:CGPoint(x:panel.frame.width/2,y:panel.frame.height/2),settle:false)
        precondition(store.editing == id && panel.isKeyWindow && panel.firstResponder is NSTextView)
        let editor = panel.firstResponder as! NSTextView
        for (text,code) in [("z",UInt16(6)),("x",UInt16(7)),("c",UInt16(8))] {
            key(panel,text,code)
            precondition(panel.firstResponder === editor && panel.isVisible)
            precondition(editor.string == store.note(id)!.text)
        }
        precondition(editor.string.contains("zxc"))
        panel.makeFirstResponder(nil)
        key(panel,"v",9)
        precondition(panel.firstResponder === editor && editor.string.contains("zxcv"))
        let selection = NSRange(location:NSNotFound,length:0)
        editor.setMarkedText("pin",selectedRange:NSRange(location:3,length:0),replacementRange:selection)
        hover(.mouseEntered)
        hover(.mouseExited)
        precondition(editor.hasMarkedText() && panel.firstResponder === editor)
        editor.insertText("拼",replacementRange:selection)
        wait()
        precondition(!editor.hasMarkedText() && editor.string.contains("拼") && store.note(id)?.text == editor.string)
        print("PASS immediate typing, responder recovery and marked text across hover")
        store.change(id) { $0.text = original.notes[0].text }
        let second = original.notes[1].id
        clickNote(second)
        precondition(panel.level == StickyWindow.restingLevel)
        let next = store.panels[second]!
        key(next,"\u{1b}",53)
        precondition(store.editing == nil)
        precondition(!next.isKeyWindow && next.isVisible && panel.isVisible)
        precondition(next.contentView!.layer?.contents != nil || !next.contentView!.subviews.isEmpty)
        precondition(next.level == StickyWindow.restingLevel)
        precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontApp)
        store.library = original
        print("PASS single click focuses the editor without switching apps")
        store.change(id) {
            $0.style = PaperStyle(shape:.ticket,tint:.blue,face:.system,size:18,ink:0x243B50,paperScale:PaperScale(1))
            $0.style.sketch = .boat
            $0.style.watermark = .post
            $0.text = numbered
        }
        store.edit(id)
        wait()
        let ticket = panel.firstResponder as! NSTextView
        try render(panel,"markdown-edit")
        let toolbarY = panel.frame.height - 50
        let taskButton = CGPoint(x:82,y:toolbarY)
        ticket.selectAll(nil)
        click(id,at:taskButton)
        precondition(ticket.string == tasks && store.note(id)?.progress.total == 2)
        precondition(panel.firstResponder === ticket)
        try render(panel,"markdown-tasks")
        ticket.undoManager?.undo()
        wait()
        precondition(ticket.string == numbered && store.note(id)?.text == numbered)
        ticket.undoManager?.redo()
        wait()
        precondition(ticket.string == tasks)
        ticket.selectAll(nil)
        click(id,at:CGPoint(x:113,y:toolbarY))
        precondition(ticket.string == "- 写代码\n- 看综艺")
        click(id,at:CGPoint(x:144,y:toolbarY))
        precondition(ticket.string == numbered)
        click(id,at:CGPoint(x:175,y:toolbarY))
        precondition(ticket.string == "# 写代码\n# 看综艺")
        click(id,at:taskButton)
        precondition(ticket.string == tasks)
        ticket.setSelectedRange(NSRange(location:tasks.utf16.count,length:0))
        key(panel,"\r",36)
        precondition(store.note(id)?.text == tasks + "\n- [ ] ")
        key(panel,"\r",36)
        precondition(ticket.string == tasks + "\n")
        click(id,at:CGPoint(x:51,y:toolbarY))
        precondition(store.editing == nil && store.note(id)?.progress.total == 2)
        wait()
        try render(panel,"markdown-done")
        let savedTasks = try file.read()?.notes.first { $0.id == id }
        precondition(savedTasks?.text == tasks + "\n")
        click(id,at:CGPoint(x:65,y:panel.frame.height-77))
        precondition(store.editing == nil && store.note(id)?.text == "- [x] 写代码\n- [ ] 看综艺\n")
        store.library = original
        wait()
        print("PASS edit toolbar, list continuation, focus and saved tasks")
        store.change(id) { $0.text = String(repeating:"- [ ] 长清单\n", count:20) }
        wait()
        func checkScrolling() {
            let scroller = paperScroller(in:panel.contentView!)!
            let scroll = scroller.superview as! NSScrollView
            precondition(scroll.layer?.opacity == 1)
            precondition(scroller.knobProportion < 1 && scroller.isEnabled)
            scroll.contentView.scroll(to:CGPoint(x:0,y:80))
            scroll.reflectScrolledClipView(scroll.contentView)
            wait()
            precondition(scroller.doubleValue > 0 && scroll.contentView.bounds.minY > 0)
        }
        // A long paper at the very top must keep its viewport on pointer exit too.
        hover(.mouseEntered)
        let top = paperScroller(in:surface)!.superview as! NSScrollView
        top.contentView.scroll(to:.zero)
        top.reflectScrolledClipView(top.contentView)
        wait()
        let initialOffset = top.contentView.bounds.minY
        precondition(abs(initialOffset) < 1)
        hover(.mouseExited)
        precondition(paperScroller(in:surface)?.superview === top && top.contentView.bounds.minY == initialOffset)
        checkScrolling()
        hover(.mouseEntered)
        hover(.mouseExited)
        precondition(paperScroller(in:surface)!.doubleValue > 0)
        clickNote(id)
        checkScrolling()
        store.finish()
        store.change(id) { $0.text = String(repeating:"自动换行的段落", count:30) }
        wait()
        checkScrolling()
        store.change(id) { $0.style.sketch = .cat; $0.style.watermark = .paws; $0.style.ruling = .grid }
        wait()
        checkScrolling()
        let decoratedScroll = paperScroller(in:surface)!.superview as! NSScrollView
        let layout = PaperLayout(store.note(id)!.style,curl:store.note(id)!.curl)
        precondition(abs(decoratedScroll.frame.height - layout.viewport.height) < 1)
        try render(panel,"decorated-long")
        store.library = original
        print("PASS native scrolling in long notes and editors")
        precondition(main.contentView == nil)
        store.show()
        precondition(main.contentView != nil)
        try render(main,"styles")
        func previewGrips(_ view:NSView) -> [PreviewCorner.Grip] {
            if let grip = view as? PreviewCorner.Grip { return [grip] }
            return view.subviews.flatMap(previewGrips)
        }
        let grips = previewGrips(main.contentView!)
        precondition(grips.count == 4)
        let previewGrip = grips.first { $0.control.corner == .bottomRight }!
        func cornerEvent(_ type:NSEvent.EventType,_ point:CGPoint,clicks:Int = 1) -> NSEvent {
            NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                               windowNumber:main.windowNumber,context:nil,eventNumber:1,clickCount:clicks,pressure:1)!
        }
        let previewStart = previewGrip.convert(CGPoint(x:15,y:15),to:nil)
        let previewEnd = CGPoint(x:previewStart.x+22,y:previewStart.y-9)
        let previewBefore = previewGrip.control.sheet.paperSize
        let previewZoom = previewGrip.control.zoom
        NSApp.sendEvent(cornerEvent(.leftMouseDown,previewStart))
        NSApp.sendEvent(cornerEvent(.leftMouseDragged,previewEnd))
        NSApp.sendEvent(cornerEvent(.leftMouseUp,previewEnd))
        wait()
        let previewAfter = store.library.defaults.paperSize
        precondition(abs(previewAfter.width-previewBefore.width-44/previewZoom)<1)
        precondition(abs(previewAfter.height-previewBefore.height-18/previewZoom)<1)
        let resetPoint = previewGrip.convert(CGPoint(x:15,y:15),to:nil)
        NSApp.sendEvent(cornerEvent(.leftMouseDown,resetPoint,clicks:2))
        NSApp.sendEvent(cornerEvent(.leftMouseUp,resetPoint,clicks:2))
        wait()
        precondition(store.library.defaults.paperScale == nil)
        precondition(store.note(id)?.style == original.notes[0].style)
        print("PASS preview corner drag, double-click auto size and style isolation")
        precondition(FontSizeControl.parsed(" 23 ") == 23 && FontSizeControl.parsed("25.7") == 26)
        precondition(FontSizeControl.parsed("9") == 13 && FontSizeControl.parsed("99") == 32)
        precondition(FontSizeControl.parsed("nan") == nil && FontSizeControl.parsed("") == nil)
        let oldLines = """
        {"shape":"方形","tint":"淡紫","face":"手写体","size":23,"ink":123,"fastener":"无","shadow":true,"ruled":true,"sketch":"自行车"}
        """
        let old = try JSONDecoder().decode(PaperStyle.self,from:Data(oldLines.utf8))
        precondition(old.ruling == .lines && old.watermark == nil && old.sketch == .bicycle)
        for (i,sketch) in Sketch.allCases.enumerated() {
            let style = PaperStyle(shape:SheetShape.allCases[i % SheetShape.allCases.count],
                                   tint:Tint.allCases[i % Tint.allCases.count],face:Typeface.allCases[i % Typeface.allCases.count],
                                   sketch:sketch,ruling:Ruling.allCases[i % Ruling.allCases.count],
                                   watermark:Watermark.allCases[i % Watermark.allCases.count])
            let decoded = try JSONDecoder().decode(PaperStyle.self,from:JSONEncoder().encode(style))
            precondition(decoded == style)
        }
        print("PASS legacy ruled paper and new paper, ink, drawing and watermark roundtrip")
        for shape in SheetShape.allCases {
            let size = shape.size, bounds = CGRect(origin:.zero,size:size)
            for sketch in Sketch.allCases {
                let style = PaperStyle(shape:shape,sketch:sketch)
                for curl in [upper, lower, plain, large] {
                    let layout = PaperLayout(style,curl:curl)
                    let edge = PaperEdge(kind:shape,curl:curl).path(in:bounds)
                    precondition(bounds.insetBy(dx:-0.01,dy:-0.01).contains(edge.boundingRect))
                    precondition(edge.contains(CGPoint(x:layout.drawing.midX,y:layout.drawing.midY)))
                    for editing in [false,true] {
                        let metrics = PaperLayout(style,curl:curl,editing:editing)
                        let text = CGRect(x:metrics.insets.leading,y:metrics.insets.top,width:metrics.viewport.width,height:metrics.viewport.height)
                        precondition(text.width > 120 && text.height >= 60 && !text.intersects(layout.drawing))
                    }
                }
            }
        }
        print("PASS fixed artwork clear of text and editor across all shapes")
        let defaults = Inspector(store:store)
        defaults.style.face.wrappedValue = .brush
        defaults.style.watermark.wrappedValue = .stars
        defaults.style.sketch.wrappedValue = .cat
        precondition(store.library.defaults.face == .brush && store.library.defaults.sketch == .cat)
        store.show(for:id)
        wait()
        store.showSettings()
        precondition(store.settingsVisible && store.styling == id)
        store.settingsVisible = false
        precondition(store.styling == id)
        let current = Inspector(store:store)
        current.style.face.wrappedValue = .song
        current.style.sketch.wrappedValue = .dog
        current.style.ruling.wrappedValue = .dots
        current.style.watermark.wrappedValue = .paws
        precondition(store.note(id)?.style.face == .song && store.library.defaults.face == .brush)
        precondition(store.note(id)?.style.watermark == .paws && store.library.defaults.watermark == .stars)
        precondition(store.note(id)?.text == original.notes[0].text)
        current.style.sketch.wrappedValue = nil
        precondition(store.note(id)?.style.sketch == nil && store.note(id)?.style.watermark == .paws)
        current.style.watermark.wrappedValue = nil
        precondition(store.note(id)?.style.watermark == nil && store.note(id)?.style.ruling == .dots)
        store.library = original
        store.show()
        precondition(store.styling == nil && !store.settingsVisible)
        for size in [23.0,24.0] {
            var sample = original.notes[0]
            sample.style = PaperStyle(tint:.violet,size:size,ink:0x3D304E,fastener:.none,sketch:.bicycle)
            sample.text = "# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 去花店"
            let curl = PaperCurl()
            let body = MarkdownBody(note:sample,paperCurl:curl) { _ in }
                .padding(.horizontal,6).fixedSize(horizontal:false,vertical:true)
            let measurement = ImageRenderer(content:body)
            let layout = PaperLayout(sample.style,curl:curl)
            measurement.proposedSize = ProposedViewSize(width:layout.viewport.width,height:nil)
            var height: CGFloat = 0
            measurement.render { size, _ in height = size.height }
            precondition(height > 0 && height <= layout.viewport.height)
        }
        print("PASS style bindings, default and single-note isolation, font sizes and drawing fit")
        try render(store.panels[id]!,"sticky")
        for (i, shape) in SheetShape.allCases.enumerated() {
            store.library.defaults.shape = shape
            store.library.defaults.tint = Tint.allCases[i % Tint.allCases.count]
            try render(main,"shape-"+String(i))
        }
        store.library.defaults = original.defaults
        store.change(id) { $0.toggle(2); $0.toggle(3) }
        precondition(store.note(id)!.progress == (3,3) && store.note(id)?.origin == original.notes[0].origin)
        // The pointer can cross the top edge before the panel catches up.
        // Exercise AppKit's mouse-down target through release and a second drag.
        let grip = CGPoint(x:172,y:314)
        func dragEvent(_ type: NSEvent.EventType, at point: CGPoint) {
            let event = NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
                context:nil,eventNumber:1,clickCount:1,pressure:1)!
            NSApp.sendEvent(event)
        }
        for fastener in [Fastener.tape, .pin, .clip] {
            store.change(id) { $0.style.fastener = fastener }
            hover(.mouseEntered)
            let controls = surface.subviews.first!
            let paper = surface.layer?.contents as AnyObject?
            dragEvent(.leftMouseDown,at:grip)
            hover(.mouseExited)
            precondition(controls.superview === surface)
            dragEvent(.leftMouseDragged,at:CGPoint(x:grip.x,y:panel.frame.height+30))
            dragEvent(.leftMouseUp,at:grip)
            precondition(controls.superview == nil && surface.layer?.contents as AnyObject? === paper)
            precondition(store.editing == nil && store.note(id)?.origin == panel.frame.origin)
        }
        store.change(id) { $0.style.fastener = original.notes[0].style.fastener }
        precondition(store.library.notes.last?.id == id && store.library.notes.first?.origin == original.notes[1].origin)
        print("PASS fastener drags across panel edges, independent positions and stacking")
        let unscaled = store.library
        let beforeResize = store.note(id)!
        let area = store.screen(at:panel.frame.origin)
        store.change(id) { note in
            note.origin = CGPoint(x:area.midX-172,y:area.midY-175)
            note.style.paperScale = PaperScale(1)
        }
        hover(.mouseEntered)
        let startFrame = panel.frame
        let corner = ResizeCorner.bottomRight.point(in:startFrame.size)
        let destination = CGPoint(x:corner.x+86,y:corner.y-46)
        dragEvent(.leftMouseDown,at:corner)
        dragEvent(.leftMouseDragged,at:destination)
        dragEvent(.leftMouseUp,at:ResizeCorner.bottomRight.point(in:panel.frame.size))
        wait()
        precondition(panel.frame.width == startFrame.width+86 && panel.frame.height == startFrame.height+46)
        precondition(startFrame.maxY == panel.frame.maxY && panel.frame.minX == startFrame.minX)
        precondition(store.note(id)?.text == beforeResize.text && store.editing == nil)
        precondition(store.note(second) == unscaled.notes.first { $0.id == second })
        try render(panel,"resized")
        precondition(store.flush())
        let resizedLibrary = try file.read()
        precondition(resizedLibrary == store.library)
        let withShadow = pixels()
        store.change(id) { $0.style.shadow = false }
        wait()
        precondition(pixels() != withShadow)
        store.change(id) { $0.style.shadow = true }
        wait()
        precondition(pixels() == withShadow)
        store.releasePreviewCaches()
        store.change(id) { $0.style.tint = .blue }
        wait()
        precondition(pixels() != withShadow)
        store.change(id) { $0.style.tint = beforeResize.style.tint }
        wait()
        precondition(pixels() == withShadow)
        print("PASS identical pixels after reusing and clearing paper shadows")
        let reset = NSEvent.mouseEvent(with:.leftMouseDown,location:ResizeCorner.bottomRight.point(in:panel.frame.size),
            modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
            context:nil,eventNumber:1,clickCount:2,pressure:1)!
        panel.sendEvent(reset)
        precondition(store.note(id)?.style.paperScale == nil)
        store.library.defaults.paperScale = PaperScale(1.25)
        store.restoreSize(id)
        precondition(store.note(id)?.style.paperScale == PaperScale(1.25))
        store.library.defaults.paperScale = nil
        store.restoreSize(id)
        precondition(store.note(id)?.style.paperScale == nil)
        hover(.mouseExited)
        store.library = unscaled
        print("PASS desktop resize events, persistence, isolation and reset")
        store.remove([id])
        precondition(store.note(id) == nil && store.panels.count == 6)
        store.undoRemoval()
        precondition(store.note(id)!.progress == (3,3) && store.panels.count == 7)
        store.toggleVisibility()
        precondition(store.panels.values.allSatisfy { !$0.isVisible })
        store.library.defaults.fastener = .pin
        store.library.defaults.shape = .circle
        store.library.defaults.paperScale = PaperScale(1)
        store.create(at:CGPoint(x:270,y:560))
        let fresh = store.editing!
        let window = store.panels[fresh]!
        precondition(window.firstResponder is NSTextView)
        try render(window,"markdown-circle")
        click(fresh,at:CGPoint(x:130,y:270))
        precondition(store.note(fresh)?.text == "- [ ] ")
        key(window,"a",0)
        precondition(store.note(fresh)?.text == "- [ ] a")
        for x in [112,190,221] {
            precondition(window.noteCursor(at:CGPoint(x:x,y:270)) == .pointingHand)
        }
        precondition(window.level == .normal && !store.hidden && store.library.notes.count == 8)
        precondition(store.note(fresh)?.style.fastener == .pin)
        store.change(fresh) { $0.text = "# 便签\n- [ ] 验证"; $0.style.tint = .peach; $0.style.fastener = .clip }
        store.finish()
        precondition(window.level == StickyWindow.restingLevel)
        let restored = try file.read()
        precondition(restored == store.library)
        let restarted = try Workspace(file:file)
        precondition(restarted.library == store.library)
        precondition(restarted.note(id)?.curl == original.notes[0].curl)
        print("PASS create, toggle, remove, restore, windows, disk roundtrip")
        try Data("invalid".utf8).write(to:file.url)
        do { _ = try Workspace(file:file); fatalError("Bad file overwritten") } catch is DecodingError {}
        let unchanged = try String(contentsOf:file.url,encoding:.utf8)
        precondition(unchanged == "invalid")
        print("PASS corrupt file preserved")
    }
}

private extension Library {
    static func examples(in rect: CGRect) -> Library {
        func demo(_ text: String, _ style: PaperStyle, _ x: CGFloat, _ y: CGFloat, _ lane: Lane = .memo) -> Note {
            let size = style.fitted(to:rect.size).panelSize
            let origin = CGPoint(x: rect.minX + x * (rect.width - size.width),
                                 y: rect.maxY - size.height - y * (rect.height - size.height))
            return Note(text: text, style: style, origin: origin, manual: lane, sample: true)
        }
        return Library(notes: [
            demo("# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 下班前去 **花店**", .init(), 0.04, 0.08),
            demo("下班记得取快递！", .init(shape: .strip, tint: .peach, size: 24, fastener:.none), 0.16, 0.37, .todo),
            demo("# 周末计划\n- [ ] 去海边骑车\n- [ ] 带上相机和水", .init(tint: .blue, size: 21, sketch:.bicycle, ruling:.lines), 0.91, 0.06),
            demo("# 早晨清单\n- [x] 浇花\n- [x] 晨跑", .init(tint: .green, size:22), 0.77, 0.66),
            demo("Slow morning", .init(shape: .torn, tint: .cream, size: 25, sketch:.coffee), 0.95, 0.83),
            demo("# 旅行准备\n- [x] 订车票\n- [ ] 收拾行李", .init(tint:.violet, size:21), 0.06, 0.78),
            demo("还书", .init(shape:.strip, size:24, fastener:.none), 0.52, 0.81, .done)
        ])
    }
}
