import AppKit
import LaunchdLensCore
import SwiftUI

@main
struct LaunchdLensApp: App {
    private let model: AppModel

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let model = AppModel()
        FailureNotifier.requestAuthorization()
        model.start()
        self.model = model
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            Image(nsImage: StatusIconRenderer.image(failing: model.failingCount))
                .accessibilityLabel(StatusIconRenderer.accessibilityLabel(failing: model.failingCount))
        }
        .menuBarExtraStyle(.menu)
    }
}
