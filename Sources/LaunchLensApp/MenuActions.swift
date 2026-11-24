import AppKit
import LaunchLensCore

@MainActor
enum MenuActions {
    static func openLog(_ report: JobReport) {
        guard let path = JobActions.logPath(for: report.definition) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    static func reveal(_ report: JobReport) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: report.definition.plistPath)])
    }

    static func copyPrintCommand(_ report: JobReport, uid: Int) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(JobActions.printCommand(label: report.label, uid: uid), forType: .string)
    }

    /// The only mutating action in LaunchLens. Always confirmed first.
    static func runNow(_ report: JobReport, model: AppModel) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Run \(report.label) now?"
        alert.informativeText = JobActions.confirmationText(for: report.label)
        // Cancel is the default button (Return and Escape both cancel). Run Now is
        // clickable but has no key equivalent, so it runs only on an explicit click.
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\r"
        let run = alert.addButton(withTitle: "Run Now")
        run.keyEquivalent = ""
        guard alert.runModal() == .alertSecondButtonReturn else { return }

        let arguments = JobActions.kickstartArguments(label: report.label, uid: model.uid)
        let label = report.label
        Task {
            let result = await Task.detached {
                ProcessCommandRunner(mergeStderr: true).run("/bin/launchctl", arguments)
            }.value
            if let message = JobActions.kickstartFailureMessage(label: label, result: result) {
                NSApplication.shared.activate(ignoringOtherApps: true)
                let failure = NSAlert()
                failure.alertStyle = .informational
                failure.messageText = "Run Now failed"
                failure.informativeText = message
                failure.addButton(withTitle: "OK")
                failure.runModal()
            }
            await model.refresh()
        }
    }
}
