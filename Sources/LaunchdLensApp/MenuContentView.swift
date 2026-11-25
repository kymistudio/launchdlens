import AppKit
import LaunchdLensCore
import SwiftUI

struct MenuContentView: View {
    let model: AppModel

    var body: some View {
        if model.visibleReports.isEmpty {
            Text("No LaunchAgents found").disabled(true)
        }
        ForEach(model.visibleReports, id: \.definition.plistPath) { report in
            JobMenu(report: report, model: model)
        }
        Divider()
        Button("Refresh") { Task { await model.refresh() } }
            .keyboardShortcut("r")
        Toggle(
            model.hiddenVendorCount > 0
                ? "Show vendor jobs (\(model.hiddenVendorCount) hidden)" : "Show vendor jobs",
            isOn: Binding(get: { model.showVendor }, set: { model.showVendor = $0 }))
        Divider()
        Button("Quit LaunchdLens") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private struct JobMenu: View {
    let report: JobReport
    let model: AppModel

    private var title: String {
        var text = "\(report.status.symbol) \(report.label)"
        if let hint = report.hint { text += " — \(hint.short)" }
        return text
    }

    private var hasLog: Bool {
        guard let path = JobActions.logPath(for: report.definition) else { return false }
        return FileManager.default.fileExists(atPath: path)
    }

    var body: some View {
        Menu(title) {
            if let hint = report.hint {
                Text(hint.full).disabled(true)
                Divider()
            }
            Button("Open Log") { MenuActions.openLog(report) }
                .disabled(!hasLog)
            Button("Reveal plist in Finder") { MenuActions.reveal(report) }
            Button("Copy launchctl print command") { MenuActions.copyPrintCommand(report, uid: model.uid) }
            Divider()
            Button("Run Now…") { MenuActions.runNow(report, model: model) }
            Divider()
            Button("Remove…") { MenuActions.remove(report, model: model) }
        }
    }
}
