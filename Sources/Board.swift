import SwiftUI
import FinderSync

extension Lane {
    var color: Color {
        switch self {
        case .todo: return Color(rgb:0x88929D)
        case .active: return .blue
        case .done: return Color(rgb:0x43AB6B)
        case .memo: return Color(rgb:0xA088DA)
        }
    }
}

struct NoteActions: View {
    @ObservedObject var store: Workspace
    let note: Note
    var body: some View {
        Button("编辑原文") { store.edit(note.id) }
        Button("便签样式…") { store.show(1,for:note.id) }
        if note.progress.total == 0 {
            Menu("移到") {
                ForEach(Lane.allCases) { lane in
                    Button(lane.rawValue) { store.change(note.id) { $0.manual = lane } }.disabled(note.manual == lane)
                }
            }
        }
        Divider()
        Button("新建便利贴") { store.create() }
        Button("移除便签",role:.destructive) { store.remove([note.id]) }
    }
}

struct BoardCard: View {
    @ObservedObject var store: Workspace
    let note: Note
    @ViewState private var hover = false
    var body: some View {
        let progress = note.progress
        var card = note.style
        card.shape = note.style.shape == .torn ? .torn : .square
        return VStack(alignment:.leading,spacing:15) {
            MarkdownBody(note:note,compact:true) { row in store.change(note.id) { $0.toggle(row) } }
            if progress.total > 0 {
                HStack(spacing:10) {
                    ProgressView(value:Double(progress.done),total:Double(progress.total)).tint(Color(rgb:0x51965D))
                    Text("\(progress.done)/\(progress.total)").font(.caption.monospacedDigit().weight(.medium))
                }.foregroundStyle(Color(rgb:note.style.ink).opacity(0.72))
            } else if note.lane == .done {
                Label("已完成",systemImage:"checkmark.circle.fill").font(.caption).foregroundStyle(Color(rgb:0x387445))
            }
        }
        .padding(.horizontal,17).padding(.top,29).padding(.bottom,22)
        .background(Paper(style:card,compact:true))
        .contentShape(Rectangle())
        .onTapGesture { store.edit(note.id) }
        .overlay(alignment:.topTrailing) {
            if hover {
                Menu { NoteActions(store:store,note:note) } label: {
                    Image(systemName:"ellipsis").frame(width:24,height:18)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(5)
            }
        }
        .contextMenu { NoteActions(store:store,note:note) }
        .onHover { hover = $0 }.environment(\.colorScheme,.light)
    }
}

struct Column: View {
    @ObservedObject var store: Workspace
    let lane: Lane
    let notes: [Note]
    @ViewState private var targeted = false
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:9) {
                Circle().fill(lane.color).frame(width:10,height:10)
                Text(lane.rawValue).font(.system(size:16,weight:.semibold))
                Text(String(notes.count)).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    .padding(.horizontal,8).padding(.vertical,2).background(.primary.opacity(0.07),in:Capsule())
            }.padding(.horizontal,16).padding(.top,15).padding(.bottom,6)
            ScrollView {
                LazyVStack(spacing:24) {
                    ForEach(notes) { n in
                        if n.progress.total == 0 { BoardCard(store:store,note:n).draggable(n.id.uuidString) }
                        else { BoardCard(store:store,note:n) }
                    }
                }.padding(.horizontal,13).padding(.vertical,17)
            }.scrollIndicators(.hidden)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(RoundedRectangle(cornerRadius:16).fill(lane.color.opacity(targeted ? 0.12 : 0.042)))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(targeted ? lane.color : .primary.opacity(0.085),lineWidth:1))
        .dropDestination(for:String.self) { strings,_ in
            guard let first = strings.first, let id = UUID(uuidString:first), store.note(id)?.progress.total == 0 else { return false }
            store.change(id) { $0.manual = lane }
            return true
        } isTargeted: { targeted = $0 }
    }
}

struct Dashboard: View {
    @ObservedObject var store: Workspace
    @ViewState private var query = ""
    var body: some View {
        let notes = store.library.notes.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
        VStack(spacing:20) {
            HStack(spacing:12) {
                Text("全部便签").font(.system(size:24,weight:.bold))
                Text("共 \(notes.count) 张").foregroundStyle(.secondary)
                Spacer()
                if !store.deleted.isEmpty {
                    Button { store.undoRemoval() } label:{ Label("撤销移除",systemImage:"arrow.uturn.backward") }.buttonStyle(.borderless)
                }
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索便签",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty { Button { query = "" } label:{ Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                }.padding(8).frame(width:210).background(.quaternary.opacity(0.65),in:RoundedRectangle(cornerRadius:9))
            }
            HStack(spacing:14) {
                ForEach(Lane.allCases) { lane in
                    Column(store:store,lane:lane,notes:notes.filter { $0.lane == lane })
                }
            }.overlay {
                if notes.isEmpty { Text(query.isEmpty ? "点击右上角的「新建便签」开始记录" : "没有匹配的便签").foregroundStyle(.secondary) }
            }
            HStack {
                Label("点击纸面编辑 · 勾选清单自动更新进度 · 拖动普通便签切换分栏",systemImage:"lightbulb")
                Spacer()
                if store.library.notes.contains(where: { $0.sample }) {
                    Button("移除示例便签") { store.remove(Set(store.library.notes.filter(\.sample).map(\.id))) }.buttonStyle(.borderless)
                }
            }.foregroundStyle(.secondary).font(.callout)
        }.padding(.horizontal,24).padding(.vertical,18)
    }
}
