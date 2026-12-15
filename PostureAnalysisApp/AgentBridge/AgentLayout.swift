#if DEBUG
import UIKit

/// One on-screen element, in screen points.
struct AgentLayoutElement: Equatable {
    var label: String
    var identifier: String
    var kind: String
    var isInteractive: Bool
    var frame: CGRect
}

struct AgentLayoutReport: Equatable {
    var elements: [AgentLayoutElement]
    /// Pairs of element indexes whose frames overlap by more than a sliver.
    var overlaps: [[Int]]
    /// Indexes of interactive elements with a side under 44 pt.
    var smallTargets: [Int]

    static let minimumTarget: CGFloat = 44
    static let minimumOverlapArea: CGFloat = 4

    /// Pure analysis, so it is tested without a window.
    static func analyze(_ elements: [AgentLayoutElement]) -> AgentLayoutReport {
        var overlaps: [[Int]] = []
        for first in elements.indices {
            for second in elements.indices where second > first {
                let intersection = elements[first].frame.intersection(elements[second].frame)
                guard !intersection.isNull, intersection.width * intersection.height > minimumOverlapArea else { continue }
                overlaps.append([first, second])
            }
        }
        let small = elements.indices.filter {
            let element = elements[$0]
            return element.isInteractive && (element.frame.width < minimumTarget || element.frame.height < minimumTarget)
        }
        return AgentLayoutReport(elements: elements, overlaps: overlaps, smallTargets: small)
    }

    var json: [String: AgentJSON] {
        func rect(_ frame: CGRect) -> AgentJSON {
            ["x": .double(Double(frame.minX)), "y": .double(Double(frame.minY)),
             "width": .double(Double(frame.width)), "height": .double(Double(frame.height))]
        }
        let items: [AgentJSON] = elements.enumerated().map { index, element in
            ["index": .int(index), "label": .string(element.label), "id": .string(element.identifier),
             "kind": .string(element.kind), "interactive": .bool(element.isInteractive), "frame": rect(element.frame)]
        }
        return [
            "elementCount": .int(elements.count),
            "elements": .array(items),
            "overlaps": .array(overlaps.map { .array($0.map { .int($0) }) }),
            "smallTargets": .array(smallTargets.map { .int($0) }),
            "minimumTarget": .double(Double(Self.minimumTarget))
        ]
    }
}

/// Reads the accessibility tree of a window, which is how SwiftUI exposes its elements, plus plain UIKit controls.
@MainActor
enum AgentLayoutCollector {
    static func collect(in window: UIWindow) -> [AgentLayoutElement] {
        var result: [AgentLayoutElement] = []
        var visited = Set<ObjectIdentifier>()
        walk(window, into: &result, visited: &visited, depth: 0)
        return result.filter { $0.frame.width > 0 && $0.frame.height > 0 && $0.frame.intersects(window.screen.bounds) }
    }

    private static func walk(_ object: NSObject, into result: inout [AgentLayoutElement],
                             visited: inout Set<ObjectIdentifier>, depth: Int) {
        guard depth < 60, visited.insert(ObjectIdentifier(object)).inserted else { return }
        if let view = object as? UIView, view.isHidden || view.alpha < 0.01 { return }
        if object.isAccessibilityElement {
            result.append(element(for: object))
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let child = object.accessibilityElement(at: index) as? NSObject {
                    walk(child, into: &result, visited: &visited, depth: depth + 1)
                }
            }
        } else if let children = object.accessibilityElements {
            for child in children {
                if let child = child as? NSObject { walk(child, into: &result, visited: &visited, depth: depth + 1) }
            }
        }
        if let view = object as? UIView {
            if view is UIControl, !object.isAccessibilityElement {
                result.append(element(for: view))
            }
            for subview in view.subviews { walk(subview, into: &result, visited: &visited, depth: depth + 1) }
        }
    }

    private static func element(for object: NSObject) -> AgentLayoutElement {
        let traits = object.accessibilityTraits
        let interactive = object is UIControl || traits.contains(.button) || traits.contains(.link)
            || traits.contains(.adjustable)
        var kind = "element"
        if traits.contains(.button) { kind = "button" }
        else if traits.contains(.link) { kind = "link" }
        else if traits.contains(.header) { kind = "header" }
        else if traits.contains(.image) { kind = "image" }
        else if traits.contains(.staticText) { kind = "text" }
        else if traits.contains(.adjustable) { kind = "adjustable" }
        let identifier = (object as? UIAccessibilityIdentification)?.accessibilityIdentifier ?? ""
        return AgentLayoutElement(label: object.accessibilityLabel ?? "", identifier: identifier, kind: kind,
                                  isInteractive: interactive, frame: object.accessibilityFrame)
    }
}

/// Captures the app's own window. A camera preview layer is a separate GPU surface that `drawHierarchy` leaves out,
/// and the bridge never touches the capture session.
@MainActor
enum AgentWindowCapture {
    static var keyWindow: UIWindow? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    static func png(of window: UIWindow) -> Data? {
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        return renderer.pngData { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }
}

/// Counts frames the display link delivered late.
@MainActor
final class AgentFrameMonitor {
    private(set) var totalFrames = 0
    private(set) var droppedFrames = 0
    private(set) var startedAt = Date()
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func reset() {
        totalFrames = 0
        droppedFrames = 0
        startedAt = Date()
        lastTimestamp = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let expected = link.targetTimestamp - link.timestamp
        if let last = lastTimestamp, expected > 0 {
            let gap = link.timestamp - last
            if gap > expected * 1.5 { droppedFrames += max(0, Int((gap / expected).rounded()) - 1) }
        }
        lastTimestamp = link.timestamp
        totalFrames += 1
    }
}
#endif
