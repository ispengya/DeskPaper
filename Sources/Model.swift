import CoreGraphics
import Foundation

enum Lane: String, CaseIterable, Codable, Identifiable {
    case todo = "待办", active = "进行中", done = "已完成", memo = "随记"
    var id: Self { self }
}

enum SheetShape: String, CaseIterable, Codable {
    case square = "方形", strip = "长条", circle = "圆形", torn = "撕边"
    var size: CGSize {
        switch self {
        case .square: return CGSize(width: 284, height: 284)
        case .strip: return CGSize(width: 348, height: 146)
        case .circle: return CGSize(width: 272, height: 272)
        case .torn: return CGSize(width: 282, height: 312)
        }
    }
}

enum Tint: String, Codable, CaseIterable {
    case lemon = "奶黄", peach = "樱粉", blue = "雾蓝", green = "浅绿", violet = "淡紫", cream = "米白"
    var hex: Int {
        switch self {
        case .lemon: return 0xFFE79B
        case .peach: return 0xFFCFC7
        case .blue: return 0xC6E5FB
        case .green: return 0xD9EDB4
        case .violet: return 0xE3D7FF
        case .cream: return 0xFFF0D6
        }
    }
}
enum Typeface: String, Codable, CaseIterable {
    case pen = "手写体", system = "系统字体", song = "宋体", kai = "楷体", mono = "等宽字体"
}

enum Fastener: String, Codable, CaseIterable {
    case tape = "胶带", pin = "图钉", clip = "回形针", none = "无"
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
    var ruled: Bool?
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
    private enum LegacyKey: CodingKey { case tape }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        shape = try values.decode(SheetShape.self, forKey:.shape)
        tint = try values.decode(Tint.self, forKey:.tint)
        face = try values.decode(Typeface.self, forKey:.face)
        size = try values.decode(Double.self, forKey:.size)
        ink = try values.decode(Int.self, forKey:.ink)
        shadow = try values.decode(Bool.self, forKey:.shadow)
        sketch = try values.decodeIfPresent(Sketch.self, forKey:.sketch)
        ruled = try values.decodeIfPresent(Bool.self, forKey:.ruled)
        if let selection = try values.decodeIfPresent(Fastener.self, forKey:.fastener) {
            fastener = selection
        } else {
            let legacy = try decoder.container(keyedBy: LegacyKey.self)
            fastener = try legacy.decode(Bool.self, forKey:.tape) ? .tape : .none
        }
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
        } else if let m = string.firstMatch(of: /^(#{1,6})\s+/) {
            heading = m.1.count
            body.removeFirst(m.0.count)
        } else if let m = string.firstMatch(of: /^\s*([-+*]|[0-9]+[.)])\s+/) {
            bullet = m.1.count == 1 ? "•" : String(m.1)
            body.removeFirst(m.0.count)
        }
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
    var lane: Lane {
        let p = progress
        if p.total == 0 { return manual }
        return p.done == 0 ? .todo : p.total == p.done ? .done : .active
    }
    mutating func toggle(_ index: Int) {
        let lines = rows
        guard lines.indices.contains(index), let match = lines[index].firstMatch(of: Line.task) else { return }
        let mark = match.1
        text.replaceSubrange(mark.startIndex..<mark.endIndex, with: mark == " " ? "x" : " ")
    }
}

struct Library: Codable, Equatable {
    var notes: [Note] = []   // Back to front, independently of board lanes.
    var defaults = PaperStyle()
    var openBoard = true
    var shareSpaces = true

    static func examples(in rect: CGRect) -> Library {
        func demo(_ text: String, _ style: PaperStyle, _ x: CGFloat, _ y: CGFloat, _ lane: Lane = .memo) -> Note {
            let size = style.shape.size
            let origin = CGPoint(x: rect.minX + x * (rect.width - size.width),
                                 y: rect.maxY - size.height - y * (rect.height - size.height))
            return Note(text: text, style: style, origin: origin, manual: lane, sample: true)
        }
        return Library(notes: [
            demo("# 今天要做的事\n- [x] 整理照片\n- [ ] 寄明信片\n- [ ] 下班前去 **花店**", .init(), 0.04, 0.08),
            demo("下班记得取快递！", .init(shape: .strip, tint: .peach, size: 24, fastener:.none), 0.16, 0.37, .todo),
            demo("# 周末计划\n- [ ] 去海边骑车\n- [ ] 带上相机和水", .init(tint: .blue, size: 21, sketch:.bicycle, ruled:true), 0.91, 0.06),
            demo("# 早晨清单\n- [x] 浇花\n- [x] 晨跑", .init(tint: .green, size:22), 0.77, 0.66),
            demo("Slow morning", .init(shape: .torn, tint: .cream, size: 25, sketch:.coffee), 0.95, 0.83),
            demo("# 旅行准备\n- [x] 订车票\n- [ ] 收拾行李", .init(tint:.violet, size:21), 0.06, 0.78),
            demo("还书", .init(shape:.strip, size:24, fastener:.none), 0.52, 0.81, .done)
        ])
    }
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
