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
        alert.addButton(withTitle: "Run Now")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let arguments = JobActions.kickstartArguments(label: report.label, uid: model.uid)
        Task {
            _ = await Task.detached { ProcessCommandRunner().run("/bin/launchctl", arguments) }.value
            await model.refresh()
        }
    }
}
