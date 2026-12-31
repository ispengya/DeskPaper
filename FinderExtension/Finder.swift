import FinderSync

@objc(DeskPaperFinder)
final class DeskPaperFinder: FIFinderSync {
    private let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
    private var point = CGPoint.zero
    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [desktop]
    }
    override func menu(for kind: FIMenuKind) -> NSMenu? {
        guard kind == .contextualMenuForContainer,
              FIFinderSyncController.default().targetedURL()?.standardizedFileURL.path == desktop.standardizedFileURL.path
        else { return nil }
        point = NSEvent.mouseLocation
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "新建便利贴", action: #selector(create), keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName:"note.text.badge.plus",accessibilityDescription:nil)
        return menu
    }
    @objc private func create() {
        guard let url = URL(string:"deskpaper://new?x=\(Int(point.x))&y=\(Int(point.y))") else { return }
        NSWorkspace.shared.open(url)
    }
}
