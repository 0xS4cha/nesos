import AppKit
import NesosKit
import os
import Sparkle

/// Shows Sparkle's updates in the island instead of its own windows.
@Observable
final class UpdatesModel: NSObject {
    enum Status: Equatable {
        case idle, checking, upToDate
        case available(Release)
        case downloading(Release?, Double?)
        case preparing(Release?, Double)
        case installing(Release?)
        case failed(String)
        /// The app on disk is not the one that runs. macOS lets no update through until it opens again.
        case replaced
    }

    private(set) var status = Status.idle
    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored private var updater: SPUUpdater?
    @ObservationIgnored private var release: Release?
    @ObservationIgnored private var choose: ((SPUUserUpdateChoice) -> Void)?
    @ObservationIgnored private var cancelDownload: (() -> Void)?
    @ObservationIgnored private var expected: UInt64 = 0
    @ObservationIgnored private var received: UInt64 = 0
    @ObservationIgnored private var stamp: FileStamp?
    private static let logger = Logger(subsystem: "app.nesos", category: "updates")

    static let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    var isBusy: Bool {
        switch status {
        case .checking, .downloading, .preparing, .installing: true
        case .idle, .upToDate, .available, .failed, .replaced: false
        }
    }

    func start() {
        guard updater == nil, AppLocation.isBundled else { return }
        stamp = FileStamp(Bundle.main.executableURL)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        do {
            try updater.start()
            self.updater = updater
        } catch {
            Self.logger.error("Sparkle did not start: \(String(describing: error), privacy: .public)")
            status = .failed(error.localizedDescription)
        }
    }

    func check(manual: Bool) {
        guard let updater else {
            if manual { status = .failed(String(localized: "Only the Nesos app can update itself.")) }
            return
        }
        if isReplaced {
            if manual { showReplaced() }
        } else if manual, case .available = status {
            present(opening: true)
        } else if manual {
            updater.checkForUpdates()
        } else if !updater.sessionInProgress {
            updater.checkForUpdatesInBackground()
        }
    }

    func install() {
        if choose == nil { return check(manual: true) }
        if isReplaced {
            answer(.dismiss)
            return showReplaced()
        }
        present(opening: true)
        answer(.install)
    }

    func reopen() { AppLocation.reopen() }

    private var isReplaced: Bool { FileStamp.isReplaced(Bundle.main.executableURL, since: stamp) }

    private func showReplaced() {
        status = .replaced
        present(opening: true)
    }

    func later() { answer(.dismiss) }
    func skip() { answer(.skip) }

    func cancel() {
        cancelDownload?()
        cancelDownload = nil
    }

    func openPage() {
        let latest = URL(string: "https://github.com/0xS4cha/nesos/releases/latest")!
        NSWorkspace.shared.open(release?.page ?? latest)
    }

    func close() {
        context?.dismiss("update")
        context?.collapseIfIdle()
    }

    private func answer(_ choice: SPUUserUpdateChoice) {
        if choice != .install {
            close()
            status = .idle
        }
        guard let choose else { return }
        self.choose = nil
        choose(choice)
    }

    private func present(opening: Bool = false) {
        context?.present(.update(self))
        if opening { context?.expand(on: "update") }
    }

    private func fail(_ error: any Error) {
        Self.logger.error("Update failed: \(String(describing: error), privacy: .public)")
        let wasInstalling = switch status {
        case .downloading, .preparing, .installing: true
        default: false
        }
        if wasInstalling, isReplaced { return showReplaced() }
        status = .failed(error.localizedDescription)
        if wasInstalling { present(opening: true) }
    }
}

extension UpdatesModel: SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        status = .checking
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let release = Release(item)
        self.release = release
        if item.isInformationOnlyUpdate {
            choose = { [weak self] choice in
                if choice == .install { self?.openPage() }
                self?.close()
                reply(choice == .skip ? .skip : .dismiss)
            }
        } else {
            choose = reply
        }
        status = .available(release)
        present(opening: state.userInitiated)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        status = .upToDate
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        fail(error)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        cancelDownload = cancellation
        expected = 0
        received = 0
        status = .downloading(release, nil)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expected = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        status = .downloading(release, expected > 0 ? min(Double(received) / Double(expected), 1) : nil)
    }

    func showDownloadDidStartExtractingUpdate() {
        cancelDownload = nil
        status = .preparing(release, 0)
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        status = .preparing(release, progress)
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        status = .installing(release)
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        status = .installing(release)
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func showUpdateInFocus() {
        present(opening: true)
    }

    func dismissUpdateInstallation() {
        choose = nil
        cancelDownload = nil
        if case .failed = status { return }
        if status == .replaced { return }
        close()
        if isBusy { status = .idle }
    }
}

extension UpdatesModel: SPUUpdaterDelegate {
    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        status = .upToDate
    }
}
