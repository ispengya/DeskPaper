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
    let store: Workspace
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
    let store: Workspace
    let note: Note
    @ViewState private var hover = false
    var body: some View {
        let progress = note.progress
        let curl = note.curl
        var card = note.style
        card.shape = note.style.shape == .torn ? .torn : .square
        return VStack(alignment:.leading,spacing:11) {
            MarkdownBody(note:note,compact:true) { row in store.change(note.id) { $0.toggle(row) } }
            if progress.done > 0 {
                HStack(spacing:10) {
                    GeometryReader { proxy in
                        Capsule().fill(.black.opacity(0.05)).overlay(Capsule().stroke(.black.opacity(0.24),lineWidth:1))
                        Capsule().fill(LinearGradient(colors:[Color(rgb:0x53A839),Color(rgb:0x70C850)],startPoint:.top,endPoint:.bottom))
                            .frame(width:proxy.size.width * CGFloat(progress.done) / CGFloat(progress.total))
                    }.frame(height:11)
                    Text("\(progress.done)/\(progress.total)").font(.system(size:15,weight:.medium).monospacedDigit())
                }.foregroundStyle(Color(rgb:note.style.ink).opacity(0.72))

            }
        }
        .padding(.horizontal,20)
        .padding(.top,(card.fastener == .none ? 22 : 24) + (curl.corner == .upper ? curl.clearance : 0))
        .padding(.bottom,20 + curl.bottomInset)
        .frame(minHeight:100)
        .background(Paper(style:card,curl:curl,compact:true))
        .coordinateSpace(.named(PaperRelief.space))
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
    let store: Workspace
    let lane: Lane
    let notes: [Note]
    @ViewState private var targeted = false
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:9) {
                Circle().fill(lane.color.gradient).frame(width:15,height:15)
                Text(lane.rawValue).font(.system(size:18,weight:.semibold))
                Text(String(notes.count)).font(.system(size:15,weight:.semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal,10).padding(.vertical,3).background(.primary.opacity(0.07),in:Capsule())
            }.padding(.horizontal,16).padding(.top,15).padding(.bottom,6)
            ScrollView {
                LazyVStack(spacing:20) {
                    ForEach(notes) { n in
                        if n.progress.total == 0 { BoardCard(store:store,note:n).draggable(n.id.uuidString) }
                        else { BoardCard(store:store,note:n) }
                    }
                }.padding(.horizontal,14).padding(.vertical,21)
            }.scrollIndicators(.hidden)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(RoundedRectangle(cornerRadius:16).fill(targeted ? lane.color.opacity(0.12) : Color.white.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(targeted ? lane.color : .primary.opacity(0.115),lineWidth:1))
        .dropDestination(for:String.self) { strings,_ in
            guard let first = strings.first, let id = UUID(uuidString:first), store.note(id)?.progress.total == 0 else { return false }
            store.change(id) { $0.manual = lane }
            return true
        } isTargeted: { targeted = $0 }
    }
}

struct Dashboard: View {
    @ObservedObject var store: Workspace
    private var query: String { store.search }
    var body: some View {
        let notes = store.library.notes.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
        VStack(spacing:20) {
            HStack(spacing:12) {
                Text("全部便签").font(.system(size:24,weight:.bold))
                Text("共 \(notes.count) 张").font(.system(size:16)).foregroundStyle(.secondary)
                Spacer()
                if !store.deleted.isEmpty {
                    Button { store.undoRemoval() } label:{ Label("撤销移除",systemImage:"arrow.uturn.backward") }.buttonStyle(.borderless)
                }
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索便签",text:$store.search).textFieldStyle(.plain)
                    if !query.isEmpty { Button { store.search = "" } label:{ Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                }.font(.system(size:15)).padding(.horizontal,10).frame(width:245,height:32).background(.white.opacity(0.5),in:RoundedRectangle(cornerRadius:9)).overlay(RoundedRectangle(cornerRadius:9).stroke(.black.opacity(0.15)))
            }
            HStack(spacing:12) {
                ForEach(Lane.allCases) { lane in
                    Column(store:store,lane:lane,notes:notes.filter { $0.lane == lane })
                }
            }.overlay {
                if notes.isEmpty { Text(query.isEmpty ? "点击右上角的「新建便签」开始记录" : "没有匹配的便签").foregroundStyle(.secondary) }
            }
        }.padding(.horizontal,22).padding(.vertical,17).background(Color(rgb:0xF8F6F5))
    }
}
