import AppKit
import LaunchLensCore
import SwiftUI

struct MenuContentView: View {
    let model: AppModel

    var body: some View {
        ForEach(model.visibleReports, id: \.label) { report in
            Text("\(report.status.symbol) \(report.label)")
        }
        Divider()
        Button("Quit LaunchLens") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
