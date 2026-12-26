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
    /// Text made of several texts: its parts are required on their own, and only they carry a probe (rule R6).
    var composite = false
    /// A control drawn on top of a larger one by design, such as a card's own menu: that pair may overlap.
    var within: String?
    /// Controls it may lie over, as an open skip card does "Too hard?".
    var mayCover: Set<String> = []
    /// Keeps the dock's margin from the window's edges wherever it stands (rule R4).
    var keepsEdgeMargin = false
    /// Surfaces it must stand clear of: a button the sheet covers cannot be tapped (rule R2).
    var clearOf: [String] = []
    /// A button of a system bar that scroll content passes under, as the tab bar is: overlapping such content is not
    /// a finding, and it claims no tap target.
    var isSystemBar = false
    /// The system's switch inside the row named by `within`. Its own size is the system's; the row's tap target must
    /// cover the whole row, so no strip beside the switch is dead.
    var isNativeSwitch = false
    /// Her picture may not show within its frame: it would cross her (rule R5, judged on pixels).
    var clearOfArt = false
    /// Drawn scrolled: it may lie on the camera, the clock or a flat fold where its scroll can bring it clear and
    /// still show all of it. An upright fold and the strip still bind it.
    var mayScrollPast = false
}

/// The rules R1–R6 and R9 read off recorded anchors. Pure, so each rule is tested without drawing.
enum DuoAudit {
    static let edgeTolerance: CGFloat = 1
    static let dockEdgeMargin: CGFloat = 20

    static func violations(records: [String: DesignAnchorRecord], scrolls: [String: DesignScrollProbe],
                           required: [AuditRequirement], chrome: WindowChrome, isHandheld: Bool,
                           isAccessibilitySize: Bool, tapTargets: [CGRect] = []) -> [DuoViolation] {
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

        // Every control drawn is checked: its anchor is in the manifest, and everything that can be tapped has one.
        let listed = Set(required.map(\.id))
        let controls = records.filter { $0.value.role == .control }
        for (id, record) in controls where !listed.contains(id) {
            add("M", id, "unlisted", "\(record.frame) is in no requirement")
        }
        let systemOwned = Set(required.filter { $0.isSystemBar || $0.isNativeSwitch }.map(\.id))
        let (claimed, unanchored) = claim(tapTargets, by: controls.filter { !systemOwned.contains($0.key) })
        if !unanchored.isEmpty {
            let frames = unanchored.map { "\($0.integral)" }.sorted().joined(separator: ", ")
            add("M", "tapTarget", "unanchored", "no control anchor on \(frames)")
        }

        // Inside a scroll view only the part in its viewport is on screen; the rest scrolls in.
        func scroll(_ record: DesignAnchorRecord) -> DesignScrollProbe? {
            record.scroll.flatMap { scrolls[$0] }.flatMap { $0.viewport.isNull ? nil : $0 }
        }
        func visible(_ record: DesignAnchorRecord) -> CGRect {
            guard let probe = scroll(record) else { return record.frame }
            return record.frame.intersection(probe.viewport)
        }
        // Whether a rectangle its viewport clips can be scrolled into it, along each side it is clipped on.
        func scrollReaches(_ whole: CGRect, _ probe: DesignScrollProbe) -> Bool {
            let shown = probe.viewport.insetBy(dx: -edgeTolerance, dy: -edgeTolerance)
            let content = probe.content.insetBy(dx: -edgeTolerance, dy: -edgeTolerance)
            let vertical = whole.minY < shown.minY || whole.maxY > shown.maxY
            let horizontal = whole.minX < shown.minX || whole.maxX > shown.maxX
            return probe.enabled && !probe.content.isNull && content.contains(whole)
                && (!vertical || probe.axes.contains(.vertical))
                && (!horizontal || probe.axes.contains(.horizontal))
        }
        func clipped(_ whole: CGRect, by probe: DesignScrollProbe) -> Bool {
            !probe.viewport.insetBy(dx: -edgeTolerance, dy: -edgeTolerance).contains(whole)
        }
        for (requirement, record) in drawn {
            let id = requirement.id
            let role = requirement.role
            let frame = visible(record)
            let onScreen = !frame.isNull && frame.width > 0.5 && frame.height > 0.5

            // R1: nothing read or tapped within 8 pt of an occlusion, nor across an active fold.
            /// Whether its scroll can bring the whole item to one place clear of all of these together.
            func canPass(_ blocks: [CGRect]) -> Bool {
                guard requirement.mayScrollPast, let probe = scroll(record), probe.enabled,
                      probe.axes.contains(.vertical), !probe.content.isNull else { return false }
                let item = record.frame
                // How far the content can still move each way from where it is drawn.
                let up = max(0, probe.content.maxY - probe.viewport.maxY)
                let down = max(0, probe.viewport.minY - probe.content.minY)
                // If any place is clear, so is one flush with a block's edge.
                return blocks.flatMap { [$0.minY - item.maxY, $0.maxY - item.minY] }.contains { move in
                    let moved = item.offsetBy(dx: 0, dy: move)
                    return move >= -up - edgeTolerance && move <= down + edgeTolerance
                        && moved.minY >= probe.viewport.minY - edgeTolerance
                        && moved.maxY <= probe.viewport.maxY + edgeTolerance
                        && !blocks.contains { $0.intersects(moved.insetBy(dx: 0.01, dy: 0.01)) }
                }
            }
            if onScreen, [.control, .text, .card].contains(role) {
                // Flush with a keep-out is clear of it: a layout that steps exactly past one lands a float either side.
                let solid = frame.insetBy(dx: 0.01, dy: 0.01)
                let flatFolds = chrome.divisions.filter { $0.isActive && $0.frame.width >= $0.frame.height }.map(\.frame)
                let passes = canPass(chrome.occlusions.map { chrome.keepOut($0) } + flatFolds)
                for occlusion in chrome.occlusions where !passes && chrome.keepOut(occlusion).intersects(solid) {
                    add("R1", id, name(occlusion.kind), "\(frame) meets \(occlusion.frame) + 8")
                }
                for division in chrome.divisions where division.isActive && division.frame.intersects(solid)
                    && !(passes && division.frame.width >= division.frame.height) {
                    add("R1", id, "division", "\(frame) crosses \(division.frame)")
                }
            }

            // R2: a target is 44 pt, inside the window, and wholly shown or scrolled to.
            if role == .control {
                let whole = record.frame
                // The size is the tappable one, which a frame around a button does not enlarge.
                if requirement.isNativeSwitch {
                    let row = requirement.within.flatMap { owner in records[owner].map { ($0.frame, claimed[owner]) } }
                    if let (frame, target) = row, target?.insetBy(dx: -1, dy: -1).contains(frame) != true {
                        add("R2", id, "row", "the switch at \(record.frame) has no row target covering \(frame)")
                    }
                }
                let size = requirement.isNativeSwitch ? CGSize(width: AgentLayoutReport.minimumTarget,
                                                               height: AgentLayoutReport.minimumTarget)
                    : claimed[id]?.size ?? whole.size
                if size.width < AgentLayoutReport.minimumTarget - 0.5
                    || size.height < AgentLayoutReport.minimumTarget - 0.5 {
                    add("R2", id, "size", "target \(size)")
                }
                // Scrolled out of view is not out of the window: the content brings it back.
                if let probe = scroll(record), clipped(whole, by: probe) {
                    if !scrollReaches(whole, probe) {
                        add("R2", id, "scroll", "\(whole) clipped by \(probe.viewport)")
                    }
                } else if !window.insetBy(dx: -0.5, dy: -0.5).contains(whole) {
                    add("R2", id, "window", "\(whole) leaves the window")
                }
            }

            for surface in requirement.clearOf {
                guard onScreen, let overlap = records[surface].map({ $0.frame.intersection(frame) }),
                      !overlap.isNull, overlap.width > 0.5, overlap.height > 0.5 else { continue }
                add("R2", id, surface, "\(frame) meets \(overlap)")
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

            // R4 also: a button in the strip keeps 20 pt from the window's side and top edges, and from the bottom
            // edge or the safe area above it, whichever is more. Nearer, a finger misses it and the screen's curve
            // cuts it.
            if role == .control, record.scroll == nil, !requirement.isSystemBar, let strip = chrome.strip,
               requirement.dock || strip.rect.intersects(record.frame) {
                let margin = dockEdgeMargin
                let safe = window.inset(by: UIEdgeInsets(top: margin, left: margin,
                                                         bottom: max(margin, chrome.safeInsets.bottom), right: margin))
                if !safe.insetBy(dx: -0.5, dy: -0.5).contains(record.frame) {
                    add("R4", id, "edge", "\(record.frame) is nearer a window edge than \(safe)")
                }
            }

            if onScreen, requirement.keepsEdgeMargin {
                let margin = dockEdgeMargin
                let safe = window.inset(by: UIEdgeInsets(top: margin, left: margin,
                                                         bottom: max(margin, chrome.safeInsets.bottom), right: margin))
                if !safe.insetBy(dx: -0.5, dy: -0.5).contains(frame) {
                    add("R4", id, "edge", "\(frame) is nearer a window edge than \(safe)")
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

            // R6: text holds all of its reference, or scrolls to it. The reference is measured in layout points, so it is
            // scaled as the anchor was drawn.
            if role == .text {
                let whole = record.frame
                let isScrolledAway = requirement.optional && requirement.mayScrollPast && !onScreen
                if !requirement.composite, !isScrolledAway, (record.text?.idealWidth ?? 0) <= 0 {
                    add("M", id, "probe", "no reference text, so its fit is unchecked")
                }
                if let probe = record.text {
                    // A single line may shrink (`minimumScale`) but never wrap, so it must fit that small both ways.
                    let shrink = (probe.singleLine ? probe.minimumScale : 1) * record.scale
                    let height = (probe.singleLine ? probe.idealHeight : probe.wrappedHeight) * shrink
                    if height > whole.height + edgeTolerance {
                        add("R6", id, "height", "needs \(height), has \(whole.height)")
                    }
                    if probe.singleLine, probe.idealWidth * shrink > whole.width + edgeTolerance {
                        add("R6", id, "width", "needs \(probe.idealWidth) x \(shrink), has \(whole.width)")
                    }
                }
                if let probe = scroll(record) {
                    // Clipped by the viewport: only text the content reaches, along an enabled axis, scrolls in.
                    if clipped(whole, by: probe), !scrollReaches(whole, probe) {
                        add("R6", id, "clip", "\(whole) clipped by \(probe.viewport)")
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
        let shownControls = drawn.filter { $0.0.role == .control && !visible($0.1).isNull }
        let report = AgentLayoutReport.analyze(shownControls.map {
            AgentLayoutElement(label: $0.0.id, identifier: $0.0.id, kind: "button", isInteractive: true,
                               frame: visible($0.1))
        })
        for pair in report.overlaps {
            let (first, second) = (shownControls[pair[0]].0, shownControls[pair[1]].0)
            if first.within == second.id || second.within == first.id { continue }
            if first.mayCover.contains(second.id) || second.mayCover.contains(first.id) { continue }
            // The system lays out its own items and arbitrates their touches: its glass bar overlaps them by design.
            if first.isSystemBar && second.isSystemBar { continue }
            if first.isSystemBar && shownControls[pair[1]].1.scroll != nil
                || second.isSystemBar && shownControls[pair[0]].1.scroll != nil { continue }
            let names = [shownControls[pair[0]].0.id, shownControls[pair[1]].0.id].sorted()
            add("R2", names[0], names[1], "overlap")
        }
        // One identity per finding, keeping the first detail.
        var seen = Set<ViolationID>()
        return result.filter { seen.insert($0.id).inserted }
    }

    /// Gives each tap target the tightest control anchor around it, one target an anchor, and returns those left over.
    static func claim(_ targets: [CGRect],
                      by controls: [String: DesignAnchorRecord]) -> (claimed: [String: CGRect], unanchored: [CGRect]) {
        let drawn = targets.filter { $0.width > 0.5 && $0.height > 0.5 }
        var pairs: [(spare: CGFloat, target: Int, id: String)] = []
        for (index, target) in drawn.enumerated() {
            for (id, record) in controls where record.frame.insetBy(dx: -2, dy: -2).contains(target) {
                pairs.append((record.frame.width * record.frame.height - target.width * target.height, index, id))
            }
        }
        var claimed: [String: CGRect] = [:]
        var taken = Set<Int>()
        for pair in pairs.sorted(by: { ($0.spare, $0.id, $0.target) < ($1.spare, $1.id, $1.target) })
        where claimed[pair.id] == nil && !taken.contains(pair.target) {
            claimed[pair.id] = drawn[pair.target]
            taken.insert(pair.target)
        }
        return (claimed, drawn.indices.filter { !taken.contains($0) }.map { drawn[$0] })
    }

    static func name(_ kind: WindowChrome.Occlusion.Kind) -> String {
        switch kind {
        case .clock: return "clock"
        case .cutout: return "cutout"
        case .other: return "other"
        }
    }
}
