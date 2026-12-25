import SwiftUI

/// What an anchored element is, for the Duo audit's rules: controls are tapped, text is read, panels and cards are
/// surfaces, art is her picture, and a container is the view a layout was made for (its rectangles are relative to it).
enum DesignAnchorRole: String, Equatable, Sendable {
    case control, text, panel, card, art, container, other
}

private struct DesignAuditEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DesignAuditHidesArtKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DesignAuditIgnoresControlsKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DesignAuditScrollKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// Test only: anchors also measure their text and scroll probes, and layouts publish themselves.
    var designAuditEnabled: Bool {
        get { self[DesignAuditEnabledKey.self] }
        set { self[DesignAuditEnabledKey.self] = newValue }
    }

    /// Test only: art anchors draw clear, so a second render shows what lies behind her.
    var designAuditHidesArt: Bool {
        get { self[DesignAuditHidesArtKey.self] }
        set { self[DesignAuditHidesArtKey.self] = newValue }
    }

    /// Test only: set where a button is drawn invisible and cannot be tapped, so the audit leaves it out.
    var designAuditIgnoresControls: Bool {
        get { self[DesignAuditIgnoresControlsKey.self] }
        set { self[DesignAuditIgnoresControlsKey.self] = newValue }
    }

    /// The scroll probe the anchored view is inside, if any.
    var designAuditScroll: String? {
        get { self[DesignAuditScrollKey.self] }
        set { self[DesignAuditScrollKey.self] = newValue }
    }
}

#if DEBUG
private struct DesignAnchorMarkerNameKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private struct DesignAnchorScopeKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    /// Which render an anchor belongs to. The app's own window, behind a test's, keeps 0.
    var designAnchorScope: Int {
        get { self[DesignAnchorScopeKey.self] }
        set { self[DesignAnchorScopeKey.self] = newValue }
    }

    var designAnchorMarkerName: String? {
        get { self[DesignAnchorMarkerNameKey.self] }
        set { self[DesignAnchorMarkerNameKey.self] = newValue }
    }
}

/// The size a text anchor's reference string needs: wrapped at the drawn width, and on one line.
struct DesignTextProbe: Equatable {
    var wrappedHeight: CGFloat
    var idealWidth: CGFloat
    var singleLine: Bool
    /// The text may shrink this far to fit its line (`minimumScaleFactor`).
    var minimumScale: CGFloat = 1
    /// The height of one line at full size.
    var idealHeight: CGFloat = 0
}

/// A scroll view's visible rectangle and its content's, in window points.
struct DesignScrollProbe: Equatable {
    var viewport: CGRect = .null
    var content: CGRect = .null
    var axes: Axis.Set = .vertical
    var enabled = true
}

struct DesignAnchorRecord: Equatable {
    var frame: CGRect
    var role: DesignAnchorRole
    var planned: CGRect?
    /// How many views carry this name at once; more than one is a duplicate.
    var count: Int
    var text: DesignTextProbe?
    /// The scroll probe this anchor is inside.
    var scroll: String?
    /// Drawn width over layout width: under 1 where the system scales what it draws, as iOS 27 does a sheet. The frame
    /// is as drawn; the text probe is in layout points.
    var scale: CGFloat = 1
}

@MainActor
public final class DesignAnchorRegistry {
    public static let shared = DesignAnchorRegistry()

    private var storedFrames: [String: CGRect] = [:]
    private struct Entry {
        var frame: CGRect
        var role: DesignAnchorRole
        var planned: CGRect?
        var scroll: String?
        var scale: CGFloat
    }
    private var entries: [String: [UUID: Entry]] = [:]
    private var textProbes: [String: DesignTextProbe] = [:]
    private var scrollProbes: [String: DesignScrollProbe] = [:]
    private var publishedLayouts: [String: Any] = [:]
    private var targets: [UUID: CGRect] = [:]

    private init() {}

    /// Only anchors of this scope are recorded.
    var activeScope = 0

    public var frames: [String: CGRect] { storedFrames }

    public func record(_ name: String, frame: CGRect) {
        guard frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width.isFinite, frame.height.isFinite else { return }
        storedFrames[name] = frame
    }

    func record(_ name: String, token: UUID, frame: CGRect, role: DesignAnchorRole, planned: CGRect?, scroll: String?,
                scale: CGFloat) {
        guard frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width.isFinite, frame.height.isFinite else { return }
        entries[name, default: [:]][token] = Entry(frame: frame, role: role, planned: planned, scroll: scroll,
                                                   scale: scale)
    }

    func remove(_ name: String, token: UUID) {
        entries[name]?[token] = nil
        if entries[name]?.isEmpty == true { entries[name] = nil }
    }

    func recordText(_ name: String, _ probe: DesignTextProbe) { textProbes[name] = probe }
    func text(_ name: String) -> DesignTextProbe? { textProbes[name] }

    func recordScroll(_ id: String, update: (inout DesignScrollProbe) -> Void) {
        var probe = scrollProbes[id] ?? DesignScrollProbe()
        update(&probe)
        scrollProbes[id] = probe
    }

    func publish(_ key: String, _ value: Any) { publishedLayouts[key] = value }

    func recordTarget(_ token: UUID, frame: CGRect?) { targets[token] = frame }
    /// Where each control on screen can be tapped, anchored or not.
    var tapTargets: [CGRect] { Array(targets.values) }

    /// Every anchor that declared a role, with its latest frame and how many views carry the name.
    var records: [String: DesignAnchorRecord] {
        var result: [String: DesignAnchorRecord] = [:]
        for (name, tokens) in entries {
            guard let entry = tokens.values.first else { continue }
            result[name] = DesignAnchorRecord(frame: storedFrames[name] ?? entry.frame, role: entry.role,
                                              planned: entry.planned, count: tokens.count, text: textProbes[name],
                                              scroll: entry.scroll, scale: entry.scale)
        }
        return result
    }

    var scrolls: [String: DesignScrollProbe] { scrollProbes }
    var layouts: [String: Any] { publishedLayouts }

    public func reset() {
        storedFrames.removeAll(keepingCapacity: true)
        entries.removeAll(keepingCapacity: true)
        textProbes.removeAll(keepingCapacity: true)
        scrollProbes.removeAll(keepingCapacity: true)
        publishedLayouts.removeAll(keepingCapacity: true)
        targets.removeAll(keepingCapacity: true)
    }
}

@MainActor
private struct DesignAnchorModifier: ViewModifier {
    let name: String
    var role: DesignAnchorRole?
    var planned: CGRect?
    var reference: Text?
    var singleLine = false
    var minimumScale: CGFloat = 1
    @Environment(\.designAnchorMarkerName) private var markerName
    @Environment(\.designAnchorScope) private var scope
    @Environment(\.designAuditEnabled) private var auditEnabled
    @Environment(\.designAuditHidesArt) private var hidesArt
    @Environment(\.designAuditScroll) private var scroll
    @Environment(\.designAuditIgnoresControls) private var ignoresControls
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content
            // Only the audit's second render draws her clear; every other render is unchanged.
            .opacity(role == .art && hidesArt ? 0 : 1)
            .overlay(alignment: .topLeading) {
                if markerName == name {
                    Color(red: 1, green: 0, blue: 1)
                        .frame(width: 3, height: 3)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .background {
                GeometryReader { geometry in
                    let frame = geometry.frame(in: .global)
                    let width = geometry.size.width
                    // Record on every evaluation too: a position-only change moves the frame without always firing
                    // `onChange`, and the last pass must win.
                    let _ = report(frame, layoutWidth: width)
                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .onAppear { report(frame, layoutWidth: width) }
                            .onChange(of: frame) { _, updatedFrame in report(updatedFrame, layoutWidth: width) }
                            .onDisappear { forget() }
                        if auditEnabled, let reference {
                            textProbe(reference, width: geometry.size.width)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .allowsHitTesting(false)
            }
    }

    /// The reference drawn hidden at the anchor's width with no line limit, and on one line, to measure what it needs.
    private func textProbe(_ reference: Text, width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            reference.lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: max(0, width), alignment: .topLeading)
                .background(GeometryReader { wrapped in
                    let height = wrapped.size.height
                    Color.clear.onAppear { reportText(wrappedHeight: height) }
                        .onChange(of: height) { _, value in reportText(wrappedHeight: value) }
                })
            reference.lineLimit(1).fixedSize()
                .background(GeometryReader { ideal in
                    let size = ideal.size
                    Color.clear.onAppear { reportText(line: size) }
                        .onChange(of: size) { _, value in reportText(line: value) }
                })
        }
        .hidden()
        .frame(width: 0, height: 0, alignment: .topLeading)
    }

    private func report(_ frame: CGRect, layoutWidth: CGFloat) {
        guard scope == DesignAnchorRegistry.shared.activeScope else { return }
        DesignAnchorRegistry.shared.record(name, frame: frame)
        if let role, !(role == .control && ignoresControls) {
            let scale = layoutWidth > 0 && frame.width > 0 ? frame.width / layoutWidth : 1
            DesignAnchorRegistry.shared.record(name, token: token, frame: frame, role: role, planned: planned,
                                               scroll: scroll, scale: scale)
        }
    }

    private func forget() {
        guard scope == DesignAnchorRegistry.shared.activeScope, role != nil else { return }
        DesignAnchorRegistry.shared.remove(name, token: token)
    }

    private func reportText(wrappedHeight: CGFloat? = nil, line: CGSize? = nil) {
        guard scope == DesignAnchorRegistry.shared.activeScope else { return }
        let registry = DesignAnchorRegistry.shared
        var probe = registry.text(name) ?? DesignTextProbe(wrappedHeight: 0, idealWidth: 0,
                                                                    singleLine: singleLine)
        if let wrappedHeight { probe.wrappedHeight = wrappedHeight }
        if let line {
            probe.idealWidth = line.width
            probe.idealHeight = line.height
        }
        probe.singleLine = singleLine
        probe.minimumScale = minimumScale
        registry.recordText(name, probe)
    }
}

/// Records a control's own frame while the audit runs, so one without an anchor cannot go unchecked. It draws nothing.
@MainActor
private struct DesignTapTargetModifier: ViewModifier {
    @Environment(\.designAuditEnabled) private var auditEnabled
    @Environment(\.designAuditIgnoresControls) private var ignoresControls
    @Environment(\.designAnchorScope) private var scope
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content.background {
            if auditEnabled, !ignoresControls {
                GeometryReader { geometry in
                    let frame = geometry.frame(in: .global)
                    let _ = report(frame)
                    Color.clear
                        .onAppear { report(frame) }
                        .onChange(of: frame) { _, value in report(value) }
                        .onDisappear { report(nil) }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func report(_ frame: CGRect?) {
        guard scope == DesignAnchorRegistry.shared.activeScope else { return }
        DesignAnchorRegistry.shared.recordTarget(token, frame: frame)
    }
}

/// Measures a scroll view for the audit: `viewport` goes on the scroll view, `content` on what it scrolls.
@MainActor
private struct DesignAuditScrollModifier: ViewModifier {
    let id: String
    let isContent: Bool
    var axes: Axis.Set = .vertical
    var enabled = true
    @Environment(\.designAuditEnabled) private var auditEnabled
    @Environment(\.designAnchorScope) private var scope

    func body(content: Content) -> some View {
        content
            .environment(\.designAuditScroll, isContent ? id : nil)
            .background {
                if auditEnabled {
                    GeometryReader { geometry in
                        let frame = geometry.frame(in: .global)
                        let _ = report(frame)
                        Color.clear
                            .onAppear { report(frame) }
                            .onChange(of: frame) { _, value in report(value) }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }

    private func report(_ frame: CGRect) {
        guard scope == DesignAnchorRegistry.shared.activeScope else { return }
        let isContent = isContent, axes = axes, enabled = enabled
        DesignAnchorRegistry.shared.recordScroll(id) { probe in
            if isContent {
                probe.content = frame
            } else {
                probe.viewport = frame
                probe.axes = axes
                probe.enabled = enabled
            }
        }
    }
}

public extension View {
    func designAnchor(_ name: String) -> some View {
        modifier(DesignAnchorModifier(name: name))
    }
}

extension View {
    /// An anchor the Duo audit checks. `reference` is the text as drawn, before any line limit, so the audit can see
    /// whether the drawn frame holds all of it; `singleLine` also checks its width on one line.
    func designAnchor(_ name: String, role: DesignAnchorRole, planned: CGRect? = nil, reference: Text? = nil,
                      singleLine: Bool = false, minimumScale: CGFloat = 1) -> some View {
        modifier(DesignAnchorModifier(name: name, role: role, planned: planned, reference: reference,
                                      singleLine: singleLine, minimumScale: minimumScale))
    }

    /// On a control: `TapButton` carries it, so only system controls need it by hand.
    func designAuditTapTarget() -> some View {
        modifier(DesignTapTargetModifier())
    }

    /// On a scroll view: its visible rectangle, for the audit.
    func designAuditScrollViewport(_ id: String, axes: Axis.Set = .vertical, enabled: Bool = true) -> some View {
        modifier(DesignAuditScrollModifier(id: id, isContent: false, axes: axes, enabled: enabled))
    }

    /// On what a scroll view scrolls: its full rectangle, and the scroll text anchors inside belong to.
    func designAuditScrollContent(_ id: String) -> some View {
        modifier(DesignAuditScrollModifier(id: id, isContent: true))
    }
}

/// Layouts publish the value they drew from, so the audit compares drawn frames with the planned ones.
enum DesignAudit {
    @MainActor
    static func publish(_ key: String, _ value: Any, enabled: Bool) {
        guard enabled else { return }
        DesignAnchorRegistry.shared.publish(key, value)
    }
}
#else
public extension View {
    func designAnchor(_ name: String) -> some View { self }
}

extension View {
    func designAnchor(_ name: String, role: DesignAnchorRole, planned: CGRect? = nil, reference: Text? = nil,
                      singleLine: Bool = false, minimumScale: CGFloat = 1) -> some View { self }
    func designAuditScrollViewport(_ id: String, axes: Axis.Set = .vertical, enabled: Bool = true) -> some View { self }
    func designAuditScrollContent(_ id: String) -> some View { self }
    func designAuditTapTarget() -> some View { self }
}

enum DesignAudit {
    static func publish(_ key: String, _ value: Any, enabled: Bool) {}
}
#endif
