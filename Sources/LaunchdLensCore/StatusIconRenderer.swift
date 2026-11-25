import AppKit

/// Menu bar icon: the `checklist` SF Symbol. Healthy = template image (follows the
/// menu bar color). Failing = non-template composite with a red count badge; the
/// symbol is drawn with `.labelColor` inside the drawing handler so AppKit resolves
/// it for whatever appearance is drawing (light/dark menu bar).
public enum StatusIconRenderer {
    public static func accessibilityLabel(failing: Int) -> String {
        switch failing {
        case ..<1: return "LaunchdLens: no failing jobs"
        case 1: return "LaunchdLens: 1 failing job"
        default: return "LaunchdLens: \(failing) failing jobs"
        }
    }

    public static func image(failing: Int) -> NSImage {
        guard failing > 0 else {
            let image = NSImage(systemSymbolName: "checklist", accessibilityDescription: nil)
                ?? NSImage(size: NSSize(width: 18, height: 18))
            image.isTemplate = true
            return image
        }

        let text = failing > 9 ? "9+" : String(failing)
        let size = NSSize(width: 26, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            // Created inside the handler: NSImage is not Sendable.
            if let symbol = NSImage(systemSymbolName: "checklist", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.labelColor])) {
                symbol.draw(in: NSRect(x: 0, y: 1, width: 18, height: 16))
            }
            let diameter: CGFloat = 12
            let badge = NSRect(x: rect.width - diameter, y: rect.height - diameter, width: diameter, height: diameter)
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: badge).fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 8, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
            let textSize = (text as NSString).size(withAttributes: attributes)
            (text as NSString).draw(
                at: NSPoint(x: badge.midX - textSize.width / 2, y: badge.midY - textSize.height / 2),
                withAttributes: attributes)
            return true
        }
        image.isTemplate = false
        return image
    }
}
