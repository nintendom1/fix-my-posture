import SwiftUI
@testable import PostureAnalysisApp

/// What a violation is, without its numbers: the rule, the anchor and what it ran into (another anchor, an occlusion
/// kind, `division`, `window`, `strip`, `planned`, …). A 1 pt move keeps the same identity.
struct ViolationID: Hashable, Comparable, CustomStringConvertible {
    let rule: String
    let anchor: String
    let counterpart: String

    init(_ rule: String, _ anchor: String, _ counterpart: String) {
        self.rule = rule
        self.anchor = anchor
        self.counterpart = counterpart
    }

    static func < (lhs: ViolationID, rhs: ViolationID) -> Bool { lhs.description < rhs.description }
    var description: String { "(\(rule), \(anchor), \(counterpart))" }
}

struct DuoViolation: Equatable {
    let id: ViolationID
    let detail: String
}

/// One anchor the manifest expects in a render, in window coordinates.
struct AuditRequirement {
    let id: String
    let role: DesignAnchorRole
    /// Where its layout put it (rule R3).
    var planned: CGRect?
    /// For a bottom surface (rule R5): the x-span it must cover down to the window's bottom edge.
    var bottomSurface: ClosedRange<CGFloat>?
    /// Where that surface must end; nil is the window's bottom (a laptop's scene ends at the fold).
    var bottomEdge: CGFloat?
    /// A screen-level control that belongs in the dock strip (rules R4 and R9).
    var dock = false
    /// Checked when drawn, not required: elements that come and go with a state the fixture cannot pin.
    var optional = false
    /// R3 compares only the centre: the element sizes itself, the layout places it.
    var centreOnly = false
}

/// The rules R1–R6 and R9 read off recorded anchors. Pure, so each rule is tested without drawing.
enum DuoAudit {
    static let edgeTolerance: CGFloat = 1

    static func violations(records: [String: DesignAnchorRecord], scrolls: [String: DesignScrollProbe],
                           required: [AuditRequirement], chrome: WindowChrome, isHandheld: Bool,
                           isAccessibilitySize: Bool) -> [DuoViolation] {
        var result: [DuoViolation] = []
        func add(_ rule: String, _ anchor: String, _ counterpart: String, _ detail: String) {
            result.append(DuoViolation(id: ViolationID(rule, anchor, counterpart), detail: detail))
        }
        let window = CGRect(origin: .zero, size: chrome.size)
        var drawn: [(AuditRequirement, DesignAnchorRecord)] = []

        // The manifest: each required anchor exactly once, with its role.
        for requirement in required {
            guard let record = records[requirement.id] else {
                if !requirement.optional { add("M", requirement.id, "missing", "not drawn") }
                continue
            }
            if record.count > 1 { add("M", requirement.id, "duplicate", "\(record.count) views carry it") }
            if record.role != requirement.role {
                add("M", requirement.id, "role", "\(record.role) instead of \(requirement.role)")
            }
            drawn.append((requirement, record))
        }

        // Inside a scroll view only the part in its viewport is on screen; the rest scrolls in.
        func scroll(_ record: DesignAnchorRecord) -> DesignScrollProbe? {
            record.scroll.flatMap { scrolls[$0] }.flatMap { $0.viewport.isNull ? nil : $0 }
        }
        func visible(_ record: DesignAnchorRecord) -> CGRect {
            guard let probe = scroll(record) else { return record.frame }
            return record.frame.intersection(probe.viewport)
        }
        for (requirement, record) in drawn {
            let id = requirement.id
            let role = requirement.role
            let frame = visible(record)
            let onScreen = !frame.isNull && frame.width > 0.5 && frame.height > 0.5

            // R1: nothing read or tapped within 8 pt of an occlusion, nor across an active fold.
            if onScreen, [.control, .text, .card].contains(role) {
                for occlusion in chrome.occlusions where chrome.keepOut(occlusion).intersects(frame) {
                    add("R1", id, name(occlusion.kind), "\(frame) meets \(occlusion.frame) + 8")
                }
                for division in chrome.divisions where division.isActive && division.frame.intersects(frame) {
                    add("R1", id, "division", "\(frame) crosses \(division.frame)")
                }
            }

            // R2: a target is 44 pt and inside the window.
            if role == .control {
                let whole = record.frame
                if whole.width < AgentLayoutReport.minimumTarget - 0.5
                    || whole.height < AgentLayoutReport.minimumTarget - 0.5 {
                    add("R2", id, "window", "target \(whole.size)")
                }
                // Scrolled out of view is not out of the window: the content brings it back.
                let reachable = scroll(record).map { $0.enabled && $0.content.insetBy(dx: -1, dy: -1).contains(whole) }
                    ?? false
                if !reachable, !window.insetBy(dx: -0.5, dy: -0.5).contains(whole) {
                    add("R2", id, "window", "\(whole) leaves the window")
                }
            }

            // R3: drawn where the layout planned it.
            if let planned = requirement.planned {
                let far: Bool
                if requirement.centreOnly {
                    far = abs(frame.midX - planned.midX) > edgeTolerance || abs(frame.midY - planned.midY) > edgeTolerance
                } else {
                    far = abs(frame.minX - planned.minX) > edgeTolerance || abs(frame.minY - planned.minY) > edgeTolerance
                        || abs(frame.maxX - planned.maxX) > edgeTolerance || abs(frame.maxY - planned.maxY) > edgeTolerance
                }
                if far { add("R3", id, "planned", "drawn \(record.frame), planned \(planned)") }
            }

            // R4: dock controls stand in the strip; nothing read or surfaced goes under it.
            if onScreen, let strip = chrome.strip {
                if requirement.dock, !strip.rect.insetBy(dx: -0.5, dy: -0.5).contains(frame) {
                    add("R4", id, "strip", "\(frame) outside \(strip.rect)")
                }
                if !requirement.dock, [.text, .panel, .card].contains(role) {
                    let overlap = strip.rect.intersection(frame)
                    if !overlap.isNull, overlap.width > 0.5, overlap.height > 0.5 {
                        add("R4", id, "strip", "\(frame) under \(strip.rect)")
                    }
                }
            }

            // R5: a bottom surface reaches the bottom edge across its whole footprint.
            if onScreen, let footprint = requirement.bottomSurface {
                let edge = requirement.bottomEdge ?? chrome.size.height
                if abs(frame.maxY - edge) > edgeTolerance {
                    add("R5", id, "bottom", "ends at \(frame.maxY) of \(edge)")
                }
                if frame.minX > footprint.lowerBound + edgeTolerance || frame.maxX < footprint.upperBound - edgeTolerance {
                    add("R5", id, "footprint", "\(frame.minX)...\(frame.maxX) of \(footprint)")
                }
            }

            // R6: text holds all of its reference, or scrolls to it.
            if role == .text {
                let whole = record.frame
                if let probe = record.text {
                    // A single line is judged by its width: it may shrink (`minimumScale`) but never wrap.
                    if !probe.singleLine, probe.wrappedHeight > whole.height + edgeTolerance {
                        add("R6", id, "height", "needs \(probe.wrappedHeight), has \(whole.height)")
                    }
                    if probe.singleLine, probe.idealWidth * probe.minimumScale > whole.width + edgeTolerance {
                        add("R6", id, "width", "needs \(probe.idealWidth) x \(probe.minimumScale), has \(whole.width)")
                    }
                }
                if let scrollID = record.scroll, let scroll = scrolls[scrollID], !scroll.viewport.isNull {
                    let shown = scroll.viewport.insetBy(dx: -edgeTolerance, dy: -edgeTolerance)
                    if !shown.contains(whole) {
                        // Clipped by the viewport: only text the content reaches, along an enabled axis, scrolls in.
                        let content = scroll.content.insetBy(dx: -edgeTolerance, dy: -edgeTolerance)
                        let vertical = whole.minY < shown.minY || whole.maxY > shown.maxY
                        let horizontal = whole.minX < shown.minX || whole.maxX > shown.maxX
                        let reachable = scroll.enabled && !scroll.content.isNull && content.contains(whole)
                            && (!vertical || scroll.axes.contains(.vertical))
                            && (!horizontal || scroll.axes.contains(.horizontal))
                        if !reachable { add("R6", id, "clip", "\(whole) clipped by \(scroll.viewport)") }
                    }
                } else if !window.insetBy(dx: -edgeTolerance, dy: -edgeTolerance).contains(whole) {
                    add("R6", id, "window", "\(whole) runs off the window")
                }
            }

            // R9: in the hand, the dock's controls stay on the strip's side.
            if onScreen, isHandheld, requirement.dock, let strip = chrome.strip {
                let onSide = strip.side == .trailing ? frame.midX > window.midX : frame.midX < window.midX
                if !onSide { add("R9", id, "strip", "midX \(frame.midX) on the far side") }
            }
        }

        // R2: controls do not overlap one another.
        let controls = drawn.filter { $0.0.role == .control && !visible($0.1).isNull }
        let report = AgentLayoutReport.analyze(controls.map {
            AgentLayoutElement(label: $0.0.id, identifier: $0.0.id, kind: "button", isInteractive: true,
                               frame: visible($0.1))
        })
        for pair in report.overlaps {
            let names = [controls[pair[0]].0.id, controls[pair[1]].0.id].sorted()
            add("R2", names[0], names[1], "overlap")
        }
        // One identity per finding, keeping the first detail.
        var seen = Set<ViolationID>()
        return result.filter { seen.insert($0.id).inserted }
    }

    static func name(_ kind: WindowChrome.Occlusion.Kind) -> String {
        switch kind {
        case .clock: return "clock"
        case .cutout: return "cutout"
        case .other: return "other"
        }
    }
}
