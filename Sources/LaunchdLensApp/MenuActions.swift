import AppKit
import LaunchdLensCore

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

    /// Not destructive (only touches LaunchdLens's own history file), so no confirmation.
    static func setHandled(_ report: JobReport, handled: Bool, model: AppModel) {
        Task { await model.setHandled(report, handled: handled) }
    }

    /// The only mutating action in LaunchdLens. Always confirmed first.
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

    /// Destructive: unloads the job and moves its plist to the Trash. Always confirmed first.
    static func remove(_ report: JobReport, model: AppModel) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Remove \(report.label)?"
        alert.informativeText = JobActions.removalConfirmationText(for: report.definition, uid: model.uid)
        // Cancel is the default button; Remove has no key equivalent and runs only on an explicit click.
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\r"
        let removeButton = alert.addButton(withTitle: "Remove")
        removeButton.keyEquivalent = ""
        removeButton.hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }

        let remover = JobRemover(runner: ProcessCommandRunner(mergeStderr: true),
                                 trasher: FileManagerTrasher(),
                                 agentsDirectory: model.agentsDirectory)
        let uid = model.uid
        Task {
            let outcome = await Task.detached { remover.remove(report, uid: uid) }.value
            if let message = outcome.message {
                NSApplication.shared.activate(ignoringOtherApps: true)
                let failure = NSAlert()
                failure.alertStyle = .informational
                failure.messageText = "Remove failed"
                failure.informativeText = message
                failure.addButton(withTitle: "OK")
                failure.runModal()
            }
            await model.refresh()
        }
    }
}
