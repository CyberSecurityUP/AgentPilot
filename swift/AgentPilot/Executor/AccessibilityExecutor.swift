import Foundation
import ApplicationServices
import AppKit

/// Walks the macOS Accessibility tree and provides element interaction.
enum AccessibilityExecutor {

    struct UIElement: Encodable {
        let id: String          // path-based ID like "1234/AXWindow[0]/AXButton[Back]"
        let role: String        // AXRole (e.g. "AXButton", "AXTextField")
        let title: String       // AXTitle or AXDescription
        let value: String?      // AXValue (for text fields, etc.)
        let position: Position?
        let size: Size?
        let isEnabled: Bool
        let isFocused: Bool
        let children: [UIElement]?

        struct Position: Encodable { let x: Double; let y: Double }
        struct Size: Encodable { let width: Double; let height: Double }

        enum CodingKeys: String, CodingKey {
            case id, role, title, value, position, size
            case isEnabled = "is_enabled"
            case isFocused = "is_focused"
            case children
        }
    }

    // MARK: - Snapshot Cache

    /// Cache of AXUIElement references keyed by path-based ID.
    private static var cachedElements: [String: AXUIElement] = [:]
    private static var cacheTimestamp: Date = .distantPast
    private static let cacheTimeout: TimeInterval = 10

    // MARK: - Errors

    enum AccessibilityError: LocalizedError {
        case cacheExpired
        case elementNotFound(String)
        case clickFailed(String)
        case eventCreationFailed
        case menuItemNotFound(String)
        case unknownClickType(String)

        var errorDescription: String? {
            switch self {
            case .cacheExpired:
                return "Element cache expired. Please re-fetch UI elements before clicking."
            case .elementNotFound(let id):
                return "Element not found in cache: \(id)"
            case .clickFailed(let reason):
                return "Click failed: \(reason)"
            case .eventCreationFailed:
                return "Failed to create CGEvent for mouse click"
            case .menuItemNotFound(let path):
                return "Menu item not found: \(path)"
            case .unknownClickType(let clickType):
                return "Unknown click type: \(clickType)"
            }
        }
    }

    // MARK: - List Elements

    /// Lists UI elements for the given app PID, up to maxDepth levels deep.
    static func listElements(pid: pid_t, maxDepth: Int = 3, maxElements: Int = 200) -> [UIElement] {
        // Clear and reset cache
        cachedElements.removeAll()
        cacheTimestamp = Date()

        let appElement = AXUIElementCreateApplication(pid)
        var elementCount = 0
        let results = walkChildren(
            of: appElement,
            parentPath: "\(pid)",
            depth: 0,
            maxDepth: maxDepth,
            maxElements: maxElements,
            elementCount: &elementCount
        )
        return results
    }

    /// Clicks an element by its ID (from a previous listElements call).
    static func click(elementId: String) throws -> Bool {
        // Check cache freshness
        guard Date().timeIntervalSince(cacheTimestamp) < cacheTimeout else {
            throw AccessibilityError.cacheExpired
        }

        guard let element = cachedElements[elementId] else {
            throw AccessibilityError.elementNotFound(elementId)
        }

        // Try AXPress action first
        let pressResult = AXUIElementPerformAction(element, kAXPressAction as CFString)
        if pressResult == .success {
            return true
        }

        // Fallback: CGEvent click at element center
        guard let center = elementCenter(element) else {
            throw AccessibilityError.clickFailed("Could not determine element position for fallback click")
        }

        try postMouseClick(at: center)
        return true
    }

    /// Clicks at a specific screen position.
    static func clickAtPosition(x: Double, y: Double) throws -> Bool {
        return try clickAtPosition(x: x, y: y, clickType: "left")
    }

    /// Clicks at a specific screen position with a given click type.
    static func clickAtPosition(x: Double, y: Double, clickType: String) throws -> Bool {
        let point = CGPoint(x: x, y: y)
        switch clickType.lowercased() {
        case "left":
            try postMouseClick(at: point)
        case "right":
            try postRightClick(at: point)
        case "double":
            try postDoubleClick(at: point)
        case "triple":
            try postTripleClick(at: point)
        default:
            throw AccessibilityError.unknownClickType(clickType)
        }
        return true
    }

    /// Clicks an element by ID with a specified click type.
    static func clickElement(elementId: String, clickType: String) throws -> Bool {
        guard Date().timeIntervalSince(cacheTimestamp) < cacheTimeout else {
            throw AccessibilityError.cacheExpired
        }

        guard let element = cachedElements[elementId] else {
            throw AccessibilityError.elementNotFound(elementId)
        }

        // For left clicks, try AXPress first
        if clickType.lowercased() == "left" {
            let pressResult = AXUIElementPerformAction(element, kAXPressAction as CFString)
            if pressResult == .success {
                return true
            }
        }

        // Fallback to CGEvent click at element center
        guard let center = elementCenter(element) else {
            throw AccessibilityError.clickFailed("Could not determine element position for fallback click")
        }

        return try clickAtPosition(x: Double(center.x), y: Double(center.y), clickType: clickType)
    }

    // MARK: - Right Click

    /// Posts a right-click (context menu click) at the specified screen position.
    static func postRightClick(at point: CGPoint) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        guard let mouseDown = CGEvent(mouseEventSource: source, mouseType: .rightMouseDown,
                                       mouseCursorPosition: point, mouseButton: .right),
              let mouseUp = CGEvent(mouseEventSource: source, mouseType: .rightMouseUp,
                                     mouseCursorPosition: point, mouseButton: .right) else {
            throw AccessibilityError.eventCreationFailed
        }

        mouseDown.post(tap: .cghidEventTap)
        mouseUp.post(tap: .cghidEventTap)
    }

    // MARK: - Double Click

    /// Posts a double-click at the specified screen position.
    static func postDoubleClick(at point: CGPoint) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        // First click (clickState = 1)
        guard let down1 = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                   mouseCursorPosition: point, mouseButton: .left),
              let up1 = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                                 mouseCursorPosition: point, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }
        down1.setIntegerValueField(.mouseEventClickState, value: 1)
        up1.setIntegerValueField(.mouseEventClickState, value: 1)
        down1.post(tap: .cghidEventTap)
        up1.post(tap: .cghidEventTap)

        // Second click (clickState = 2)
        guard let down2 = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                   mouseCursorPosition: point, mouseButton: .left),
              let up2 = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                                 mouseCursorPosition: point, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }
        down2.setIntegerValueField(.mouseEventClickState, value: 2)
        up2.setIntegerValueField(.mouseEventClickState, value: 2)
        down2.post(tap: .cghidEventTap)
        up2.post(tap: .cghidEventTap)
    }

    // MARK: - Triple Click

    /// Posts a triple-click at the specified screen position.
    static func postTripleClick(at point: CGPoint) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        for clickState in Int64(1)...Int64(3) {
            guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                      mouseCursorPosition: point, mouseButton: .left),
                  let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                                    mouseCursorPosition: point, mouseButton: .left) else {
                throw AccessibilityError.eventCreationFailed
            }
            down.setIntegerValueField(.mouseEventClickState, value: clickState)
            up.setIntegerValueField(.mouseEventClickState, value: clickState)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Scroll

    /// Scrolls by the given delta amounts, optionally at a specific position.
    static func scroll(deltaX: Int32, deltaY: Int32, x: Double?, y: Double?) throws {
        // Optionally move mouse to position first
        if let x = x, let y = y {
            try mouseMove(x: x, y: y)
            Thread.sleep(forTimeInterval: 0.05)
        }

        guard let scrollEvent = CGEvent(scrollWheelEvent2Source: nil,
                                          units: .pixel,
                                          wheelCount: 2,
                                          wheel1: deltaY,
                                          wheel2: deltaX,
                                          wheel3: 0) else {
            throw AccessibilityError.eventCreationFailed
        }
        scrollEvent.post(tap: CGEventTapLocation.cghidEventTap)
    }

    // MARK: - Mouse Move

    /// Moves the mouse cursor to the specified screen position.
    static func mouseMove(x: Double, y: Double) throws {
        let point = CGPoint(x: x, y: y)
        let source = CGEventSource(stateID: .hidSystemState)

        guard let moveEvent = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                       mouseCursorPosition: point, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }
        moveEvent.post(tap: .cghidEventTap)
    }

    // MARK: - Drag

    /// Drags from one position to another over the specified duration.
    static func drag(fromX: Double, fromY: Double, toX: Double, toY: Double, duration: Double) throws {
        let source = CGEventSource(stateID: .hidSystemState)
        let startPoint = CGPoint(x: fromX, y: fromY)
        let endPoint = CGPoint(x: toX, y: toY)

        // Mouse down at start
        guard let mouseDown = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                       mouseCursorPosition: startPoint, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }
        mouseDown.post(tap: .cghidEventTap)

        // Interpolated drag steps
        let steps = max(Int(duration * 60), 10)
        for i in 1...steps {
            let t = Double(i) / Double(steps)
            let currentX = fromX + (toX - fromX) * t
            let currentY = fromY + (toY - fromY) * t
            let currentPoint = CGPoint(x: currentX, y: currentY)

            guard let dragEvent = CGEvent(mouseEventSource: source, mouseType: .leftMouseDragged,
                                           mouseCursorPosition: currentPoint, mouseButton: .left) else {
                throw AccessibilityError.eventCreationFailed
            }
            dragEvent.post(tap: .cghidEventTap)

            if duration > 0 {
                Thread.sleep(forTimeInterval: duration / Double(steps))
            }
        }

        // Mouse up at end
        guard let mouseUp = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                                     mouseCursorPosition: endPoint, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }
        mouseUp.post(tap: .cghidEventTap)
    }

    // MARK: - Menu Click (Phase 5D)

    /// Clicks a menu item by path, e.g. "File > New".
    static func clickMenu(path: String) throws -> Bool {
        let components = path.split(separator: ">").map { $0.trimmingCharacters(in: .whitespaces) }
        guard !components.isEmpty else {
            throw AccessibilityError.menuItemNotFound(path)
        }

        // Get the frontmost application
        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            throw AccessibilityError.menuItemNotFound(path)
        }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)

        // Get the menu bar
        var menuBarRef: CFTypeRef?
        let menuBarResult = AXUIElementCopyAttributeValue(appElement, kAXMenuBarAttribute as CFString, &menuBarRef)
        guard menuBarResult == .success, let menuBar = menuBarRef else {
            throw AccessibilityError.menuItemNotFound(path)
        }

        var currentElement: AXUIElement = menuBar as! AXUIElement

        for component in components {
            // Get children of current element
            var childrenRef: CFTypeRef?
            let childResult = AXUIElementCopyAttributeValue(currentElement, kAXChildrenAttribute as CFString, &childrenRef)
            guard childResult == .success, let children = childrenRef as? [AXUIElement] else {
                throw AccessibilityError.menuItemNotFound(path)
            }

            var found = false
            for child in children {
                var titleRef: CFTypeRef?
                let titleResult = AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &titleRef)
                if titleResult == .success, let title = titleRef as? String, title == component {
                    // Check if this item has children (submenu)
                    var subChildrenRef: CFTypeRef?
                    let subResult = AXUIElementCopyAttributeValue(child, kAXChildrenAttribute as CFString, &subChildrenRef)
                    if subResult == .success, let subChildren = subChildrenRef as? [AXUIElement], !subChildren.isEmpty {
                        // Navigate into submenu
                        currentElement = subChildren[0]
                    } else {
                        currentElement = child
                    }
                    found = true
                    break
                }
            }

            guard found else {
                throw AccessibilityError.menuItemNotFound(path)
            }
        }

        // Press the final menu item
        let pressResult = AXUIElementPerformAction(currentElement, kAXPressAction as CFString)
        if pressResult == .success {
            return true
        }

        throw AccessibilityError.menuItemNotFound(path)
    }

    // MARK: - Private Helpers

    private static func walkChildren(
        of element: AXUIElement,
        parentPath: String,
        depth: Int,
        maxDepth: Int,
        maxElements: Int,
        elementCount: inout Int
    ) -> [UIElement] {
        guard depth < maxDepth, elementCount < maxElements else { return [] }

        var childrenRef: CFTypeRef?
        let childResult = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef)
        guard childResult == .success, let axChildren = childrenRef as? [AXUIElement] else {
            return []
        }

        var results: [UIElement] = []
        // Track sibling roles for index-based disambiguation
        var roleCounts: [String: Int] = [:]

        for child in axChildren {
            guard elementCount < maxElements else { break }

            let role = stringAttribute(child, kAXRoleAttribute) ?? "AXUnknown"
            let title = stringAttribute(child, kAXTitleAttribute)
                ?? stringAttribute(child, kAXDescriptionAttribute)
                ?? ""
            let value = stringAttribute(child, kAXValueAttribute)

            let position = pointAttribute(child, kAXPositionAttribute)
            let size = sizeAttribute(child, kAXSizeAttribute)
            let isEnabled = boolAttribute(child, kAXEnabledAttribute) ?? true
            let isFocused = boolAttribute(child, kAXFocusedAttribute) ?? false

            // Build path-based ID
            let index = roleCounts[role, default: 0]
            roleCounts[role] = index + 1

            let label = title.isEmpty ? "\(index)" : title
            let pathSegment = "\(role)[\(label)]"
            let fullPath = "\(parentPath)/\(pathSegment)"

            // Cache the AXUIElement for later click resolution
            cachedElements[fullPath] = child

            elementCount += 1

            // Recurse for children
            var childElements: [UIElement]? = nil
            if depth + 1 < maxDepth && elementCount < maxElements {
                let nested = walkChildren(
                    of: child,
                    parentPath: fullPath,
                    depth: depth + 1,
                    maxDepth: maxDepth,
                    maxElements: maxElements,
                    elementCount: &elementCount
                )
                if !nested.isEmpty {
                    childElements = nested
                }
            }

            let uiElement = UIElement(
                id: fullPath,
                role: role,
                title: title,
                value: value,
                position: position.map { UIElement.Position(x: Double($0.x), y: Double($0.y)) },
                size: size.map { UIElement.Size(width: Double($0.width), height: Double($0.height)) },
                isEnabled: isEnabled,
                isFocused: isFocused,
                children: childElements
            )
            results.append(uiElement)
        }

        return results
    }

    // MARK: - AX Attribute Helpers

    private static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        guard result == .success, let str = ref as? String, !str.isEmpty else { return nil }
        return str
    }

    private static func boolAttribute(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        guard result == .success else { return nil }
        if let num = ref as? NSNumber {
            return num.boolValue
        }
        return nil
    }

    private static func pointAttribute(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        guard result == .success, let axValue = ref else { return nil }
        var point = CGPoint.zero
        if AXValueGetValue(axValue as! AXValue, .cgPoint, &point) {
            return point
        }
        return nil
    }

    private static func sizeAttribute(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        guard result == .success, let axValue = ref else { return nil }
        var size = CGSize.zero
        if AXValueGetValue(axValue as! AXValue, .cgSize, &size) {
            return size
        }
        return nil
    }

    /// Returns the center point of the given AXUIElement, or nil if position/size are unavailable.
    private static func elementCenter(_ element: AXUIElement) -> CGPoint? {
        guard let position = pointAttribute(element, kAXPositionAttribute),
              let size = sizeAttribute(element, kAXSizeAttribute) else {
            return nil
        }
        return CGPoint(x: position.x + size.width / 2, y: position.y + size.height / 2)
    }

    /// Posts a CGEvent mouse-down + mouse-up at the specified screen position.
    private static func postMouseClick(at point: CGPoint) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        guard let mouseDown = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                       mouseCursorPosition: point, mouseButton: .left),
              let mouseUp = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                                     mouseCursorPosition: point, mouseButton: .left) else {
            throw AccessibilityError.eventCreationFailed
        }

        mouseDown.post(tap: .cghidEventTap)
        mouseUp.post(tap: .cghidEventTap)
    }
}
