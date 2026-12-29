import Sparkle
import UpdateFeature

/// Shows Sparkle’s steps in the notch instead of in windows.
@MainActor
final class UpdateDriver: NSObject, SPUUserDriver {
    private let module: UpdateModule
    private var expected: UInt64 = 0
    private var received: UInt64 = 0

    init(module: UpdateModule) { self.module = module }

    func show(_ request: SPUUpdatePermissionRequest) async -> SUUpdatePermissionResponse {
        // Only reads a public file. Nothing about this Mac is sent.
        SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false)
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { module.check() }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        module.offer(item.displayVersionString) { reply($0 ? .install : .dismiss) }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        module.reportCurrent()
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        module.reportFailure()
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expected = 0
        received = 0
        module.load(0)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) { expected = expectedContentLength }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        // The rest of the ring is for unpacking.
        if expected > 0 { module.load(Double(received) / Double(expected) * 0.85) }
    }

    func showDownloadDidStartExtractingUpdate() { module.load(0.85) }
    func showExtractionReceivedProgress(_ progress: Double) { module.load(0.85 + progress * 0.15) }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        Task {
            await module.install()
            reply(.install)
        }
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {}
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }

    func dismissUpdateInstallation() {
        // Leaves the last word on screen for its own time.
        if module.isBusy { module.end() }
    }
}
