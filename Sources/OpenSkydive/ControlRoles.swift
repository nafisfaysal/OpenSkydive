import ApplicationServices
import Foundation

/// A role is a hint for the local planner, never an action or a new target.
/// Only read the role at an existing label. Never read field values or titles.
enum ControlRole: String {
    case button = "button"
    case field = "text field"
    case text = "static text"
    case link = "link"
    case menu = "menu item"
    case checkbox = "checkbox"

    init?(accessibility: String) {
        switch accessibility {
        case "AXButton", "AXPopUpButton", "AXRadioButton": self = .button
        case "AXTextField", "AXTextArea", "AXComboBox": self = .field
        case "AXStaticText": self = .text
        case "AXLink": self = .link
        case "AXMenuItem", "AXMenuBarItem": self = .menu
        case "AXCheckBox": self = .checkbox
        default: return nil
        }
    }

    static func labels(for scene: Scene) -> [Target] {
        guard scene.allowsRoleLookup, scene.pid > 1, AXIsProcessTrusted() else { return scene.targets }
        let app = AXUIElementCreateApplication(scene.pid)
        AXUIElementSetMessagingTimeout(app, 0.02)
        return annotated(scene) { center in
            var element: AXUIElement?
            guard AXUIElementCopyElementAtPosition(app, Float(center.x), Float(center.y), &element) == .success,
                let element
            else { return nil }
            var owner: pid_t = 0
            guard AXUIElementGetPid(element, &owner) == .success, owner == scene.pid else { return nil }
            AXUIElementSetMessagingTimeout(element, 0.02)
            guard let name = Focus.attribute(element, kAXRoleAttribute) as? String else { return nil }
            return ControlRole(accessibility: name)
        }
    }

    static func annotated(
        _ scene: Scene, now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        lookup: (CGPoint) -> ControlRole?
    ) -> [Target] {
        var labels = scene.targets
        let deadline = now() + 0.045
        for i in labels.indices.prefix(24) {
            guard !Task.isCancelled, now() < deadline else { break }
            let point = labels[i].center
            if labels[i].role == nil, scene.bounds.contains(point) { labels[i].role = lookup(point) }
        }
        return labels
    }
}
