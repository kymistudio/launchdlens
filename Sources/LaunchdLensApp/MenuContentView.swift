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
        if report.isHandled {
            return "\(report.symbol) \(report.label) — \(report.statusText)"
        }
        var text = "\(report.status.symbol) \(report.label)"
        if let hint = report.hint { text += " — \(hint.short)" }
        return text
    }

    private var info: JobInfo { model.jobInfo(for: report) }

    private var hasLog: Bool {
        guard let path = JobActions.logPath(for: report.definition) else { return false }
        return FileManager.default.fileExists(atPath: path)
    }

    var body: some View {
        Menu {
            ForEach(info.lines, id: \.self) { line in
                Text(line).disabled(true)
            }
            Divider()
            if let hint = report.hint {
                Text(hint.full).disabled(true)
                Divider()
            }
            Button("Open Log") { MenuActions.openLog(report) }
                .disabled(!hasLog)
            Button("Reveal plist in Finder") { MenuActions.reveal(report) }
            Button("Copy launchctl print command") { MenuActions.copyPrintCommand(report, uid: model.uid) }
            if report.isHandled {
                Button("Unmark Handled") { MenuActions.setHandled(report, handled: false, model: model) }
            } else if report.status.isFailing {
                Button("Mark as Handled") { MenuActions.setHandled(report, handled: true, model: model) }
            }
            Divider()
            Button("Run Now…") { MenuActions.runNow(report, model: model) }
            Divider()
            Button("Remove…") { MenuActions.remove(report, model: model) }
        } label: {
            Text(title).foregroundStyle(report.isHandled ? Color.secondary : Color.primary)
        }
    }
}
