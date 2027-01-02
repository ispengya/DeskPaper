import CoreGraphics
import Foundation

// Preserve saved manual completion and older note classifications.
enum Lane: String, Codable {
    case todo = "待办", active = "进行中", done = "已完成", memo = "随记"
}

enum SheetShape: String, CaseIterable, Codable {
    case square = "方形", strip = "长条", circle = "圆形", torn = "撕边"
    case portrait = "竖笺", ticket = "票根", scallop = "花边", bubble = "对话框"
    case rounded = "圆角", arch = "拱门", tag = "吊牌", bookmark = "书签"
    case notebook = "活页", cloud = "云朵", cat = "猫耳", ribbon = "缎带"
    var freeResize: Bool { [.square,.strip,.portrait,.rounded,.torn,.notebook].contains(self) }
    var centered: Bool { [.circle,.strip,.ribbon,.cloud,.cat].contains(self) }
    var curls: Bool { self == .square || self == .strip || self == .torn || self == .portrait }
    var size: CGSize {
        switch self {
        case .square: return CGSize(width: 284, height: 284)
        case .strip: return CGSize(width: 348, height: 146)
        case .circle: return CGSize(width: 272, height: 272)
        case .torn: return CGSize(width: 282, height: 312)
        case .portrait: return CGSize(width: 250, height: 360)
        case .ticket: return CGSize(width: 344, height: 224)
        case .scallop: return CGSize(width: 302, height: 302)
        case .bubble: return CGSize(width: 316, height: 264)
        case .rounded: return CGSize(width: 306, height: 268)
        case .arch: return CGSize(width: 264, height: 346)
        case .tag: return CGSize(width: 256, height: 322)
        case .bookmark: return CGSize(width: 216, height: 378)
        case .notebook: return CGSize(width: 294, height: 336)
        case .cloud: return CGSize(width: 344, height: 250)
        case .cat: return CGSize(width: 300, height: 270)
        case .ribbon: return CGSize(width: 358, height: 150)
        }
    }
}

enum Tint: String, Codable, CaseIterable {
    case lemon = "奶黄", peach = "樱粉", blue = "雾蓝", green = "浅绿", violet = "淡紫", cream = "米白"
    case apricot = "杏橙", coral = "珊瑚", rose = "玫瑰", lilac = "丁香", mint = "薄荷"
    case sage = "鼠尾草", lake = "湖蓝", slate = "灰蓝", kraft = "牛皮纸", snow = "雪白"
    var hex: Int {
        switch self {
        case .lemon: return 0xFFE79B
        case .peach: return 0xFFCFC7
        case .blue: return 0xC6E5FB
        case .green: return 0xD9EDB4
        case .violet: return 0xE3D7FF
        case .cream: return 0xFFF0D6
        case .apricot: return 0xFFD1A0
        case .coral: return 0xFFAA93
        case .rose: return 0xF1AFCB
        case .lilac: return 0xC2B2EC
        case .mint: return 0xB7EFDA
        case .sage: return 0xADCBB2
        case .lake: return 0x88D2D6
        case .slate: return 0xA7BFD9
        case .kraft: return 0xDDBA8B
        case .snow: return 0xFAF9F4
        }
    }
}
enum Typeface: String, Codable, CaseIterable {
    case pen = "手写体", system = "系统字体", song = "宋体", kai = "楷体", mono = "等宽字体"
    case journal = "手札体", brush = "行楷", round = "圆体", doll = "娃娃体"
    case script = "凌慧体", poster = "雅痞体", stone = "魏碑"
}

enum Fastener: String, Codable, CaseIterable {
    case tape = "胶带", pin = "图钉", clip = "回形针", none = "无"
}

enum Ruling: String, Codable, CaseIterable {
    case plain = "空白", lines = "横线", grid = "方格", dots = "点阵"
}

enum Watermark: String, Codable, CaseIterable {
    case leaves = "枝叶", meadow = "小花", stars = "星芒", paws = "爪印"
    case plaid = "格纹", waves = "海浪", peaks = "远山", post = "邮戳", hearts = "爱心"
}

struct PaperStyle: Codable, Equatable {
    var shape: SheetShape = .square
    var tint: Tint = .lemon
    var face: Typeface = .pen
    var size: Double = 24
    var ink = 0x382C23
    var fastener: Fastener = .tape
    var shadow = true
    var sketch: Sketch?
    var ruling: Ruling = .plain
    var watermark: Watermark?
    var paperScale: PaperScale?
    var tilt: Double {
        switch tint {
        case .lemon, .peach: return -3
        case .green, .cream: return 2.4
        default: return 1.3
        }
    }
}

extension PaperStyle {
    // Existing notes and default styles used a single Boolean for tape.
    private enum LegacyKey: CodingKey { case tape, ruled }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        shape = try values.decode(SheetShape.self, forKey:.shape)
        tint = try values.decode(Tint.self, forKey:.tint)
        face = try values.decode(Typeface.self, forKey:.face)
        size = try values.decode(Double.self, forKey:.size)
        ink = try values.decode(Int.self, forKey:.ink)
        shadow = try values.decode(Bool.self, forKey:.shadow)
        sketch = try values.decodeIfPresent(Sketch.self, forKey:.sketch)
        let legacy = try decoder.container(keyedBy: LegacyKey.self)
        if let pattern = try values.decodeIfPresent(Ruling.self, forKey:.ruling) {
            ruling = pattern
        } else {
            ruling = try legacy.decodeIfPresent(Bool.self, forKey:.ruled) == true ? .lines : .plain
        }
        paperScale = try values.decodeIfPresent(PaperScale.self, forKey:.paperScale)?.constrained(for:shape)
        watermark = try values.decodeIfPresent(Watermark.self, forKey:.watermark)
        if let selection = try values.decodeIfPresent(Fastener.self, forKey:.fastener) {
            fastener = selection
        } else {
            fastener = try legacy.decode(Bool.self, forKey:.tape) ? .tape : .none
        }
    }
}

// Store the user's choice separately from the size a particular screen can fit.
// A missing scale (including legacy files) follows the current screen.
struct PaperScale: Codable, Equatable {
    var x: CGFloat
    var y: CGFloat
    init(_ x: CGFloat, _ y: CGFloat? = nil) { self.x = x; self.y = y ?? x }
    static let limits: ClosedRange<CGFloat> = 0.75...2
    static func automatic(in area: CGSize) -> PaperScale {
        // Use usable points, not Retina pixels. Keep the original size on mid-sized desktops.
        let span = min(area.width / 1.55, area.height)
        let scale = span < 850 ? max(0.85,span / 850) : min(1.35,max(1,span / 1050))
        return PaperScale((scale * 20).rounded()/20)
    }
    func constrained(for shape: SheetShape) -> PaperScale {
        let w = max(Self.limits.lowerBound,min(Self.limits.upperBound,x))
        let h = max(Self.limits.lowerBound,min(Self.limits.upperBound,y))
        return PaperScale(w,shape.freeResize ? h : w)
    }
}

extension PaperStyle {
    var paperSize: CGSize {
        let scale = paperScale ?? PaperScale(1)
        return CGSize(width:(shape.size.width * scale.x).rounded(),height:(shape.size.height * scale.y).rounded())
    }
    var panelSize: CGSize { CGSize(width:paperSize.width+60,height:paperSize.height+66) }
    var decorationScale: CGFloat {
        let scale = paperScale ?? PaperScale(1)
        return sqrt(min(scale.x,scale.y))
    }
    func fitted(to area: CGSize) -> PaperStyle {
        var result = self
        let requested = (paperScale ?? .automatic(in:area)).constrained(for:shape)
        let width = min(requested.x,max(1,area.width-60)/shape.size.width)
        let height = min(requested.y,max(1,area.height-66)/shape.size.height)
        result.paperScale = shape.freeResize ? PaperScale(width,height) : PaperScale(min(width,height))
        return result
    }
}

struct Line: Identifiable {
    let id: Int
    var body: String
    var checked: Bool?
    var heading = 0
    var bullet: String?
    static let task = /^\s*[-+*]\s+\[([ xX])\](?:\s+|$)/
    init(_ index: Int, _ string: String) {
        id = index
        body = string
        if let m = string.firstMatch(of: Self.task) {
            checked = m.1 != " "
            body.removeFirst(m.0.count)
        } else if let m = string.firstMatch(of: /^\s*(#{1,6})\s+/) {
            heading = m.1.count
            body.removeFirst(m.0.count)
        } else if let m = string.firstMatch(of: /^\s*([-+*]|[0-9]+[.)])\s+/) {
            bullet = m.1.count == 1 ? "•" : String(m.1)
            body.removeFirst(m.0.count)
        }
    }

    var format: MarkdownFormat? {
        if checked != nil { return .task }
        if heading > 0 { return .heading }
        if let bullet { return bullet == "•" ? .bullet : .numbered }
        return nil
    }
}

typealias MarkdownEdit = (range: NSRange, replacement: String, selection: NSRange)

enum MarkdownFormat: CaseIterable {
    case task, bullet, numbered, heading

    func edit(_ text: String, selection: NSRange) -> MarkdownEdit {
        let source = text as NSString
        var start = 0, end = 0
        source.getLineStart(&start, end:nil, contentsEnd:&end, for:selection)
        let range = NSRange(location:start,length:end-start)
        let block = source.substring(with:range)
        let rows = block.split(omittingEmptySubsequences:false, whereSeparator: \.isNewline)
        let lines = rows.enumerated().filter { rows.count == 1 || !$0.element.allSatisfy(\.isWhitespace) }
            .map { Line($0.offset, String($0.element)) }
        let remove = lines.allSatisfy { $0.format == self }
        var replacement = ""
        var cursor = block.startIndex
        var caret = selection.location
        for (offset, line) in lines.enumerated() {
            if !remove && self != .numbered && line.format == self { continue }
            let row = rows[line.id]
            let indent = row.prefix(while: \.isWhitespace)
            replacement += block[cursor..<indent.endIndex]
            if !remove {
                switch self {
                case .task: replacement += "- [ ] "
                case .bullet: replacement += "- "
                case .numbered: replacement += "\(offset + 1). "
                case .heading: replacement += "# "
                }
            }
            let body = line.format == nil ? row.dropFirst(indent.count) : line.body[...]
            if selection.length == 0 {
                let oldStart = range.location + row.utf16.count - body.utf16.count
                caret = range.location + replacement.utf16.count + max(0, caret - oldStart)
            }
            replacement += body
            cursor = row.endIndex
        }
        replacement += block[cursor...]
        let updated = selection.length == 0 ? NSRange(location: caret, length: 0)
            : NSRange(location: range.location, length: replacement.utf16.count)
        return (range, replacement, updated)
    }

    static func continueList(_ text: String, selection: NSRange) -> MarkdownEdit? {
        guard selection.length == 0 else { return nil }
        let source = text as NSString
        var start = 0, end = 0, contentsEnd = 0
        source.getLineStart(&start, end:&end, contentsEnd:&contentsEnd, for:selection)
        guard selection.location == contentsEnd else { return nil }
        let range = NSRange(location:start,length:contentsEnd-start)
        let row = source.substring(with:range)
        let line = Line(0,row)
        let marker: String
        switch line.format {
        case .task: marker = "- [ ] "
        case .bullet: marker = "- "
        case .numbered:
            guard let bullet = line.bullet, let number = Int(bullet.dropLast()), number < Int.max else { return nil }
            marker = "\(number + 1)\(bullet.suffix(1)) "
        default: return nil
        }
        if line.body.isEmpty { return (range, "", NSRange(location:start,length:0)) }
        let newline = contentsEnd < end ? source.substring(with:NSRange(location:contentsEnd,length:end-contentsEnd))
            : String(text.last(where: \.isNewline) ?? "\n")
        let replacement = newline + row.prefix(while: \.isWhitespace) + marker
        return (selection, replacement, NSRange(location:contentsEnd+replacement.utf16.count,length:0))
    }
}

struct Note: Identifiable, Codable, Equatable {
    var id = UUID()
    var text = ""
    var style = PaperStyle()
    var origin: CGPoint = .zero
    var manual: Lane = .memo
    var sample = false
    var rows: [Substring] { text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) }
    var lines: [Line] { rows.enumerated().map { Line($0.offset, String($0.element)) } }
    var progress: (done: Int, total: Int) {
        let states = lines.compactMap(\.checked)
        return (states.filter { $0 }.count, states.count)
    }
    mutating func toggle(_ index: Int) {
        let lines = rows
        guard lines.indices.contains(index), let match = lines[index].firstMatch(of: Line.task) else { return }
        let mark = match.1
        text.replaceSubrange(mark.startIndex..<mark.endIndex, with: mark == " " ? "x" : " ")
    }
}

struct Library: Codable, Equatable {
    var notes: [Note] = []   // Back to front.
    var defaults = PaperStyle()
    var openStyles = true
    private enum CodingKeys: String, CodingKey {
        case notes, defaults, shareSpaces
        case openStyles = "openBoard" // Keep the existing launch preference on disk.
    }
    var shareSpaces = true
}

struct LibraryFile {
    let url: URL
    func read() throws -> Library? {
        do { return try JSONDecoder().decode(Library.self, from: Data(contentsOf: url)) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }
    func write(_ library: Library) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: url, options: .atomic)
    }
}

func clamped(_ point: CGPoint, size: CGSize, in rect: CGRect) -> CGPoint {
    CGPoint(x: max(rect.minX, min(point.x, rect.maxX - size.width)),
            y: max(rect.minY, min(point.y, rect.maxY - size.height)))
}
