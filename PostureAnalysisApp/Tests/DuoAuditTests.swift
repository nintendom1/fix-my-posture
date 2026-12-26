import Observation
import StoryProgress
import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// The Duo audit: every screen state in every posture and text size, checked against rules R1–R6 and R9 from its
/// anchors, with the known-failure ledger (Duo postures) and the frozen phone baseline (ordinary iPhones). Set
/// DUO_AUDIT_PICTURES=1 to save each cell, with the hardware drawn over it, to build/design/duo/.
@MainActor
final class DuoAuditTests: XCTestCase {
    // MARK: Matrix

    func testStoryMatrix() throws { try runMatrix(DuoAuditManifest.story(), family: "story") }
    func testWorkoutMatrix() throws { try runMatrix(DuoAuditManifest.workout(), family: "workout") }
    func testOtherScreensMatrix() throws {
        try runMatrix(DuoAuditManifest.rating() + DuoAuditManifest.home() + DuoAuditManifest.complete()
                      + DuoAuditManifest.roots() + DuoAuditManifest.sheet(), family: "other")
    }

    /// A cell: one state, posture and text size.
    private struct Cell: Hashable {
        let screen, state, variant, posture: String
        let size: DynamicTypeSize
    }

    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private static var savesPictures: Bool {
        let environment = ProcessInfo.processInfo.environment
        return (environment["DUO_AUDIT_PICTURES"] ?? environment["TEST_RUNNER_DUO_AUDIT_PICTURES"]) == "1"
    }

    private static func sizeName(_ size: DynamicTypeSize) -> String { size == .large ? "large" : "ax5" }

    /// An iPhone SE shows a sheet in a Duo-sized window as a narrow card, which no Duo does.
    private static var drawsSheetsAsCards: Bool { UIScreen.main.bounds.width < 390 }

    /// Renders every cell, compares its violations with the ledger, then checks every ledger entry was used.
    private func runMatrix(_ allStates: [ScreenState], family: String,
                           fixtures: [PostureFixture] = DuoPostureFixtures.all) throws {
        let states = allStates.filter { !Self.drawsSheetsAsCards || $0.screen != "sheet" }
        if states.count < allStates.count {
            print("DuoAudit \(family): sheets not audited, because this narrow iPhone draws them as cards")
        }
        let started = Date()
        var failures: [String] = []
        var findings: [String] = []
        // Which (state, posture) pairs each entry was seen in.
        var used: [KnownFailure: Set<String>] = [:]
        var cells = 0, pictures = 0
        // "screen|state|variant|posture" to the sizes drawn there: an entry whose cell is not drawn is not judged.
        var drawnCells: [String: [DynamicTypeSize]] = [:]
        for state in states {
            for fixture in DuoPostureFixtures.tiered(fixtures, in: "DuoAudit \(state.key)") {
                var standard: AuditReading?
                // Short: standard text everywhere, and the largest in the narrowest window.
                for size in state.sizes where TestTier.isDeep || size == .large || fixture.name == "closed" {
                    drawnCells["\(state.screen)|\(state.state)|\(fixture.name)", default: []].append(size)
                    let cell = Cell(screen: state.screen, state: state.state, variant: state.variant,
                                    posture: fixture.name, size: size)
                    let (found, count, reading) = try autoreleasepool { try audit(state, fixture: fixture, size: size) }
                    cells += 1
                    pictures += count
                    // Every screen scales, so two sizes laid out alike mean the larger one never reached it.
                    if size.isAccessibilitySize, reading == standard {
                        failures.append("\(cell.screen)-\(cell.state)-\(cell.variant)-\(cell.posture): is laid out the same "
                                        + "at both text sizes, so the largest text was never audited")
                    }
                    if size == .large { standard = reading }
                    let ledger = fixture.isDuo ? DuoAuditKnownFailures.all : DuoAuditPhoneBaseline.all
                    let entries = ledger.filter {
                        $0.matches(screen: cell.screen, state: cell.state, variant: cell.variant, posture: cell.posture,
                                   size: size)
                    }
                    let allowed = Set(entries.map(\.id))
                    let actual = Set(found.map(\.id))
                    for entry in entries where actual.contains(entry.id) {
                        used[entry, default: []].insert("\(cell.state)|\(cell.posture)")
                    }
                    let name = "\(cell.screen)-\(cell.state)-\(cell.variant)-\(cell.posture)-\(Self.sizeName(size))"
                    for violation in found.sorted(by: { $0.id < $1.id }) {
                        findings.append("\(name) \(violation.id) \(violation.detail)")
                    }
                    for new in actual.subtracting(allowed).sorted() {
                        let detail = found.first { $0.id == new }?.detail ?? ""
                        failures.append("\(name): new \(new) — \(detail)")
                    }
                    for fixed in allowed.subtracting(actual).sorted() {
                        failures.append("\(name): fixed \(fixed) — remove its entry for this cell")
                    }
                }
            }
        }
        // Hygiene: every entry for these screens matched, in every state and posture it lists.
        let screens = Set(states.map(\.screen))
        for entry in DuoAuditKnownFailures.all + DuoAuditPhoneBaseline.all
        where screens.contains(entry.screen) && entry.appliesHere {
            for state in entry.states {
                for posture in entry.postures where !(used[entry]?.contains("\(state)|\(posture)") ?? false)
                    && (drawnCells["\(entry.screen)|\(state)|\(posture)"] ?? []).contains { entry.sizes?.contains($0) ?? true } {
                    failures.append("unused entry \(entry.screen) \(state) \(posture) \(entry.id)")
                }
            }
        }
        writeFindings(findings, family: family)
        let seconds = Date().timeIntervalSince(started)
        print("DuoAudit \(family): \(cells) cells, \(pictures) pictures in \(String(format: "%.1f", seconds)) s, "
              + "\(findings.count) findings")
        XCTAssertTrue(failures.isEmpty, "\(failures.count) audit mismatches:\n" + failures.joined(separator: "\n"))
    }

    /// What a cell's texts and scroll views measured.
    private struct AuditReading: Equatable {
        let records: [String: DesignAnchorRecord]
        let scrolls: [String: DesignScrollProbe]
    }

    /// One cell's violations, the pictures it took and what it measured. It is drawn only where her cut edge is inside
    /// the window or something must stay clear of her: once with her and once without.
    private func audit(_ state: ScreenState, fixture: PostureFixture,
                       size: DynamicTypeSize) throws -> ([DuoViolation], Int, AuditReading) {
        let chrome = fixture.chrome
        let pictures = Self.savesPictures
        let key = "\(state.key)-\(fixture.name)-\(Self.sizeName(size))"
        let screen = SnapshotHost.open(try state.make(fixture, size), dynamicTypeSize: size,
                                       eases: state.eases, colorScheme: state.colorScheme, chrome: chrome,
                                       scrollsToEnd: state.scrollsToEnd, scrollsTo: state.scrollsTo)
        defer { screen.close() }
        let result = screen.result
        let context = AuditContext(fixture: fixture, records: result.records, layouts: result.layouts,
                                   isAccessibilitySize: size.isAccessibilitySize)
        let required = state.required(context)
        // A lazy tile scrolled out of the window drops its anchor but can leave its tap target behind.
        let window = CGRect(origin: .zero, size: chrome.size)
        let tapTargets = state.scrollsTo == nil ? result.tapTargets : result.tapTargets.filter { $0.intersects(window) }
        var violations = DuoAudit.violations(records: result.records, scrolls: result.scrolls,
                                             required: required, chrome: chrome,
                                             isHandheld: fixture.isHandheld,
                                             isAccessibilitySize: size.isAccessibilitySize,
                                             tapTargets: tapTargets)
        var pictureCount = 0
        // Where she may not show, on pixels: under her cut edge, and in anything that must not cross her.
        var masks: [(ViolationID, CGRect)] = []
        if let art = state.art, let frame = result.records[art]?.frame {
            if size == .large, let mask = Self.cutEdgeMask(art: frame, window: chrome.size) {
                masks.append((ViolationID("R5", art, "cutEdge"), mask))
            }
            for requirement in required where requirement.clearOfArt {
                guard let strip = result.records[requirement.id]?.frame else { continue }
                masks.append((ViolationID("R5", requirement.id, "art"),
                              strip.intersection(CGRect(origin: .zero, size: chrome.size))))
            }
        }
        if !masks.isEmpty {
            let shown = screen.draw(scale: 1), hidden = screen.drawWithoutArt(scale: 1)
            pictureCount += 2
            for (id, mask) in masks {
                let changed = Self.differingPixels(shown, hidden, in: mask)
                if changed.count > max(4, changed.total / 500) {
                    violations.append(DuoViolation(id: id, detail: "\(changed.count) of \(changed.total) pixels show her in \(mask)"))
                }
            }
        }
        if pictures {
            let url = Self.repositoryRoot.appendingPathComponent("build/design/duo", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            // The audit judges pixels at scale 1; the picture is a render of its own, at 2.
            let sharp = try SnapshotHost.render(try state.make(fixture, size), frameId: "duo-audit-\(key)-picture",
                                                dynamicTypeSize: size, eases: state.eases,
                                                colorScheme: state.colorScheme, chrome: chrome, imageScale: 2,
                                                scrollsToEnd: state.scrollsToEnd, scrollsTo: state.scrollsTo)
            let image = DuoHardwareOverlay.compose(sharp.image, chrome: chrome)
            try image.pngData()?.write(to: url.appendingPathComponent("\(key).png"), options: .atomic)
        }
        return (violations, pictureCount, AuditReading(records: result.records, scrolls: result.scrolls))
    }

    /// The last 12 pt of her picture above its cut edge, inside the window: it must be covered (rule R5). Nil when
    /// the window's own edge cuts her.
    static func cutEdgeMask(art: CGRect, window: CGSize) -> CGRect? {
        let band: CGFloat = 12
        guard art.maxY < window.height - 0.5 else { return nil }
        let rect = CGRect(x: art.minX, y: art.maxY - band, width: art.width, height: band)
            .intersection(CGRect(origin: .zero, size: window))
        return rect.isNull || rect.width < 1 || rect.height < 1 ? nil : rect
    }

    static func differingPixels(_ first: UIImage, _ second: UIImage, in rect: CGRect) -> (count: Int, total: Int) {
        guard let a = pixels(first), let b = pixels(second), a.width == b.width, a.height == b.height else {
            return (0, 0)
        }
        let scale = first.scale
        let minX = max(0, Int(rect.minX * scale)), maxX = min(a.width, Int(rect.maxX * scale))
        let minY = max(0, Int(rect.minY * scale)), maxY = min(a.height, Int(rect.maxY * scale))
        var count = 0, total = 0
        for y in minY..<max(minY, maxY) {
            for x in minX..<max(minX, maxX) {
                let offset = (y * a.width + x) * 4
                total += 1
                if a.bytes[offset] == b.bytes[offset], a.bytes[offset + 1] == b.bytes[offset + 1],
                   a.bytes[offset + 2] == b.bytes[offset + 2] { continue }
                let difference = (0..<3).map { abs(Int(a.bytes[offset + $0]) - Int(b.bytes[offset + $0])) }.max() ?? 0
                if difference > 24 { count += 1 }
            }
        }
        return (count, total)
    }

    private static func pixels(_ image: UIImage) -> (bytes: [UInt8], width: Int, height: Int)? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width, height = cgImage.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: info.rawValue) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (bytes, width, height)
    }

    private func writeFindings(_ findings: [String], family: String) {
        let url = Self.repositoryRoot.appendingPathComponent("build/design/duo", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? (findings.joined(separator: "\n") + "\n").write(
            to: url.appendingPathComponent("audit-findings-\(family).txt"), atomically: true, encoding: .utf8)
    }

    // MARK: The rules' own proofs

    /// R6: a 44 pt box clipping its text fails even inside tall scroll content.
    func testClippedTextInsideTallScrollContentFails() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        let long = String(repeating: "A long line that wraps over several rows. ", count: 6)
        let view = ScrollView {
            VStack(spacing: 0) {
                Text(long)
                    .frame(height: 44)
                    .clipped()
                    .designAnchor("proof.text", role: .text, reference: Text(long))
                Color.clear.frame(height: 2000)
            }
            .designAuditScrollContent("proof")
        }
        .designAuditScrollViewport("proof")
        let result = try SnapshotHost.render(view, frameId: "duo-proof-r6-clip", chrome: fixture.chrome, imageScale: 1)
        let ids = DuoAudit.violations(records: result.records, scrolls: result.scrolls,
                                      required: [AuditRequirement(id: "proof.text", role: .text)],
                                      chrome: fixture.chrome, isHandheld: false, isAccessibilitySize: false).map(\.id)
        XCTAssertTrue(ids.contains(ViolationID("R6", "proof.text", "height")), "\(ids)")
    }

    /// R6: text below the viewport that the content does not reach (content framed to the viewport) fails; the same
    /// text in content that reaches it passes.
    func testTextTheScrollCannotReachFails() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        func view(framesContent: Bool) -> some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 1200)
                    Text("Past the fold").designAnchor("proof.text", role: .text, reference: Text("Past the fold"))
                }
                .frame(height: framesContent ? 400 : nil, alignment: .top)
                .designAuditScrollContent("proof")
            }
            .frame(height: 400)
            .designAuditScrollViewport("proof")
        }
        for framesContent in [false, true] {
            let result = try SnapshotHost.render(view(framesContent: framesContent), frameId: "duo-proof-r6-reach",
                                                 chrome: fixture.chrome, imageScale: 1)
            let ids = DuoAudit.violations(records: result.records, scrolls: result.scrolls,
                                          required: [AuditRequirement(id: "proof.text", role: .text)],
                                          chrome: fixture.chrome, isHandheld: false, isAccessibilitySize: false)
                .map(\.id)
            XCTAssertEqual(ids.contains(ViolationID("R6", "proof.text", "clip")), framesContent, "\(ids)")
        }
    }

    /// R5's pixel check: an opaque panel over her cut edge passes; a side gap, a translucent panel and art drawn over
    /// the panel each fail.
    func testCutEdgeCheckPassesOnlyAnOpaquePanelInFront() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        let size = fixture.chrome.size
        func scene(gap: CGFloat, opacity: Double, artInFront: Bool) -> some View {
            ZStack(alignment: .topLeading) {
                Color.blue
                Color.red
                    .frame(width: 300, height: 600)
                    .designAnchor("proof.art", role: .art)
                    .offset(x: 40, y: 0)
                    .zIndex(artInFront ? 2 : 0)
                Color.white.opacity(opacity)
                    .frame(width: size.width - gap, height: size.height - 560)
                    .offset(x: gap, y: 560)
                    .zIndex(1)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .ignoresSafeArea()
        }
        let cases: [(String, CGFloat, Double, Bool, Bool)] = [("opaque", 0, 1, false, false), ("gap", 60, 1, false, true),
                                                              ("translucent", 0, 0.6, false, true),
                                                              ("artInFront", 0, 1, true, true)]
        for (name, gap, opacity, front, fails) in cases {
            let shown = try SnapshotHost.render(scene(gap: gap, opacity: opacity, artInFront: front),
                                                frameId: "duo-proof-r5-\(name)", chrome: fixture.chrome, imageScale: 1)
            let hidden = try SnapshotHost.render(scene(gap: gap, opacity: opacity, artInFront: front),
                                                 frameId: "duo-proof-r5-\(name)-hidden", chrome: fixture.chrome,
                                                 hidesArt: true, imageScale: 1)
            let art = try XCTUnwrap(shown.records["proof.art"]?.frame)
            let mask = try XCTUnwrap(Self.cutEdgeMask(art: art, window: size))
            let changed = Self.differingPixels(shown.image, hidden.image, in: mask)
            XCTAssertEqual(changed.count > max(4, changed.total / 500), fails, "\(name): \(changed)")
        }
    }

    /// The pure rules on literal frames: each one fires on a planted defect and stays quiet on a clean frame.
    func testEachRuleFiresOnAPlantedDefect() throws {
        let chrome = try XCTUnwrap(DuoPostureFixtures.named("closed")).chrome
        func record(_ frame: CGRect, _ role: DesignAnchorRole, count: Int = 1, text: DesignTextProbe? = nil,
                    scroll: String? = nil, scale: CGFloat = 1) -> DesignAnchorRecord {
            DesignAnchorRecord(frame: frame, role: role, planned: nil, count: count, text: text, scroll: scroll,
                               scale: scale)
        }
        let column = try XCTUnwrap(chrome.dockColumn(count: 1))
        let records: [String: DesignAnchorRecord] = [
            "clean": record(column, .control),
            "onCutout": record(CGRect(x: 400, y: 29, width: 44, height: 44), .control),
            "small": record(CGRect(x: 20, y: 300, width: 40, height: 40), .control),
            "overlapA": record(CGRect(x: 20, y: 400, width: 44, height: 44), .control),
            "overlapB": record(CGRect(x: 30, y: 410, width: 44, height: 44), .control),
            "moved": record(column.offsetBy(dx: 0, dy: 120), .control),
            "underStrip": record(CGRect(x: 300, y: 300, width: 120, height: 30), .text),
            "short": record(CGRect(x: 0, y: 500, width: 382, height: 160), .panel),
            "truncated": record(CGRect(x: 20, y: 200, width: 100, height: 20), .text,
                                text: DesignTextProbe(wrappedHeight: 20, idealWidth: 180, singleLine: true)),
            "farSide": record(CGRect(x: 20, y: 250, width: 44, height: 44), .control),
            "covered": record(CGRect(x: 40, y: 480, width: 44, height: 44), .control),
            "twice": record(CGRect(x: 100, y: 100, width: 10, height: 10), .other, count: 2),
            // F7: a single line that fits sideways but not upright, even at its smallest scale.
            "squashed": record(CGRect(x: 20, y: 560, width: 200, height: 5), .text,
                               text: DesignTextProbe(wrappedHeight: 80, idealWidth: 200, singleLine: true,
                                                     minimumScale: 0.2, idealHeight: 80)),
            // Drawn scaled, as iOS 27 draws a sheet: its layout frame holds its text, and the same text too tall fails.
            "scaled": record(CGRect(x: 20, y: 580, width: 192, height: 32.3), .text,
                             text: DesignTextProbe(wrappedHeight: 33.6, idealWidth: 200, singleLine: false), scale: 0.96),
            "scaledShort": record(CGRect(x: 20, y: 620, width: 192, height: 30), .text,
                                  text: DesignTextProbe(wrappedHeight: 33.6, idealWidth: 200, singleLine: false),
                                  scale: 0.96),
            // F1: a system tab button on the clock is judged like any control; scroll content may pass under it.
            "tabOnClock": record(CGRect(x: 390, y: 100, width: 60, height: 48), .control),
            "tabOverList": record(CGRect(x: 120, y: 620, width: 60, height: 48), .control),
            "listRow": record(CGRect(x: 100, y: 630, width: 100, height: 44), .control, scroll: "list"),
            // F9: a switch whose row takes taps only on its label has dead strips beside the switch.
            "deadRow": record(CGRect(x: 120, y: 120, width: 240, height: 52), .control),
            "deadRow.switch": record(CGRect(x: 300, y: 130, width: 51, height: 31), .control),
            "liveRow": record(CGRect(x: 120, y: 420, width: 240, height: 52), .control),
            "liveRow.switch": record(CGRect(x: 300, y: 430, width: 51, height: 31), .control)
        ]
        func nativeSwitch(of row: String) -> AuditRequirement {
            var requirement = AuditRequirement(id: "\(row).switch", role: .control)
            requirement.within = row
            requirement.isNativeSwitch = true
            return requirement
        }
        let required = [
            AuditRequirement(id: "clean", role: .control, planned: column, dock: true),
            AuditRequirement(id: "onCutout", role: .control),
            AuditRequirement(id: "small", role: .control),
            AuditRequirement(id: "overlapA", role: .control),
            AuditRequirement(id: "overlapB", role: .control),
            AuditRequirement(id: "moved", role: .control, planned: column.offsetBy(dx: 0, dy: 90)),
            AuditRequirement(id: "underStrip", role: .text, composite: true),
            AuditRequirement(id: "short", role: .panel, bottomSurface: 0...382),
            AuditRequirement(id: "truncated", role: .text),
            AuditRequirement(id: "farSide", role: .control, dock: true),
            AuditRequirement(id: "covered", role: .control, clearOf: ["short"]),
            AuditRequirement(id: "twice", role: .other),
            AuditRequirement(id: "absent", role: .text),
            AuditRequirement(id: "squashed", role: .text),
            AuditRequirement(id: "scaled", role: .text),
            AuditRequirement(id: "scaledShort", role: .text),
            AuditRequirement(id: "tabOnClock", role: .control, isSystemBar: true),
            AuditRequirement(id: "tabOverList", role: .control, isSystemBar: true),
            AuditRequirement(id: "listRow", role: .control),
            AuditRequirement(id: "tabAbsent", role: .control, isSystemBar: true),
            AuditRequirement(id: "deadRow", role: .control), nativeSwitch(of: "deadRow"),
            AuditRequirement(id: "liveRow", role: .control), nativeSwitch(of: "liveRow")
        ]
        // The label's share of the first row, and the whole of the second.
        let taps = [CGRect(x: 120, y: 120, width: 180, height: 52), CGRect(x: 120, y: 420, width: 240, height: 52)]
        let ids = Set(DuoAudit.violations(records: records, scrolls: [:], required: required, chrome: chrome,
                                          isHandheld: true, isAccessibilitySize: false, tapTargets: taps).map(\.id))
        let expected: Set<ViolationID> = [
            ViolationID("R1", "onCutout", "cutout"), ViolationID("R1", "onCutout", "clock"),
            ViolationID("R2", "small", "size"), ViolationID("R2", "overlapA", "overlapB"),
            ViolationID("R2", "covered", "short"),
            ViolationID("R3", "moved", "planned"), ViolationID("R4", "underStrip", "strip"),
            ViolationID("R5", "short", "bottom"), ViolationID("R6", "truncated", "width"),
            ViolationID("R4", "farSide", "strip"), ViolationID("R9", "farSide", "strip"),
            ViolationID("M", "twice", "duplicate"), ViolationID("M", "absent", "missing"),
            ViolationID("R6", "squashed", "height"), ViolationID("R6", "scaledShort", "height"),
            ViolationID("R1", "tabOnClock", "clock"), ViolationID("M", "tabAbsent", "missing"),
            ViolationID("R2", "deadRow.switch", "row")
        ]
        XCTAssertEqual(ids, expected)
    }

    /// Scrolled content may lie on the camera or a flat fold only where its scroll can bring it clear, and never across
    /// an upright fold.
    func testScrolledContentPassesOnlyWhereItsScrollCanBringItClear() throws {
        let laptop = try XCTUnwrap(DuoPostureFixtures.named("laptop")).chrome
        let book = try XCTUnwrap(DuoPostureFixtures.named("book")).chrome
        func violates(_ chrome: WindowChrome, _ scroll: DesignScrollProbe?) throws -> Bool {
            let fold = try XCTUnwrap(chrome.divisions.first { $0.isActive }).frame
            var tile = AuditRequirement(id: "tile", role: .control)
            tile.mayScrollPast = true
            let record = DesignAnchorRecord(frame: CGRect(x: fold.midX - 22, y: fold.midY - 22, width: 44, height: 44),
                                            role: .control, planned: nil, count: 1, text: nil, scroll: "page")
            return DuoAudit.violations(records: ["tile": record], scrolls: scroll.map { ["page": $0] } ?? [:],
                                       required: [tile], chrome: chrome, isHandheld: false, isAccessibilitySize: false)
                .contains { $0.id == ViolationID("R1", "tile", "division") }
        }
        /// A page filling the window that can still be drawn `room` further down, to show what is above it.
        func page(_ chrome: WindowChrome, room: CGFloat, enabled: Bool = true) -> DesignScrollProbe {
            let window = CGRect(origin: .zero, size: chrome.size)
            return DesignScrollProbe(viewport: window, content: CGRect(x: 0, y: -room, width: window.width,
                                                                       height: window.height + room), enabled: enabled)
        }
        XCTAssertFalse(try violates(laptop, page(laptop, room: 100)), "it can move below the fold")
        XCTAssertTrue(try violates(laptop, nil), "no probe")
        XCTAssertTrue(try violates(laptop, page(laptop, room: 100, enabled: false)), "disabled")
        XCTAssertTrue(try violates(laptop, page(laptop, room: 10)), "too little to scroll")
        XCTAssertTrue(try violates(book, page(book, room: 100)), "an upright fold")
    }

    /// Each of two blocks may be passed alone while no one place clears both: a 100 pt item between a clock that ends at
    /// 120 and a fold that starts at 180 fits below the clock only on the fold, and above the fold only on the clock.
    func testScrolledContentMustClearEveryBlockInOnePlace() throws {
        func rules(foldAt y: CGFloat) -> Set<String> {
            var chrome = WindowChrome.unknown
            chrome.size = CGSize(width: 400, height: 300)
            chrome.occlusions = [.init(kind: .clock, region: .init(frame: CGRect(x: 0, y: 0, width: 400, height: 112)),
                                       isFallback: false)]
            chrome.divisions = [.init(region: .init(frame: CGRect(x: 0, y: y, width: 400, height: 40)), isActive: true,
                                      isFallback: false)]
            var tile = AuditRequirement(id: "tile", role: .card)
            tile.mayScrollPast = true
            let record = DesignAnchorRecord(frame: CGRect(x: 100, y: 100, width: 100, height: 100), role: .card,
                                            planned: nil, count: 1, text: nil, scroll: "page")
            let page = DesignScrollProbe(viewport: CGRect(x: 0, y: 0, width: 400, height: 300),
                                         content: CGRect(x: 0, y: -100, width: 400, height: 500), enabled: true)
            return Set(DuoAudit.violations(records: ["tile": record], scrolls: ["page": page], required: [tile],
                                           chrome: chrome, isHandheld: false, isAccessibilitySize: false)
                .filter { $0.id.rule == "R1" }.map(\.id.counterpart))
        }
        XCTAssertEqual(rules(foldAt: 180), ["clock", "division"], "60 pt between them, 80 pt below")
        XCTAssertEqual(rules(foldAt: 160), [], "100 pt below the fold")
    }

    /// A tent's squeezed column started 2.7 pt from the screen's top edge, and no rule said so.
    func testAButtonNearTheWindowsEdgeIsFound() throws {
        let chrome = try XCTUnwrap(DuoPostureFixtures.named("tentRight")).chrome
        let strip = try XCTUnwrap(chrome.strip)
        let x = strip.rect.midX - 22
        func record(_ x: CGFloat, _ y: CGFloat) -> DesignAnchorRecord {
            DesignAnchorRecord(frame: CGRect(x: x, y: y, width: 44, height: 44), role: .control, planned: nil, count: 1,
                               text: nil, scroll: nil)
        }
        let records = ["clear": record(x, 20), "top": record(x, 2.7), "side": record(x + 8, 120),
                       "homeIndicator": record(x, 400),
                       // In the content, where nothing is a dock button.
                       "elsewhere": record(20, 2)]
        let ids = Set(DuoAudit.violations(
            records: records, scrolls: [:],
            required: records.keys.sorted().map { AuditRequirement(id: $0, role: .control) },
            chrome: chrome, isHandheld: false, isAccessibilitySize: false
        ).map(\.id).filter { $0.counterpart == "edge" })
        XCTAssertEqual(ids, [ViolationID("R4", "top", "edge"), ViolationID("R4", "side", "edge"),
                             ViolationID("R4", "homeIndicator", "edge")])
    }

    /// What the audit used to miss: a control nothing requires, a small target's waiver hiding that it left the window,
    /// a target its scroll view can never show, and text with nothing to measure it by.
    func testTheAuditCatchesDefectsItUsedToMiss() throws {
        let chrome = try XCTUnwrap(DuoPostureFixtures.named("pro")).chrome
        func record(_ frame: CGRect, _ role: DesignAnchorRole, scroll: String? = nil) -> DesignAnchorRecord {
            DesignAnchorRecord(frame: frame, role: role, planned: nil, count: 1, text: nil, scroll: scroll)
        }
        let records: [String: DesignAnchorRecord] = [
            "unlisted": record(CGRect(x: 20, y: 100, width: 44, height: 44), .control),
            "gone": record(CGRect(x: 500, y: 200, width: 40, height: 40), .control),
            "sideways": record(CGRect(x: 250, y: 300, width: 44, height: 44), .control, scroll: "list"),
            "below": record(CGRect(x: 100, y: 900, width: 44, height: 44), .control, scroll: "list"),
            "framed": record(CGRect(x: 20, y: 400, width: 100, height: 44), .control),
            "counter": record(CGRect(x: 20, y: 500, width: 30, height: 40), .text)
        ]
        let scroll = DesignScrollProbe(viewport: CGRect(x: 20, y: 0, width: 200, height: 800),
                                       content: CGRect(x: 20, y: 0, width: 300, height: 1200))
        let ids = Set(DuoAudit.violations(
            records: records, scrolls: ["list": scroll],
            required: ["gone", "sideways", "below", "framed"].map { AuditRequirement(id: $0, role: .control) }
                + [AuditRequirement(id: "counter", role: .text)],
            chrome: chrome, isHandheld: false, isAccessibilitySize: false,
            // A 20 pt button in a 44 pt frame, and a button with no anchor at all.
            tapTargets: [CGRect(x: 20, y: 412, width: 100, height: 20), CGRect(x: 20, y: 600, width: 44, height: 44)]
        ).map(\.id))
        let expected: Set<ViolationID> = [
            ViolationID("M", "unlisted", "unlisted"), ViolationID("M", "tapTarget", "unanchored"),
            ViolationID("R2", "gone", "size"), ViolationID("R2", "gone", "window"),
            ViolationID("R2", "sideways", "scroll"), ViolationID("R2", "framed", "size"),
            ViolationID("M", "counter", "probe")
        ]
        XCTAssertEqual(ids, expected)
    }

    /// The tab bar probe is real: the shell's five buttons are found where the system draws them, along the bottom.
    func testTheNativeTabBarButtonsAreMeasured() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        let result = try SnapshotHost.render(PostureFixtures.designTabView(), frameId: "duo-proof-tab-bar",
                                             chrome: fixture.chrome, imageScale: 1)
        let tabs = result.records.filter { $0.key.hasPrefix("tabBar.") }.sorted { $0.key < $1.key }.map(\.value.frame)
        XCTAssertEqual(tabs.count, 5, "\(tabs)")
        for tab in tabs {
            XCTAssertGreaterThan(tab.midY, fixture.chrome.size.height * 0.8, "\(tabs)")
        }
        XCTAssertEqual(tabs.map(\.midX), tabs.map(\.midX).sorted(), "\(tabs)")
    }

    /// The probe is real: a drawn `TapButton` without an anchor is found, and an anchored one is not reported.
    func testADrawnTapButtonWithoutAnAnchorIsFound() throws {
        let fixture = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        let view = VStack(spacing: 40) {
            TapButton("Anchored") {}.frame(width: 120, height: 44).designAnchor("proof.button", role: .control)
            TapButton(action: {}) { Color.red.frame(width: 80, height: 50) }
        }
        let result = try SnapshotHost.render(view, frameId: "duo-proof-tap-target", chrome: fixture.chrome,
                                             imageScale: 1)
        XCTAssertEqual(result.tapTargets.count, 2)
        let (claimed, unanchored) = DuoAudit.claim(result.tapTargets,
                                                   by: result.records.filter { $0.value.role == .control })
        XCTAssertEqual(Array(claimed.keys), ["proof.button"])
        XCTAssertEqual(unanchored.map(\.size), [CGSize(width: 80, height: 50)])
    }

    /// A ledger entry matches its own cells and no other, and a variant-less entry matches every variant.
    func testLedgerMatchingIsPerCell() {
        let entry = KnownFailure(screen: "story", states: ["line"], postures: ["tentRight"], sizes: [.large],
                                 id: ViolationID("R1", "story.skip", "cutout"), note: "test")
        XCTAssertTrue(entry.matches(screen: "story", state: "line", variant: "long", posture: "tentRight", size: .large))
        XCTAssertFalse(entry.matches(screen: "story", state: "line", variant: "base", posture: "tentLeft", size: .large))
        XCTAssertFalse(entry.matches(screen: "story", state: "line", variant: "base", posture: "tentRight",
                                     size: .accessibility5))
        var scoped = entry
        scoped.variant = "long"
        XCTAssertFalse(scoped.matches(screen: "story", state: "line", variant: "base", posture: "tentRight", size: .large))
    }

    // MARK: Fuzz

    /// Random windows within ±12 % of each posture, the clock at either end of the strip and 60...220 pt tall, the
    /// cutout moved up to 20 pt, and each of clock, cutout and division dropped from the report at random: every
    /// layout stays finite and inside the window, and its planned controls keep R1 and R2.
    func testLayoutsHoldOnRandomWindows() {
        let seed = UInt64(ProcessInfo.processInfo.environment["DUO_FUZZ_SEED"] ?? "") ?? 0x5EED_D0_0
        var random = AuditRandom(seed: seed)
        // Each finding is "<posture>: <layout> <element> <check>", numbers left out, with its first example.
        var found: [String: String] = [:]
        for entry in DuoPostures.all {
            for caseIndex in 0..<200 {
                let size = CGSize(width: (entry.size.width * random.next(in: 0.88...1.12)).rounded(),
                                  height: (entry.size.height * random.next(in: 0.88...1.12)).rounded())
                var occlusions: [WindowChrome.Occlusion] = []
                // A posture without a clock or cutout (the left split) is fuzzed for size and division only.
                if let measuredClock = entry.clock, let measuredCutout = entry.cutout {
                    var clock = DuoPostures.reanchor(measuredClock, from: entry.size, to: size)
                    clock.size.height = random.next(in: 60...220)
                    clock.origin.y = random.next(in: 0...1) < 0.5 ? 0 : size.height - clock.height
                    var cutout = DuoPostures.reanchor(measuredCutout, from: entry.size, to: size)
                    cutout.origin.x += random.next(in: -20...20)
                    cutout.origin.y = max(0, cutout.origin.y + random.next(in: -20...20))
                    if random.next(in: 0...1) < 0.7 {
                        occlusions.append(.init(kind: .clock, region: .init(frame: clock), isFallback: false))
                    }
                    if random.next(in: 0...1) < 0.7 {
                        occlusions.append(.init(kind: .cutout, region: .init(frame: cutout), isFallback: false))
                    }
                }
                var divisions: [WindowChrome.Division] = []
                if let division = entry.division, random.next(in: 0...1) < 0.7 {
                    divisions = [.init(region: .init(frame: DuoPostures.reanchor(division.frame, from: entry.size,
                                                                                 to: size),
                                                     margins: division.region.margins),
                                       isActive: division.isActive, isFallback: false)]
                }
                let chrome = WindowChrome.resolved(size: size, safeInsets: entry.safeInsets, divisions: divisions,
                                                   occlusions: occlusions)
                for (category, detail) in Self.fuzzChecks(chrome) where found["\(entry.name): \(category)"] == nil {
                    found["\(entry.name): \(category)"] = "#\(caseIndex) \(size) \(detail)"
                }
            }
        }
        let known = Dictionary(uniqueKeysWithValues: DuoAuditKnownFailures.fuzz.map { ($0.finding, $0.note) })
        let new = Set(found.keys).subtracting(known.keys).sorted()
        let fixed = Set(known.keys).subtracting(found.keys).sorted()
        writeFindings(found.keys.sorted().map { "\($0) — \(found[$0] ?? "")" }, family: "fuzz")
        XCTAssertTrue(new.isEmpty, "seed \(seed): new fuzz findings:\n"
                      + new.map { "\($0) — \(found[$0] ?? "")" }.joined(separator: "\n"))
        XCTAssertTrue(fixed.isEmpty, "seed \(seed): fixed, remove from the ledger:\n" + fixed.joined(separator: "\n"))
    }

    /// Findings as (category without numbers, detail).
    static func fuzzChecks(_ chrome: WindowChrome) -> [(String, String)] {
        var failures: [(String, String)] = []
        let window = CGRect(origin: .zero, size: chrome.size)
        func finite(_ value: Any, _ name: String) {
            for child in Mirror(reflecting: value).children {
                let field = "\(name).\(child.label ?? "?")"
                if let rect = child.value as? CGRect {
                    if !rect.isNull, ![rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite)
                        || rect.width < -0.001 || rect.height < -0.001 {
                        failures.append(("\(field) not finite", "\(rect)"))
                    }
                } else if let number = child.value as? CGFloat, !number.isFinite {
                    failures.append(("\(field) not finite", "\(number)"))
                }
            }
        }
        func targets(_ rects: [(String, CGRect)], _ name: String) {
            for (index, (id, rect)) in rects.enumerated() {
                if !window.insetBy(dx: -0.5, dy: -0.5).contains(rect) {
                    failures.append(("\(name) \(id) leaves the window", "\(rect)"))
                }
                if rect.width < 43.5 || rect.height < 43.5 { failures.append(("\(name) \(id) under 44 pt", "\(rect)")) }
                if !chrome.clear(rect) {
                    failures.append(("\(name) \(id) meets an occlusion (R1)", "\(rect) \(chrome.occlusions.map(\.frame))"))
                }
                for (other, second) in rects[(index + 1)...] where rect.intersection(second).width > 2
                    && rect.intersection(second).height > 2 {
                    failures.append(("\(name) \(id) overlaps \(other)", "\(rect) \(second)"))
                }
            }
        }
        for dialogue in [CGFloat(118), 200, 400] {
            let story = StoryLayout.make(container: chrome.size, safeInsets: chrome.safeInsets,
                                         scaledDialogueHeight: dialogue, chrome: chrome)
            finite(story, "story")
            if story.controlsAxis == .vertical {
                targets(StoryControl.allCases.map { ("\($0)", story.place($0, over: story.panel, atMenu: false)) }
                    .sorted { $0.0 < $1.0 }, "story")
            }
            // The sheet never enters the strip, nor meets a button, at any height of chooser.
            for sheet in [story.panel, story.panel(choicesHeight: 0), story.panel(choicesHeight: 10_000)] {
                if let strip = chrome.strip, sheet.intersection(strip.rect).width > 0.5 {
                    failures.append(("story panel enters the strip", "\(sheet) \(strip.rect)"))
                }
                for control in StoryControl.allCases
                where story.place(control, over: sheet, atMenu: false).intersects(sheet) {
                    failures.append(("story \(control) meets the panel", "\(sheet)"))
                }
            }
        }
        for accessibility in [false, true] {
            finite(HomeLayout.make(chrome: chrome, isAccessibilitySize: accessibility), "home")
        }
        let hud = WorkoutHUDLayout.make(chrome: chrome)
        finite(hud, "hud")
        let local = CGSize(width: chrome.size.width - chrome.safeInsets.leading - chrome.safeInsets.trailing,
                           height: chrome.size.height - chrome.safeInsets.top - chrome.safeInsets.bottom)
        finite(hud.regions(in: local), "hud.regions")
        if let slots = hud.slots(in: local) { finite(slots, "hud.slots") }
        if hud.column != nil {
            let controls = WorkoutHUDLayout.Control.allCases.compactMap { control -> (String, CGRect)? in
                hud.dockedControlCenter(control, in: local).map {
                    ("\(control)", CGRect(x: $0.x - 22 + chrome.safeInsets.leading, y: $0.y - 22 + chrome.safeInsets.top,
                                          width: 44, height: 44))
                }
            }
            targets(controls, "hud.dock")
        }
        for rows in [0, 3, 12] {
            let complete = WorkoutCompleteLayout.make(frame: window, shape: chrome.shape, isMirrored: chrome.isMirrored,
                                                      rowCount: rows, offersHistory: true)
            finite(complete, "complete")
            if complete.isSplit {
                targets([("close", complete.close), ("done", complete.done), ("history", complete.history)], "complete")
            }
        }
        finite(StoryRatingLayout.make(frame: window, shape: chrome.shape), "rating")
        return failures
    }

    // MARK: Transitions (R7)

    /// Every ordered pair of the postures, as one walk that takes each change once. In the short run each posture once,
    /// and back to the first: what a change can lose (the page, the offset, the set) does not depend on the pair.
    static var everyChange: [Int] {
        let count = DuoPostureFixtures.duo.count
        guard TestTier.isDeep else { return Array(0..<count) + [0] }
        var unused = (0..<count).map { from in (0..<count).filter { $0 != from } }
        var stack = [0], walk: [Int] = []
        while let top = stack.last {
            if let next = unused[top].popLast() { stack.append(next) } else { walk.append(stack.removeLast()) }
        }
        return walk.reversed()
    }

    private func settle(_ window: UIWindow) {
        for _ in 0..<6 {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            // Only the hosting view's own layout moves UIKit's views, such as a scroll view, to the new frames.
            window.rootViewController?.view.setNeedsLayout()
            window.rootViewController?.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }

    private func host<Content: View>(_ content: Content) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 951, height: 951))
        window.rootViewController = UIHostingController(rootView: content)
        window.makeKeyAndVisible()
        settle(window)
        return window
    }

    private func scrollViews(_ view: UIView) -> [UIScrollView] {
        ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
    }

    func testStoryKeepsTheLineThroughEveryPostureChange() throws {
        let walk = Self.everyChange
        XCTAssertEqual(walk.count, TestTier.isDeep ? 111 : 12, "110 changes, or 11")
        let model = try DuoAuditManifest.storyModel(state: "line", long: true)
        let box = ChromeBox(chrome: DuoPostureFixtures.duo[walk[0]].chrome)
        let window = host(ChromeStoryHost(box: box, model: model))
        defer { window.isHidden = true }
        let line = try XCTUnwrap(model.line?.id)
        let scroll = try XCTUnwrap(scrollViews(window).first)
        scroll.contentOffset.y = 20
        for index in walk.dropFirst() {
            let fixture = DuoPostureFixtures.duo[index]
            box.chrome = fixture.chrome
            settle(window)
            XCTAssertEqual(model.line?.id, line, fixture.name)
            XCTAssertTrue(scrollViews(window).first === scroll, "\(fixture.name): the same scroll view")
            if scroll.contentSize.height > scroll.bounds.height + 20 {
                XCTAssertEqual(scroll.contentOffset.y, 20, accuracy: 1, "\(fixture.name): the scroll offset")
            } else {
                // Everything fits here, so the offset rightly returns to the top; set it again for the next.
                scroll.contentOffset.y = 20
            }
        }
    }

    /// The chooser's own scroll view, found by the frame its probe reports (the hidden last line has one too), keeps its
    /// identity, offset and page through every fold and turn.
    func testStoryKeepsTheChooserThroughEveryPostureChange() throws {
        let walk = Self.everyChange
        let registry = DesignAnchorRegistry.shared
        registry.reset()
        registry.activeScope = 90_210
        defer {
            registry.activeScope = 0
            registry.reset()
        }
        let model = try DuoAuditManifest.storyModel(state: "chooserRoot", long: true)
        let box = ChromeBox(chrome: DuoPostureFixtures.duo[walk[0]].chrome)
        let window = host(ChromeStoryHost(box: box, model: model)
            .environment(\.designAuditEnabled, true)
            .environment(\.designAnchorScope, registry.activeScope))
        defer { window.isHidden = true }
        // The first page is read once, when the chooser is made. From here a chooser made anew opens the first page.
        box.page = .root
        settle(window)

        func chooserScroll(_ label: String) throws -> UIScrollView {
            // The list may settle on another height, cut part way through a row, once its rows are measured again.
            for _ in 0..<20 {
                let viewport = try XCTUnwrap(registry.scrolls["story.choices"], label).viewport
                let matches = scrollViews(window).filter {
                    let frame = $0.convert($0.bounds, to: nil)
                    return abs(frame.minX - viewport.minX) < 1 && abs(frame.minY - viewport.minY) < 1
                        && abs(frame.width - viewport.width) < 1 && abs(frame.height - viewport.height) < 1
                }
                if let match = matches.first, matches.count == 1 { return match }
                settle(window)
            }
            XCTFail("\(label): no scroll view stands where the chooser's list is drawn")
            return try XCTUnwrap(nil, label)
        }
        func checkPage(_ label: String) {
            XCTAssertNotNil(registry.records["story.workout.entry11"], "\(label): still Quick Start's twelve")
            XCTAssertNil(registry.records["story.workout.today"], "\(label): not the first page")
            let layout = registry.layouts["story"] as? StoryLayout
            XCTAssertEqual(registry.records["story.back"]?.frame, layout?.stripBack, "\(label): the strip's Back")
        }

        let scroll = try chooserScroll("start")
        XCTAssertFalse(scroll === scrollViews(window).first, "the hidden line's scroll view comes first")
        checkPage("start")
        scroll.contentOffset.y = 20
        for index in walk.dropFirst() {
            let fixture = DuoPostureFixtures.duo[index]
            box.chrome = fixture.chrome
            settle(window)
            XCTAssertEqual(model.phase, .awaitingWorkout, fixture.name)
            checkPage(fixture.name)
            let now = try chooserScroll(fixture.name)
            XCTAssertTrue(now === scroll, "\(fixture.name): the same scroll view")
            XCTAssertGreaterThan(now.contentSize.height, now.bounds.height + 20, "\(fixture.name): the list scrolls")
            XCTAssertEqual(now.contentOffset.y, 20, accuracy: 1, "\(fixture.name): the scroll offset")
        }
    }

    /// On a laptop at the largest text only one line fits whole, so its end fades: until the last line is reached.
    func testTheFadeUnderCutTextGoesAtTheEnd() throws {
        let registry = DesignAnchorRegistry.shared
        registry.reset()
        registry.activeScope = 90_211
        defer {
            registry.activeScope = 0
            registry.reset()
        }
        let model = try DuoAuditManifest.storyModel(state: "line", long: true)
        let window = host(ChromeStoryHost(box: ChromeBox(chrome: try XCTUnwrap(DuoPostureFixtures.named("laptop")).chrome),
                                          model: model)
            .environment(\.dynamicTypeSize, .accessibility5)
            .environment(\.designAuditEnabled, true)
            .environment(\.designAnchorScope, registry.activeScope))
        defer { window.isHidden = true }
        settle(window)
        let scroll = try XCTUnwrap(scrollViews(window).first)
        let end = scroll.contentSize.height - scroll.bounds.height
        XCTAssertGreaterThan(end, 200)
        for (offset, fades) in [(CGFloat(0), true), (end - 30, true), (end, false), (40, true)] {
            scroll.contentOffset.y = offset
            settle(window)
            XCTAssertEqual(registry.records["story.line.fade"] != nil, fades, "scrolled to \(offset) of \(end)")
        }
    }

    // MARK: Turned like fresh

    private struct NeverRested: Error, CustomStringConvertible { let description: String }

    /// The screen once it is at rest: drawn, and exactly the same a tenth of a second later, with every measured place
    /// passed on in between (`TurningScreen.settle`): a busy machine can take two pictures before that. Throws where rest
    /// never comes.
    /// Every audited screen does rest: Reduce Motion stops the workout's ghost, and no layout here moves by itself.
    private func rested(_ screen: TurningScreen, _ label: String, attempts: Int = 40, seconds: Double = 0.1) throws -> [UInt8] {
        var isDrawn = false
        var last = try picture(screen.window)
        for _ in 0..<attempts {
            let isServed = screen.settle(for: seconds)
            let now = try picture(screen.window)
            isDrawn = stride(from: 0, to: now.count, by: 404).contains { now[$0] != now[0] }
            if isDrawn, isServed, now == last { return now }
            last = now
        }
        throw NeverRested(description: "\(label): \(isDrawn ? "never came to rest" : "was never drawn")")
    }

    /// Two blank windows are alike, so a blank one must fail and not count as a match.
    func testABlankScreenIsNotAtRest() throws {
        let state = try XCTUnwrap(DuoAuditManifest.story().first)
        let blank = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")), content: AnyView(Color.white.ignoresSafeArea()))
        defer { blank.close() }
        XCTAssertThrowsError(try rested(blank, "blank closed", attempts: 5)) { XCTAssertEqual("\($0)", "blank closed: was never drawn") }
    }

    /// The pictures show an animation on its way, so a screen that keeps moving is not at rest.
    func testAMovingScreenIsNotAtRest() throws {
        let state = try XCTUnwrap(DuoAuditManifest.story().first)
        let screen = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")), content: AnyView(Color.white.ignoresSafeArea()))
        defer { screen.close() }
        let dot = UIView(frame: CGRect(x: 0, y: 100, width: 60, height: 60))
        dot.backgroundColor = .black
        screen.window.addSubview(dot)
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 30
        slide.toValue = 400
        slide.duration = 7
        slide.repeatCount = .infinity
        dot.layer.add(slide, forKey: "slide")
        XCTAssertThrowsError(try rested(screen, "moving closed", attempts: 5)) {
            XCTAssertEqual("\($0)", "moving closed: never came to rest")
        }
    }

    /// Posture's photo cards leave the flat fold only once the main queue has passed on where they are. Until then two
    /// pictures are alike, with the cards still across the fold.
    func testAScreenWaitingForTheMainQueueIsNotAtRest() throws {
        let state = try XCTUnwrap(DuoAuditManifest.roots().first { $0.screen == "posture" })
        let laptop = try XCTUnwrap(DuoPostureFixtures.named("laptop"))
        try withAnimations {
            let fresh = try TurningScreen(state, in: laptop)
            let expected = try rested(fresh, "new in laptop")
            fresh.close()
            let screen = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")))
            defer { screen.close() }
            _ = try rested(screen, "closed")
            try screen.turn(to: laptop, order: 4, steps: 0..<2)
            /// What the check takes for the screen at rest, if anything.
            @MainActor func early() -> Result<[UInt8], Error> {
                Result {
                    try screen.turn(to: laptop, order: 4, steps: 2..<3)
                    return try rested(screen, "turned", attempts: 3)
                }
            }
            let done = expectation(description: "the last step")
            // The main queue serves nothing else while it runs this block.
            DispatchQueue.main.async {
                switch MainActor.assumeIsolated({ early() }) {
                case .success(let picture): XCTFail("taken for rest \(self.difference(expected, picture)) pixels off")
                case .failure(let error): XCTAssertEqual("\(error)", "turned: never came to rest")
                }
                done.fulfill()
            }
            wait(for: [done], timeout: 60)
            XCTAssertLessThan(difference(expected, try rested(screen, "turned")), 20)
        }
    }

    /// A measured place can cause another measurement before anything is seen to move. No time is given here, as on a
    /// machine too busy for more than one layout between two pictures.
    func testAMeasurementThatCausesAnotherIsWaitedFor() throws {
        let state = try XCTUnwrap(DuoAuditManifest.roots().first { $0.screen == "posture" })
        let start = StartsMeasuring()
        let screen = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")), content: AnyView(MeasuresAgain(start: start)))
        defer { screen.close() }
        let before = try rested(screen, "before")
        start.isOn = true
        let early = try rested(screen, "measuring", seconds: 0)
        XCTAssertGreaterThan(difference(before, early), 1000, "taken for rest before the block moved")
        XCTAssertEqual(difference(early, try rested(screen, "after")), 0)
    }

    /// Auto left on in the app would move the story on during a walk.
    func testTheTurningScreensIgnoreTheSavedAuto() throws {
        let saved = UserDefaults.standard.object(forKey: "story.autoAdvance")
        UserDefaults.standard.set(true, forKey: "story.autoAdvance")
        defer { UserDefaults.standard.set(saved, forKey: "story.autoAdvance") }
        let state = try XCTUnwrap(DuoAuditManifest.story().first), model = try DuoAuditManifest.storyModel(state: "line", long: false)
        let screen = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")), content: DuoAuditManifest.storyScreen(model))
        XCTAssertFalse(model.isAutoOn)
        screen.close()
        let window = host(ChromeStoryHost(box: ChromeBox(chrome: DuoPostureFixtures.duo[0].chrome), model: model))
        XCTAssertFalse(model.isAutoOn)
        window.isHidden = true
    }

    /// One audit screen in a running window that is folded and turned as the phone does it: the window's size, its safe
    /// area and its hardware change one after the other, each with a layout of its own.
    @MainActor
    private final class TurningScreen {
        let window: TurningWindow
        private let state: ScreenState
        private let box: TurnBox
        private let previousKey: UIWindow?

        init(_ state: ScreenState, in fixture: PostureFixture, content: AnyView? = nil) throws {
            self.state = state
            previousKey = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            box = TurnBox(chrome: fixture.chrome, content: try content ?? state.make(fixture, .large))
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            window = try TurningWindow(windowScene: XCTUnwrap(scene))
            window.insets = fixture.chrome.uiInsets
            window.frame = CGRect(origin: .zero, size: fixture.chrome.size)
            window.overrideUserInterfaceStyle = state.colorScheme == .dark ? .dark : .light
            window.rootViewController = UIHostingController(rootView: TurnHost(box: box, colorScheme: state.colorScheme))
            window.makeKeyAndVisible()
            // `rested` waits for the rest.
            settle(for: 0.1)
        }

        /// - Parameters:
        ///   - order: which of the six orders the three changes come in.
        ///   - steps: which of the three to make now.
        func turn(to fixture: PostureFixture, order: Int, steps: Range<Int> = 0..<3) throws {
            let orders = [[0, 1, 2], [2, 1, 0], [1, 0, 2], [0, 2, 1], [1, 2, 0], [2, 0, 1]]
            for step in orders[order % orders.count][steps] {
                switch step {
                case 0: window.frame.size = fixture.chrome.size
                case 1: window.insets = fixture.chrome.uiInsets
                default:
                    box.chrome = fixture.chrome
                    // The workout's fixture is a picture of one posture, so it is made again; every other screen lives on.
                    if state.screen == "workout" { box.content = try state.make(fixture, .large) }
                }
                pass()
            }
        }

        /// Lets the screen run for `seconds`, and on until the main queue has three times done all that a layout left there.
        /// A block's measured place waits in it for its turn (`restsClear`), and can move a block that is measured again.
        /// - Returns: false where the queue never got to it.
        @discardableResult
        func settle(for seconds: Double) -> Bool {
            let end = Date(timeIntervalSinceNow: seconds)
            var passes = 0, served = 0, waiting: QueueTurn?
            repeat {
                layOut()
                if waiting == nil {
                    let turn = QueueTurn()
                    waiting = turn
                    DispatchQueue.main.async { turn.isServed = true }
                }
                runLoop()
                passes += 1
                if waiting?.isServed == true { (served, waiting) = (served + 1, nil) }
            } while Date() < end || (served < 3 && passes < 50)
            return served >= 3
        }

        private final class QueueTurn { var isServed = false }

        private func pass() {
            layOut()
            runLoop()
        }

        private func layOut() {
            window.pinSafeArea()
            window.setNeedsLayout()
            window.layoutIfNeeded()
            window.rootViewController?.view.setNeedsLayout()
            window.rootViewController?.view.layoutIfNeeded()
        }

        private func runLoop() { _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01)) }

        func close() {
            window.rootViewController?.presentedViewController?.dismiss(animated: false)
            window.isHidden = true
            previousKey?.makeKey()
        }
    }

    /// The turns, from closed: to each tent and back, then through the inner screen's postures and splits.
    private static let turns = TestTier.cases(["tentLeft", "closed", "tentRight", "closed", "laptop", "book", "laptop",
                                                "flat", "closed", "splitFlat", "splitLeft", "closed"],
                                              short: ["tentLeft", "closed", "laptop", "book", "closed"])

    /// Every screen of the audit, folded and turned while it runs, ends drawn exactly as a window opened in that posture.
    /// Anchors cannot show this: they tell where a view was put, not what the system still draws of it.
    /// - Parameter expecting: what a window opened in that posture shows, for a state that a turn ends; nil for the state.
    private func checkTurns(_ states: [ScreenState],
                            expecting: (ScreenState, PostureFixture) -> AnyView? = { _, _ in nil }) throws {
        try withAnimations {
            // The pool frees each state's windows before the next opens its own.
            for (index, state) in states.enumerated() { try autoreleasepool {
                var expected: [String: [UInt8]] = [:]
                for name in Set(Self.turns) {
                    let fixture = try XCTUnwrap(DuoPostureFixtures.named(name))
                    let fresh = try TurningScreen(state, in: fixture, content: expecting(state, fixture))
                    expected[name] = try rested(fresh, "\(state.key), new in \(name)")
                    fresh.close()
                }
                let screen = try TurningScreen(state, in: XCTUnwrap(DuoPostureFixtures.named("closed")))
                defer { screen.close() }
                var from = "closed", bad: [String] = []
                for (turn, name) in Self.turns.enumerated() {
                    try screen.turn(to: XCTUnwrap(DuoPostureFixtures.named(name)), order: turn + index)
                    let fresh = try XCTUnwrap(expected[name])
                    let turned = try rested(screen, "\(state.key), \(from) to \(name)")
                    let off = difference(fresh, turned)
                    if off > 20 {
                        bad.append("\(from) to \(name): \(off) pixels")
                        try save(fresh, turned, width: Int(screen.window.bounds.width), as: "\(state.key)-\(from)-to-\(name)")
                    }
                    from = name
                }
                XCTAssertTrue(bad.isEmpty, "\(state.key) is not drawn as a fresh window: \(bad.joined(separator: ", "))")
            } }
        }
    }

    func testStoryTurnsLikeAFreshWindow() throws {
        let states = DuoAuditManifest.story().filter { $0.variant == "base" }
        try checkTurns(TestTier.cases(states, short: states.filter { $0.state == "line" }))
    }
    func testWorkoutTurnsLikeAFreshWindow() throws {
        let states = DuoAuditManifest.workout().filter { $0.variant == "base" }
        XCTAssertTrue(states.contains { $0.state == "skipCard" })
        // A turn closes the skip button's card and leaves the set as it was.
        try checkTurns(TestTier.cases(states, short: states.filter { $0.state == "skipCard" })) { state, fixture in
            guard state.state == "skipCard" else { return nil }
            return AnyView(WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: fixture.chrome,
                                                        isVoiceOverRunning: { true }))
        }
    }
    /// Not the sheet: the system places it by the real scene, which a test's window does not turn.
    /// On a simulated Duo that goes for the tab bar too, so this needs an ordinary iPhone, like the matrices.
    func testOtherScreensTurnLikeAFreshWindow() throws {
        let states = (DuoAuditManifest.rating() + DuoAuditManifest.home() + DuoAuditManifest.complete()
                      + DuoAuditManifest.roots()).filter { $0.variant == "base" && !$0.scrollsToEnd }
        // Home holds her picture, the thing a turn has cropped before.
        try checkTurns(TestTier.cases(states, short: states.filter { $0.screen == "home" }))
    }

    /// The line after a turn: what the turn left wrong, a new line does not put right.
    func testTheNextLineAfterATurnIsDrawnLikeAFreshWindow() throws {
        let closed = try XCTUnwrap(DuoPostureFixtures.named("closed"))
        let state = try XCTUnwrap(DuoAuditManifest.story().first { $0.state == "line" && $0.variant == "base" })
        @MainActor func open() throws -> (TurningScreen, StoryPlayerModel) {
            let model = try DuoAuditManifest.storyModel(state: "line", long: false)
            return (try TurningScreen(state, in: closed, content: DuoAuditManifest.storyScreen(model)), model)
        }
        @MainActor func advance(_ screen: TurningScreen, _ model: StoryPlayerModel) throws -> [UInt8] {
            XCTAssertTrue(model.tap())
            model.revealAll()
            XCTAssertEqual(model.line?.text, "The gym is quiet this early.")
            return try rested(screen, "the next line")
        }
        try withAnimations {
            let (fresh, freshModel) = try open()
            let expected = try advance(fresh, freshModel)
            fresh.close()
            for tent in TestTier.cases(["tentLeft", "tentRight"], short: ["tentLeft"]) {
                for order in TestTier.cases(Array(0..<6), short: [0, 1]) {
                    let (screen, model) = try open()
                    try screen.turn(to: XCTUnwrap(DuoPostureFixtures.named(tent)), order: order)
                    try screen.turn(to: closed, order: order)
                    XCTAssertLessThan(difference(expected, try advance(screen, model)), 20, "\(tent) and back, order \(order)")
                    screen.close()
                }
            }
        }
    }

    // MARK: A fold during the sheet's growth

    /// The picture as it is now, animations and all: anchors only ever report where a view is going.
    private func picture(_ window: UIWindow) throws -> [UInt8] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            // Not the window's last drawing: on iOS 27 that one comes in two versions a shade apart in turn, though
            // nothing on the screen moves.
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        var data = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &data, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        return data
    }

    /// The two pictures of a turn that went wrong, and where they differ in red, under build/design/slider-turn/.
    private func save(_ fresh: [UInt8], _ turned: [UInt8], width: Int, as name: String) throws {
        var marked = turned
        for index in stride(from: 0, to: min(fresh.count, turned.count), by: 4) {
            let differs = (0..<3).contains { abs(Int(fresh[index + $0]) - Int(turned[index + $0])) > 6 }
            for channel in 0..<3 { marked[index + channel] = differs ? (channel == 0 ? 255 : 0) : turned[index + channel] / 3 }
        }
        let folder = Self.repositoryRoot.appendingPathComponent("build/design/slider-turn", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (kind, pixels) in [("fresh", fresh), ("turned", turned), ("difference", marked)] {
            var pixels = pixels
            let context = try XCTUnwrap(CGContext(
                data: &pixels, width: width, height: pixels.count / 4 / width, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let image = UIImage(cgImage: try XCTUnwrap(context.makeImage()))
            try image.pngData()?.write(to: folder.appendingPathComponent("\(name)-\(kind).png"))
        }
    }

    /// How many pixels differ by more than a shade.
    private func difference(_ first: [UInt8], _ second: [UInt8]) -> Int {
        guard first.count == second.count else { return .max }
        // Nearly always alike, and counting is slow in a debug build.
        if first == second { return 0 }
        return stride(from: 0, to: first.count, by: 4).reduce(0) { sum, index in
            sum + ((0..<3).contains { abs(Int(first[index + $0]) - Int(second[index + $0])) > 6 } ? 1 : 0)
        }
    }

    private func element(_ label: String, in root: NSObject, depth: Int = 0) -> NSObject? {
        if root.accessibilityLabel == label, root.accessibilityTraits.contains(.button) { return root }
        guard depth < 40 else { return nil }
        let children = (root.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            + ((root as? UIView)?.subviews ?? [])
        for child in children { if let found = element(label, in: child, depth: depth + 1) { return found } }
        return nil
    }

    /// Where every layer is at this moment, which is quick enough to read in the middle of an animation.
    private func layerFrames(_ layer: CALayer) -> [CGRect] {
        [layer.convert(layer.bounds, to: nil)] + (layer.sublayers ?? []).flatMap(layerFrames)
    }

    /// SwiftUI builds its accessibility tree only for an assistive technology or automation, and offers no public way to
    /// turn it on. Skips the test, saying so, where the private calls are gone.
    static func withAutomation(_ body: @MainActor () throws -> Void) throws {
        typealias Get = @convention(c) () -> Int32
        typealias Set = @convention(c) (Int32) -> Void
        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY),
              let get = dlsym(library, "_AXSAutomationEnabled"), let set = dlsym(library, "_AXSSetAutomationEnabled")
        else { throw XCTSkip("libAccessibility has no automation switch here, so no button can be pressed") }
        let setEnabled = unsafeBitCast(set, to: Set.self), before = unsafeBitCast(get, to: Get.self)()
        setEnabled(1)
        defer { setEnabled(before) }
        try body()
    }

    /// The first run's last line before its workout, where she is drawn 1.6 times larger.
    private func firstRun() throws -> StoryPlayerModel {
        let content = try XCTUnwrap(StoryContent.bundled())
        let model = StoryPlayerModel(script: content.script, speakerNames: content.speakerNames, seed: 3)
        model.revealsInstantly = true
        model.resume(scene: "first-run", node: "fr-058", picks: [:], result: nil)
        model.revealAll()
        return model
    }

    /// How tall her picture is drawn from now until nothing moves any more.
    private func drawnHeights(_ window: UIWindow) -> [CGFloat] {
        var heights: [CGFloat] = []
        AtRest.wait(for: window) { heights.append(drawnHeight(window.layer)) }
        return heights + [drawnHeight(window.layer)]
    }

    /// How tall her picture is drawn right now: the largest layer with a picture of her art's shape.
    private func drawnHeight(_ layer: CALayer) -> CGFloat {
        let frame = layer.convert(layer.bounds, to: nil)
        let isHers = layer.contents != nil && frame.height > 100 && abs(frame.width / frame.height - 1011.0 / 1145) < 0.01
        return (layer.sublayers ?? []).map(drawnHeight).reduce(isHers ? frame.height : 0, max)
    }

    /// Lets animations run: an earlier snapshot leaves them off.
    private func withAnimations(_ body: @MainActor () throws -> Void) rethrows {
        let animates = UIView.areAnimationsEnabled, hidesActions = CATransaction.disableActions()
        UIView.setAnimationsEnabled(true)
        CATransaction.setDisableActions(false)
        defer {
            UIView.setAnimationsEnabled(animates)
            CATransaction.setDisableActions(hidesActions)
        }
        try body()
    }

    /// The first run's close-up, eased for the chooser: she only ever gets smaller on the way in, keeps her size from page
    /// to page, and goes straight on to the scene's next size when the chooser closes.
    func testHerCloseUpNeverPumps() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let frames: [String: CGFloat] = ["closed": 447.5, "splitFlat": 441.5]
        try withAnimations { try Self.withAutomation {
            for posture in TestTier.cases(["closed", "splitFlat"], short: ["closed"]) {
                let model = try firstRun()
                let box = ChromeBox(chrome: try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome)
                box.page = .root
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: 951, height: 951)
                window.windowLevel = .alert
                window.rootViewController = UIHostingController(rootView: ChromeStoryHost(box: box, model: model, reduceMotion: false))
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                @MainActor func sizes() -> [CGFloat] { drawnHeights(window) }
                @MainActor func press(_ label: String) throws {
                    let root = try XCTUnwrap(window.rootViewController?.view)
                    XCTAssertTrue(try XCTUnwrap(element(label, in: root), label).accessibilityActivate())
                }
                let reading = try XCTUnwrap(sizes().last)
                _ = model.tap()
                let opening = sizes()
                try press("Quick Start")
                let list = sizes()
                try press("Back")
                let back = sizes()
                model.completeWorkout(.rough)
                let closing = sizes()
                for (name, sizes) in [("opening", opening), ("the list", list), ("back", back), ("closing", closing)] {
                    for (before, after) in zip(sizes, sizes.dropFirst()) {
                        XCTAssertLessThanOrEqual(after, before + 0.5, "\(posture), \(name): she never grows")
                    }
                }
                let usual = try XCTUnwrap(frames[posture])
                XCTAssertEqual(reading, 1.6 * usual, accuracy: 2, "\(posture): the scene's close-up")
                XCTAssertLessThan(try XCTUnwrap(opening.last), 1.4 * usual, "\(posture): eased")
                // The list is a little taller than the first page, so she gives way once and stays so on the way back.
                XCTAssertEqual(try XCTUnwrap(list.last), try XCTUnwrap(opening.last), accuracy: 5, posture)
                XCTAssertEqual(try XCTUnwrap(back.last), try XCTUnwrap(list.last), accuracy: 0.5, "\(posture): going back")
                XCTAssertEqual(try XCTUnwrap(closing.first), try XCTUnwrap(back.last), accuracy: 30, "\(posture): no jump")
                XCTAssertEqual(try XCTUnwrap(closing.last), usual, accuracy: 1, "\(posture): the scene's next size")
            }
        } }
    }

    /// A look at a taller page shorter than the sheet's growth: she takes that page's size and keeps it on the way back,
    /// and a chooser closed as quickly does not send her back to the close-up. With Reduce Motion on and off.
    func testAQuickLookAtAPageDoesNotPumpHer() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        try withAnimations { try Self.withAutomation {
            for (posture, reduceMotion) in TestTier.cases([("closed", false), ("closed", true), ("splitFlat", false),
                                                           ("splitFlat", true)], short: [("closed", false)]) {
                let label = "\(posture), Reduce Motion \(reduceMotion)"
                @MainActor func open() throws -> (UIWindow, StoryPlayerModel) {
                    let model = try firstRun()
                    let box = ChromeBox(chrome: try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome)
                    box.page = .root
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(x: 0, y: 0, width: 951, height: 951)
                    window.windowLevel = .alert
                    window.rootViewController = UIHostingController(
                        rootView: ChromeStoryHost(box: box, model: model, reduceMotion: reduceMotion))
                    window.makeKeyAndVisible()
                    return (window, model)
                }
                @MainActor func sizes(_ window: UIWindow, for seconds: Double) -> [CGFloat] {
                    let end = Date(timeIntervalSinceNow: seconds)
                    var sizes: [CGFloat] = []
                    while Date() < end {
                        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.015))
                        sizes.append(drawnHeight(window.layer))
                    }
                    return sizes
                }
                @MainActor func press(_ name: String, in window: UIWindow) throws {
                    let root = try XCTUnwrap(window.rootViewController?.view)
                    XCTAssertTrue(try XCTUnwrap(element(name, in: root), name).accessibilityActivate())
                }
                @MainActor func neverGrows(_ sizes: [CGFloat], _ step: String) {
                    let most = zip(sizes, sizes.dropFirst()).map { $1 - $0 }.max() ?? 0
                    XCTAssertLessThanOrEqual(most, 0.5, "\(label), \(step): she never grows")
                }
                let (window, model) = try open()
                defer { window.isHidden = true }
                _ = drawnHeights(window)
                _ = model.tap()
                let first = try XCTUnwrap(drawnHeights(window).last)
                try press("Quick Start", in: window)
                let look = sizes(window, for: 0.1)
                try press("Back", in: window)
                let back = drawnHeights(window)
                neverGrows(look + back, "a quick look")
                try press("Quick Start", in: window)
                let list = try XCTUnwrap(drawnHeights(window).last)
                XCTAssertLessThan(list, first - 1, "\(label): the list needs her smaller")
                XCTAssertEqual(try XCTUnwrap(back.last), list, accuracy: 0.5, "\(label): the size of the page she saw")

                let (second, secondModel) = try open()
                defer { second.isHidden = true }
                _ = drawnHeights(second)
                _ = secondModel.tap()
                let opening = sizes(second, for: 0.1)
                secondModel.completeWorkout(.rough)
                neverGrows(opening + drawnHeights(second), "a quick close")
            }
        } }
    }

    /// With Reduce Motion off, the phone is folded part way through the sheet's 0.35 s growth: as the chooser opens, and
    /// as Quick Start does. Everything ends at the new posture's planned rectangles, and the picture is the one a phone
    /// that was never folded shows.
    func testAFoldDuringTheSheetsGrowthSettlesOnTheNewPosture() throws {
        try withAnimations { try Self.withAutomation(foldDuringTheSheetsGrowth) }
    }

    private func foldDuringTheSheetsGrowth() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let registry = DesignAnchorRegistry.shared
        var scope = 71_000
        defer {
            registry.activeScope = 0
            registry.reset()
        }
        func run(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }
        func open(_ posture: String, reduceMotion: Bool = false,
                  page: StoryWorkoutChooser.Page = .root) throws -> (UIWindow, ChromeBox, StoryPlayerModel) {
            scope += 1
            registry.reset()
            registry.activeScope = scope
            let model = try firstRun()
            let box = ChromeBox(chrome: try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome)
            box.page = page
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 951, height: 951)
            window.windowLevel = .alert
            window.rootViewController = UIHostingController(
                rootView: ChromeStoryHost(box: box, model: model, reduceMotion: reduceMotion)
                    .environment(\.designAuditEnabled, true)
                    .environment(\.designAnchorScope, scope))
            window.makeKeyAndVisible()
            AtRest.wait(for: window)
            return (window, box, model)
        }
        /// Starts the growth: the workout step's, or from its first page to Quick Start's.
        func grow(_ window: UIWindow, _ model: StoryPlayerModel, toList: Bool) throws {
            guard toList else { _ = model.tap(); return }
            let root = try XCTUnwrap(window.rootViewController?.view)
            XCTAssertTrue(try XCTUnwrap(element("Quick Start", in: root)).accessibilityActivate())
        }

        let walks = [["closed", "flat"], ["flat", "laptop"], ["laptop", "tentLeft"], ["closed", "flat", "closed"]]
        for walk in TestTier.cases(walks, short: [["closed", "flat"]]) {
            for toList in TestTier.cases([false, true], short: [true]) {
                let label = walk.joined(separator: " to ") + (toList ? ", to the list" : ", opening")
                // Never folded: in the first posture, how the growth ends; in the last, the picture to end on.
                let (still, _, stillModel) = try open(walk[0])
                if toList { _ = stillModel.tap(); AtRest.wait(for: still) }
                try grow(still, stillModel, toList: toList)
                AtRest.wait(for: still)
                let grown = layerFrames(still.layer)
                still.isHidden = true
                let end = try XCTUnwrap(walk.last)
                // Her size is the tallest page's in that window: back in the first posture that includes the first page.
                let sawFirstPage = toList && end == walk[0]
                let (reference, _, referenceModel) = try open(end, reduceMotion: true,
                                                              page: toList && !sawFirstPage ? .quickStart : .root)
                _ = referenceModel.tap()
                AtRest.wait(for: reference)
                if sawFirstPage { try grow(reference, referenceModel, toList: true); AtRest.wait(for: reference) }
                let expected = try picture(reference)
                reference.isHidden = true

                // A slow machine can miss the growth altogether, so try again until it is caught on its way.
                var caught: (UIWindow, ChromeBox, StoryPlayerModel)?
                for _ in 0..<6 where caught == nil {
                    let (window, box, model) = try open(walk[0])
                    if toList { _ = model.tap(); AtRest.wait(for: window) }
                    let start = layerFrames(window.layer)
                    try grow(window, model, toList: toList)
                    for _ in 0..<40 where caught == nil {
                        run(0.02)
                        let isOnItsWay = layerFrames(window.layer).contains { frame in
                            frame.width > 200 && !(start + grown).contains {
                                abs($0.minY - frame.minY) < 4 && abs($0.width - frame.width) < 4
                                    && abs($0.height - frame.height) < 4
                            }
                        }
                        if isOnItsWay { caught = (window, box, model) }
                    }
                    if caught == nil { window.isHidden = true }
                }
                let (window, box, model) = try XCTUnwrap(caught, "\(label): never caught part way")
                defer { window.isHidden = true }
                for posture in walk.dropFirst() {
                    // A chooser made anew would now open the other page.
                    box.page = toList ? .root : .quickStart
                    box.chrome = try XCTUnwrap(DuoPostureFixtures.named(posture)).chrome
                    run(0.08)
                }
                AtRest.wait(for: window)

                XCTAssertEqual(model.phase, .awaitingWorkout, label)
                XCTAssertEqual(registry.records["story.workout.entry11"] != nil, toList, "\(label): the page is kept")
                XCTAssertEqual(registry.records["story.workout.today"] != nil, !toList, "\(label): the page is kept")
                let context = AuditContext(fixture: try XCTUnwrap(DuoPostureFixtures.named(end)), records: registry.records,
                                           layouts: registry.layouts)
                // The manifest plans her at her usual size; this scene's close-up is eased for the sheet.
                let layout = try XCTUnwrap(registry.layouts["story"] as? StoryLayout, label)
                let sheet = try XCTUnwrap(registry.records["story.panel"], label).frame
                let zoom = layout.spriteZoom(1.6, aspect: 1011.0 / 1145, over: sheet)
                let her = layout.spriteFrame(aspect: 1011.0 / 1145)
                    .offsetBy(dx: 0, dy: -layout.spriteRise(aspect: 1011.0 / 1145, zoom: zoom, over: sheet))
                XCTAssertEqual(drawnHeight(window.layer) / her.height, zoom, accuracy: 0.01, "\(label): her size")
                var compared = 0
                for requirement in DuoAuditManifest.storyRequired(context, state: toList ? "chooserList" : "chooserRoot") {
                    guard let planned = requirement.id == "story.sprite" ? her : requirement.planned else { continue }
                    let frame = try XCTUnwrap(registry.records[requirement.id], "\(label): \(requirement.id)").frame
                    compared += 1
                    XCTAssertEqual(frame.minX, planned.minX, accuracy: 0.5, "\(label): \(requirement.id)")
                    XCTAssertEqual(frame.minY, planned.minY, accuracy: 0.5, "\(label): \(requirement.id)")
                    XCTAssertEqual(frame.width, planned.width, accuracy: 0.5, "\(label): \(requirement.id)")
                    XCTAssertEqual(frame.height, planned.height, accuracy: 0.5, "\(label): \(requirement.id)")
                }
                XCTAssertGreaterThanOrEqual(compared, 5, "\(label): sheet, chooser, both buttons and her")
                XCTAssertLessThan(difference(expected, try picture(window)), 20, "\(label): drawn as if never folded")
            }
        }
    }

    func testWorkoutKeepsTheSetThroughEveryPostureChange() async throws {
        let preferences = InMemoryPreferences()
        for exercise in ExerciseCatalog.all { preferences.setGuideSeen(true, for: exercise.id.rawValue) }
        let harness = WorkoutCoachHarness.make(preferences: preferences)
        let walk = Self.everyChange
        let box = ChromeBox(chrome: DuoPostureFixtures.duo[walk[0]].chrome)
        let window = host(ChromeCoachHost(model: harness.model, box: box, preferences: preferences))
        defer { window.isHidden = true }
        for _ in 0..<100 where harness.camera.starts == 0 {
            try await Task.sleep(nanoseconds: 20_000_000)
            settle(window)
        }
        let starts = harness.camera.starts, stops = harness.camera.stops
        XCTAssertEqual(starts, 1)
        let session = harness.model.session
        for index in walk.dropFirst() {
            let fixture = DuoPostureFixtures.duo[index]
            box.chrome = fixture.chrome
            settle(window)
            XCTAssertEqual(harness.camera.starts, starts, fixture.name)
            XCTAssertEqual(harness.camera.stops, stops, fixture.name)
            XCTAssertEqual(harness.model.session.phase, session.phase, fixture.name)
            XCTAssertEqual(harness.model.session.repCount, session.repCount, fixture.name)
            XCTAssertEqual(harness.model.session.currentSetNumber, session.currentSetNumber, fixture.name)
        }
    }
}

/// A window whose safe area can change with it, as a turning phone's does.
private final class TurningWindow: UIWindow {
    var insets = UIEdgeInsets.zero
    override var safeAreaInsets: UIEdgeInsets { insets }

    /// Gives the content exactly these insets, whatever the simulator's own status bar adds.
    func pinSafeArea() {
        guard let controller = rootViewController else { return }
        let actual = controller.view.safeAreaInsets, added = controller.additionalSafeAreaInsets
        let wanted = UIEdgeInsets(top: insets.top - actual.top + added.top, left: insets.left - actual.left + added.left,
                                  bottom: insets.bottom - actual.bottom + added.bottom,
                                  right: insets.right - actual.right + added.right)
        if wanted != added { controller.additionalSafeAreaInsets = wanted }
    }
}

private extension WindowChrome {
    var uiInsets: UIEdgeInsets {
        UIEdgeInsets(top: safeInsets.top, left: safeInsets.leading, bottom: safeInsets.bottom, right: safeInsets.trailing)
    }
}

@Observable
private final class StartsMeasuring { var isOn = false }

/// A block that moves only after the third of three measurements, each passed on as `restsClear` does it.
private struct MeasuresAgain: View {
    let start: StartsMeasuring
    @State private var step = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.white.ignoresSafeArea()
            Color.clear.frame(width: CGFloat(10 + (start.isOn ? 1 : 0) + step), height: 1)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    guard start.isOn, step < 3 else { return }
                    Task { @MainActor in step = Int(width) - 10 }
                }
            Color.black.frame(width: 100, height: 100).padding(.top, step == 3 ? 200 : 20)
        }
    }
}

@Observable
private final class TurnBox {
    var chrome: WindowChrome
    var content: AnyView
    init(chrome: WindowChrome, content: AnyView) {
        self.chrome = chrome
        self.content = content
    }
}

private struct TurnHost: View {
    let box: TurnBox
    let colorScheme: ColorScheme

    var body: some View {
        box.content
            .environment(\.dynamicTypeSize, .large)
            .environment(\.motionPolicy, .reduced)
            // The ghost never stops moving otherwise.
            .environment(\.reduceMotionRequest, true)
            .preferredColorScheme(colorScheme)
            .windowChrome(box.chrome)
            .defaultAppStorage(.untouched)
    }
}

/// The posture a live host is in; changing it is folding or turning the phone.
@Observable
final class ChromeBox {
    var chrome: WindowChrome
    /// The page a chooser made from now on would open.
    var page = StoryWorkoutChooser.Page.quickStart
    init(chrome: WindowChrome) { self.chrome = chrome }
}

private struct ChromeStoryHost: View {
    let box: ChromeBox
    let model: StoryPlayerModel
    /// On where rectangles are read right after each change, so nothing may still be on its way.
    var reduceMotion = true

    var body: some View {
        let chrome = box.chrome
        ZStack(alignment: .topLeading) {
            StoryPlayerView(model: model, safeInsets: chrome.safeInsets, onClose: {}) {
                DuoAuditManifest.chooser(page: box.page, longName: false, count: 24)
            }
        }
        .frame(width: chrome.size.width, height: chrome.size.height)
        .windowChrome(chrome)
        .environment(\.reduceMotionRequest, reduceMotion)
        .defaultAppStorage(.untouched)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
    }
}

private extension UserDefaults {
    /// An empty store of its own, so what the app has saved, such as Auto, never moves a running screen on.
    static var untouched: UserDefaults {
        let name = "duo.audit.tests"
        let store = UserDefaults(suiteName: name) ?? .standard
        store.removePersistentDomain(forName: name)
        return store
    }
}

private struct ChromeCoachHost: View {
    let model: WorkoutCoachModel
    let box: ChromeBox
    let preferences: any AppPreferencesStoring

    var body: some View {
        let chrome = box.chrome
        WorkoutCoachView(model: model, savesHistory: false)
            .environment(\.preferences, preferences)
            // A test window has no active scene, and a backgrounded coach would not start the camera.
            .environment(\.scenePhase, .active)
            .frame(width: chrome.size.width, height: chrome.size.height)
            .windowChrome(chrome)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// SplitMix64, seeded, so a fuzz failure can be replayed from its printed seed.
struct AuditRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func nextUInt() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(in range: ClosedRange<CGFloat>) -> CGFloat {
        let unit = CGFloat(nextUInt() >> 11) / CGFloat(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
