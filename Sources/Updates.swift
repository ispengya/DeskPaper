import SwiftUI
import Sparkle

@MainActor final class UpdateChecker: NSObject, ObservableObject, SPUUpdaterDelegate {
    enum Status: Equatable {
        case idle, checking, current, available(String), failed
    }
    let installed = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
    @Published private(set) var status = Status.idle
    private lazy var controller = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:self,userDriverDelegate:nil)
    private var started = false
    var hasUpdate: Bool {
        if case .available = status { return true }
        return false
    }

    // Probe silently. Sparkle only presents its download and installation UI
    // after the user explicitly chooses to update.
    func check() {
        let updater = controller.updater
        guard !updater.sessionInProgress else { return }
        if !started {
            do { try updater.start(); started = true }
            catch { status = .failed; return }
        }
        status = .checking
        updater.checkForUpdateInformation()
    }
    func offerUpdate() {
        guard hasUpdate, controller.updater.canCheckForUpdates else { return }
        controller.checkForUpdates(nil)
    }
    func updater(_ updater:SPUUpdater, didFindValidUpdate item:SUAppcastItem) {
        status = .available(item.displayVersionString)
    }
    func updaterDidNotFindUpdate(_ updater:SPUUpdater, error:Error) { status = .current }
    func updater(_ updater:SPUUpdater, didFinishUpdateCycleFor updateCheck:SPUUpdateCheck, error:Error?) {
        if status == .checking { status = error == nil ? .current : .failed }
    }
}
