import AppKit
import Testing
@testable import LaunchLensCore

@Test func accessibilityLabels() {
    #expect(StatusIconRenderer.accessibilityLabel(failing: 0) == "LaunchLens: no failing jobs")
    #expect(StatusIconRenderer.accessibilityLabel(failing: 1) == "LaunchLens: 1 failing job")
    #expect(StatusIconRenderer.accessibilityLabel(failing: 3) == "LaunchLens: 3 failing jobs")
}

@Test func healthyIconIsATemplate() {
    let image = StatusIconRenderer.image(failing: 0)
    #expect(image.isTemplate)
    #expect(image.size.width > 0 && image.size.height > 0)
}

@Test func failingIconIsColoredAndWiderForTheBadge() {
    let healthy = StatusIconRenderer.image(failing: 0)
    let failing = StatusIconRenderer.image(failing: 2)
    #expect(!failing.isTemplate)
    #expect(failing.size.width >= healthy.size.width)
    // The drawing handler must actually run without crashing (also for the "9+" case).
    #expect(failing.tiffRepresentation != nil)
    #expect(StatusIconRenderer.image(failing: 12).tiffRepresentation != nil)
}
