import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// The one hardware model: classification, the strip, the dock column, clearances, the per-category fallback and the
/// drift check. Pure; the literals are the ones the layouts' own tests pin.
final class WindowChromeTests: XCTestCase {
    private let phones: [(name: String, size: CGSize, insets: EdgeInsets, island: CGRect)] = [
        ("SE", CGSize(width: 375, height: 667), EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0), .zero),
        ("15 Pro", CGSize(width: 393, height: 852), EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0),
         CGRect(x: 133.5, y: 11, width: 126, height: 37)),
        ("Pro Max", CGSize(width: 440, height: 956), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0),
         CGRect(x: 157, y: 11, width: 126, height: 37)),
    ]

    private func phone(_ index: Int, occlusions: [WindowChrome.Occlusion] = []) -> WindowChrome {
        WindowChrome.resolved(size: phones[index].size, safeInsets: phones[index].insets, divisions: [],
                              occlusions: occlusions)
    }

    private func region(_ frame: CGRect) -> WindowChrome.Region { WindowChrome.Region(frame: frame) }

    // MARK: Classify

    func testClassifyFindsTheClockAndTheCutoutInEveryPosture() {
        for entry in DuoPostures.all {
            guard let cutout = entry.cutout, let clock = entry.clock else { continue }
            let kinds = WindowChrome.classify([region(cutout), region(clock)], size: entry.size).map(\.kind)
            XCTAssertEqual(kinds, [.cutout, .clock], entry.name)
        }
        // A large region in the middle is neither.
        let size = DuoPostures.flat.size
        let banner = CGRect(x: 300, y: 300, width: 200, height: 30)
        XCTAssertEqual(WindowChrome.classify([region(banner)], size: size).map(\.kind), [.other])
        // A narrow region away from every corner is no clock.
        XCTAssertEqual(WindowChrome.classify([region(CGRect(x: 300, y: 0, width: 84, height: 82))], size: size)
            .map(\.kind), [.other])
        XCTAssertTrue(WindowChrome.classify([], size: size).isEmpty)
        XCTAssertFalse(WindowChrome.classify([region(DuoPostures.flatCutout)], size: size)[0].isFallback)
    }

    // MARK: Strip

    func testTheStripIsOneSideInsetOfAtLeastFiftyTwoPoints() {
        XCTAssertEqual(WindowChrome.stripMinimum, 52)
        XCTAssertEqual(DuoPostures.closed.chrome.strip,
                       WindowChrome.Strip(side: .trailing, rect: CGRect(x: 382, y: 0, width: 84, height: 678)))
        XCTAssertEqual(DuoPostures.tentLeft.chrome.strip,
                       WindowChrome.Strip(side: .leading, rect: CGRect(x: 0, y: 0, width: 84, height: 466)))
        XCTAssertNil(DuoPostures.laptop.chrome.strip)
        XCTAssertNil(DuoPostures.tall.chrome.strip)
        let size = DuoPostures.flat.size
        func strip(_ trailing: CGFloat, leading: CGFloat = 0) -> WindowChrome.Strip? {
            WindowChrome(size: size, safeInsets: EdgeInsets(top: 0, leading: leading, bottom: 0, trailing: trailing),
                         divisions: [], occlusions: [], source: .none).strip
        }
        XCTAssertNil(strip(51))
        XCTAssertEqual(strip(52)?.side, .trailing)
        XCTAssertNil(strip(84, leading: 84), "two strips are no dock")
        for (index, entry) in phones.enumerated() {
            XCTAssertNil(phone(index).strip, entry.name)
        }
        XCTAssertEqual(DuoPostures.all.filter { $0.chrome.isMirrored }.map(\.name), ["tentLeft"])
        let closed = DuoPostures.closed.chrome
        XCTAssertEqual(closed.content, CGRect(x: 0, y: 0, width: 382, height: 644))
        XCTAssertEqual(closed.beside, CGRect(x: 0, y: 0, width: 382, height: 678))
        XCTAssertEqual(DuoPostures.tentLeft.chrome.beside, CGRect(x: 84, y: 0, width: 594, height: 466))
    }

    // MARK: Dock column

    /// Story's five controls: 5 × 44 + 4 × 12 = 268 pt, against the clock.
    func testTheDockColumnStandsAgainstTheClock() {
        XCTAssertEqual(DuoPostures.closed.chrome.dockColumn(count: 5), CGRect(x: 402, y: 186, width: 44, height: 268))
        XCTAssertEqual(DuoPostures.tentRight.chrome.dockColumn(count: 5), CGRect(x: 614, y: 104, width: 44, height: 268),
                       "ends 12 above the clock at y 384")
        XCTAssertEqual(DuoPostures.tentLeft.chrome.dockColumn(count: 5), CGRect(x: 20, y: 94, width: 44, height: 268))
        XCTAssertEqual(DuoPostures.flat.chrome.dockColumn(count: 5), CGRect(x: 887, y: 136, width: 44, height: 268))
        XCTAssertEqual(DuoPostures.splitFlat.chrome.dockColumn(count: 5), CGRect(x: 405, y: 136, width: 44, height: 268))
        XCTAssertNil(DuoPostures.laptop.chrome.dockColumn(count: 5))
        for (index, entry) in phones.enumerated() {
            XCTAssertNil(phone(index).dockColumn(count: 5), entry.name)
        }
        // Too many buttons for the strip: no column rather than one over the clock.
        XCTAssertNil(DuoPostures.tentRight.chrome.dockColumn(count: 8))
        for entry in DuoPostures.all {
            guard let column = entry.chrome.dockColumn(count: 5) else { continue }
            XCTAssertTrue(entry.chrome.clear(column), "\(entry.name): the column meets an occlusion")
        }
    }

    // MARK: Clearance

    func testKeepOutClearAndTopClearance() {
        let flat = DuoPostures.flat.chrome
        let cutout = try? XCTUnwrap(flat.occlusions.first { $0.kind == .cutout })
        XCTAssertEqual(cutout.map { flat.keepOut($0) }, CGRect(x: 651, y: 14, width: 78, height: 56))
        // The region's own margins count toward the gap.
        let padded = WindowChrome.Occlusion(kind: .cutout,
                                            region: .init(frame: CGRect(x: 100, y: 100, width: 10, height: 10),
                                                          margins: EdgeInsets(top: 5, leading: 8, bottom: 20, trailing: 0)),
                                            isFallback: false)
        XCTAssertEqual(flat.keepOut(padded), CGRect(x: 100, y: 97, width: 18, height: 13))
        XCTAssertFalse(flat.clear(CGRect(x: 660, y: 65, width: 44, height: 44)), "within 8 pt of the cutout")
        XCTAssertTrue(flat.clear(CGRect(x: 660, y: 70, width: 44, height: 44)))
        XCTAssertFalse(flat.clear(CGRect(x: 900, y: 120, width: 20, height: 20)), "on the clock")
        let laptop = DuoPostures.laptop.chrome
        XCTAssertFalse(laptop.clear(CGRect(x: 100, y: 470, width: 44, height: 44)), "across the active fold")
        XCTAssertTrue(DuoPostures.tall.chrome.clear(CGRect(x: 100, y: 470, width: 44, height: 44)),
                      "an inactive division is no keep-out")
        // The cutout's bottom (62) and the gap: what Story and Home cleared with 70.
        XCTAssertEqual(flat.topClearance(over: 0...867), 70)
        XCTAssertEqual(flat.topClearance(over: 0...600), 0, "nothing over the left of the window")
        XCTAssertEqual(DuoPostures.book.chrome.topClearance(over: 513.5...849), 70)
        XCTAssertEqual(DuoPostures.tentRight.chrome.topClearance(over: 0...678), 0, "the tent's clock is at the bottom")
        XCTAssertEqual(phone(1).topClearance(over: 0...393), 0)
    }

    // MARK: Fallback

    func testAReportedDivisionGetsTheEntrysClockAndCutout() {
        let gutter = DuoPostureFixtures.gutter
        let chrome = WindowChrome.resolved(
            size: DuoPostures.book.size, safeInsets: DuoPostures.book.safeInsets,
            divisions: [.init(region: .init(frame: gutter), isActive: true, isFallback: false)], occlusions: [])
        XCTAssertEqual(chrome.shape, .wide(gutter: gutter))
        XCTAssertEqual(chrome.source, .mixed("book"))
        XCTAssertEqual(chrome.clock, DuoPostures.book.clock)
        XCTAssertEqual(chrome.cutout, DuoPostures.book.cutout)
        XCTAssertTrue(chrome.occlusions.allSatisfy(\.isFallback))
        XCTAssertEqual(chrome.divisions.map(\.isFallback), [false], "the reported division is kept")
    }

    func testAReportedClockIsKeptAndOnlyTheCutoutFilledIn() {
        let clock = CGRect(x: 382, y: 0, width: 84, height: 174)
        let chrome = WindowChrome.resolved(
            size: DuoPostures.closed.size, safeInsets: DuoPostures.closed.safeInsets, divisions: [],
            occlusions: WindowChrome.classify([region(clock)], size: DuoPostures.closed.size))
        XCTAssertEqual(chrome.source, .mixed("closed"))
        XCTAssertEqual(chrome.clock, clock)
        XCTAssertEqual(chrome.occlusions.first { $0.kind == .clock }?.isFallback, false)
        XCTAssertEqual(chrome.cutout, DuoPostures.closed.cutout)
        XCTAssertEqual(chrome.occlusions.first { $0.kind == .cutout }?.isFallback, true)
        XCTAssertEqual(chrome.dockColumn(count: 5)?.minY, 186, "the reported clock places the column")
    }

    func testNothingReportedUsesTheEntryAndOrdinaryPhonesGetNothing() {
        let closed = WindowChrome.resolved(size: DuoPostures.closed.size, safeInsets: DuoPostures.closed.safeInsets,
                                           divisions: [], occlusions: [])
        XCTAssertEqual(closed.source, .fallback("closed"))
        XCTAssertEqual(closed.clock, CGRect(x: 382, y: 0, width: 84, height: 174), "the phone's measurement")
        // A split with nothing reported cannot be told from closed: the closed entry, whose clock covers the split's.
        let split = WindowChrome.resolved(size: DuoPostures.splitFlat.size, safeInsets: DuoPostures.splitFlat.safeInsets,
                                          divisions: [], occlusions: [])
        XCTAssertEqual(split.source, .fallback("closed"))
        XCTAssertEqual(split.clock, CGRect(x: 385, y: 0, width: 84, height: 174), "re-anchored to the right edge")
        for (index, entry) in phones.enumerated() {
            let chrome = phone(index)
            XCTAssertEqual(chrome.source, .none, entry.name)
            XCTAssertTrue(chrome.occlusions.isEmpty, entry.name)
            XCTAssertTrue(chrome.divisions.isEmpty, entry.name)
            XCTAssertEqual(chrome.shape, .phone, entry.name)
            // iOS 27.1 may report the Dynamic Island: it is kept and nothing is added.
            let island = WindowChrome.Occlusion(kind: .cutout, region: region(entry.island), isFallback: false)
            let reported = phone(index, occlusions: [island])
            XCTAssertEqual(reported.source, .system, entry.name)
            XCTAssertEqual(reported.occlusions, [island], entry.name)
        }
        XCTAssertEqual(WindowChrome.unknown.source, .none)
    }

    func testEveryEntryIsFoundByItsOwnKey() {
        for entry in DuoPostures.all {
            let found = DuoPostures.entry(shape: entry.shape, stripSide: entry.stripSide,
                                          hasDivision: entry.division != nil)
            // The two splits of a side differ only in whether their division is active, which the key does not hold.
            let expected = ["splitBook": "splitFlat", "splitLeftBook": "splitLeft"][entry.name] ?? entry.name
            XCTAssertEqual(found?.name, expected, entry.name)
            XCTAssertEqual(found?.clock, entry.clock, entry.name)
            XCTAssertEqual(found?.cutout, entry.cutout, entry.name)
        }
        XCTAssertNil(DuoPostures.entry(shape: .phone, stripSide: nil, hasDivision: false))
        XCTAssertEqual(DuoPostures.entry(shape: .phone, stripSide: .trailing, hasDivision: false)?.name, "closed",
                       "an injected .phone with a strip is the closed screen")
        XCTAssertEqual(DuoPostures.entry(shape: .short, stripSide: .trailing, hasDivision: false)?.name, "closed")
        XCTAssertEqual(DuoPostures.entry(shape: .wide(gutter: nil), stripSide: .trailing, hasDivision: false)?.name,
                       "flat")
        XCTAssertEqual(DuoPostures.all.map(\.name),
                       ["closed", "tentRight", "tentLeft", "flat", "book", "splitFlat", "splitBook", "laptop", "tall",
                        "splitLeft", "splitLeftBook"])
    }

    func testReanchoringKeepsTheDistanceToTheNearerEdges() {
        let from = CGSize(width: 466, height: 678)
        let to = CGSize(width: 500, height: 700)
        XCTAssertEqual(DuoPostures.closed.chrome.clock.map { DuoPostures.reanchor($0, from: from, to: to) },
                       CGRect(x: 416, y: 0, width: 84, height: 174))
        XCTAssertEqual(DuoPostures.tentRight.chrome.clock.map {
            DuoPostures.reanchor($0, from: DuoPostures.tentRight.size, to: CGSize(width: 700, height: 480))
        },
                       CGRect(x: 616, y: 398, width: 84, height: 82))
        XCTAssertEqual(DuoPostures.laptop.chrome.cutout.map {
            DuoPostures.reanchor($0, from: DuoPostures.laptop.size, to: to)
        }, DuoPostures.laptop.cutout)
    }

    // MARK: Drift

    func testDriftComparesOnlyReportedFields() throws {
        let closed = DuoPostures.closed
        let clock = try XCTUnwrap(closed.clock), cutout = try XCTUnwrap(closed.cutout)
        func live(_ frames: [CGRect]) -> WindowChrome {
            WindowChrome.resolved(size: closed.size, safeInsets: closed.safeInsets, divisions: [],
                                  occlusions: WindowChrome.classify(frames.map { region($0) }, size: closed.size))
        }
        XCTAssertEqual(DuoPostures.drift(live([clock, cutout])), DuoPostures.Drift())
        // Moved by more than a point.
        XCTAssertEqual(DuoPostures.drift(live([clock, cutout.offsetBy(dx: 2, dy: 0)])).drift.count, 1)
        XCTAssertEqual(DuoPostures.drift(live([clock, cutout.offsetBy(dx: 1, dy: 0)])), DuoPostures.Drift())
        // Filled-in fields are never evidence.
        XCTAssertEqual(DuoPostures.drift(live([])), DuoPostures.Drift(drift: [], unreported: ["clock", "cutout"]))
        XCTAssertEqual(DuoPostures.drift(phone(1)), DuoPostures.Drift(), "no entry, nothing to say")
    }

    // MARK: The left split

    /// The left split has no strip, clock or cutout, and no window with a strip is mistaken for it, nor it for them.
    func testAStripAndAStriplessWindowNeverShareARow() {
        let left = DuoPostures.splitLeft
        let chrome = WindowChrome.resolved(size: left.size, safeInsets: left.safeInsets, divisions: [], occlusions: [])
        XCTAssertEqual(chrome.source, .fallback("splitLeft"))
        XCTAssertNil(chrome.strip)
        XCTAssertTrue(chrome.occlusions.isEmpty)
        XCTAssertEqual(chrome.divisions.map(\.frame), [CGRect(x: 455.5, y: 0, width: 13.5, height: 669)])
        XCTAssertEqual(chrome.divisions.map(\.isActive), [false])
        for entry in DuoPostures.all {
            for lenient in [false, true] {
                for preferring in DuoPostures.all.map(\.name) {
                    let found = WindowChrome.resolved(size: entry.size, safeInsets: entry.safeInsets, divisions: [],
                                                      occlusions: [], shape: .short, lenient: lenient,
                                                      preferring: preferring)
                    guard let name = found.entryName,
                          let row = DuoPostures.all.first(where: { $0.name == name }) else { continue }
                    XCTAssertEqual(row.stripSide == nil, found.strip == nil,
                                   "\(entry.name) \(preferring) \(lenient): got \(name)")
                }
            }
        }
        for (index, entry) in phones.enumerated() {
            XCTAssertNil(WindowChrome.resolved(size: entry.size, safeInsets: entry.insets, divisions: [],
                                               occlusions: [], lenient: true).entryName, "\(index) \(entry.name)")
        }
    }

    // MARK: Layouts

    /// The workout's kind is chosen by shape first; the strip matters only for the flat shapes and tents.
    func testTheWorkoutKindForEveryPosture() {
        let expected: [String: WorkoutHUDLayout.Kind] = [
            "closed": .dock, "flat": .dock, "splitFlat": .dock, "splitBook": .dock, "book": .book, "tentRight": .dock,
            "tentLeft": .dock, "laptop": .split, "tall": .classic, "splitLeft": .classic, "splitLeftBook": .classic,
        ]
        for entry in DuoPostures.all {
            let layout = WorkoutHUDLayout.make(chrome: entry.chrome)
            XCTAssertEqual(layout.kind, expected[entry.name], entry.name)
            XCTAssertEqual(layout.isMirrored, entry.name == "tentLeft", entry.name)
            XCTAssertEqual(layout.isTent, entry.name.hasPrefix("tent"), entry.name)
        }
        for (index, entry) in phones.enumerated() {
            let layout = WorkoutHUDLayout.make(chrome: phone(index))
            XCTAssertEqual(layout.kind, .classic, entry.name)
            XCTAssertNil(layout.clock, entry.name)
            XCTAssertNil(layout.cutout, entry.name)
        }
    }

    /// Rule R8: an ordinary iPhone's layouts are the same whether or not the system reports its Dynamic Island.
    func testAnOrdinaryPhonesLayoutsIgnoreAReportedIsland() {
        for (index, entry) in phones.enumerated() {
            let plain = phone(index)
            let island = WindowChrome.Occlusion(kind: .cutout, region: region(entry.island), isFallback: false)
            let reported = phone(index, occlusions: [island])
            for scaled in [CGFloat(170), 400] {
                XCTAssertEqual(StoryLayout.make(container: entry.size, safeInsets: entry.insets,
                                                scaledDialogueHeight: scaled, chrome: plain),
                               StoryLayout.make(container: entry.size, safeInsets: entry.insets,
                                                scaledDialogueHeight: scaled, chrome: reported), entry.name)
                XCTAssertEqual(StoryLayout.make(container: entry.size, safeInsets: entry.insets,
                                                scaledDialogueHeight: scaled, chrome: plain),
                               StoryLayout.make(container: entry.size, safeInsets: entry.insets,
                                                scaledDialogueHeight: scaled,
                                                chrome: DuoPostureFixtures.chrome(entry.size, entry.insets, shape: .phone)),
                               entry.name)
            }
            for large in [false, true] {
                XCTAssertEqual(HomeLayout.make(chrome: plain, isAccessibilitySize: large),
                               HomeLayout.make(chrome: reported, isAccessibilitySize: large), entry.name)
                XCTAssertEqual(HomeLayout.make(chrome: plain, isAccessibilitySize: large),
                               HomeLayout.make(chrome: .unknown, isAccessibilitySize: large), entry.name)
            }
            XCTAssertEqual(WorkoutHUDLayout.make(chrome: reported), WorkoutHUDLayout.make(chrome: plain), entry.name)
            let frame = CGRect(origin: CGPoint(x: 0, y: entry.insets.top),
                               size: CGSize(width: entry.size.width,
                                            height: entry.size.height - entry.insets.top - entry.insets.bottom))
            XCTAssertEqual(WorkoutCompleteLayout.make(frame: frame, chrome: reported, rowCount: 3, offersHistory: true),
                           WorkoutCompleteLayout.make(frame: frame, shape: .phone, rowCount: 3, offersHistory: true),
                           entry.name)
            XCTAssertEqual(StoryRatingLayout.make(frame: frame, chrome: reported),
                           StoryRatingLayout.make(frame: frame, shape: .phone), entry.name)
        }
    }

    // MARK: Fitting

    /// Fitting a chrome to its own size, insets and shape changes nothing, the filled-in fields and their entry included.
    func testFittingAnEntrysOwnGeometryChangesNothing() {
        for entry in DuoPostures.all {
            let chrome = entry.chrome
            XCTAssertEqual(chrome.fitted(size: chrome.size, safeInsets: chrome.safeInsets, shape: chrome.shape), chrome,
                           entry.name)
        }
    }

    /// A split's fixture keeps its own clock (124 pt, not the closed screen's 196) once fitted, unchanged or adapted.
    func testASplitFixtureKeepsItsEntryThroughTheFittingPath() {
        for entry in [DuoPostures.splitFlat, DuoPostures.splitBook] {
            let chrome = entry.chrome
            let fitted = chrome.fitted(size: entry.size, safeInsets: entry.safeInsets, shape: chrome.shape)
            let story = StoryLayout.make(container: entry.size, safeInsets: entry.safeInsets, scaledDialogueHeight: 170,
                                         chrome: fitted)
            XCTAssertEqual(story.controls.minY, 136, accuracy: 0.5, "below the 124 pt clock, \(entry.name)")
            let workout = WorkoutHUDLayout.make(chrome: fitted)
            XCTAssertEqual(workout.kind, .dock, entry.name)
            XCTAssertEqual(workout.clock?.maxY, 124, entry.name)
            XCTAssertEqual(workout.cutout, entry.cutout, entry.name)
            // A slightly different container keeps the entry, its geometry re-anchored.
            let shorter = CGSize(width: entry.size.width, height: entry.size.height - 20)
            let adapted = chrome.fitted(size: shorter, safeInsets: entry.safeInsets, shape: chrome.shape)
            XCTAssertEqual(adapted.source, .fallback(entry.name))
            XCTAssertEqual(adapted.clock, entry.clock, entry.name)
            XCTAssertEqual(adapted.cutout, entry.cutout, entry.name)
        }
        // The closed screen is still what a split's size alone resolves to.
        let bare = WindowChrome.resolved(size: DuoPostures.splitFlat.size, safeInsets: DuoPostures.splitFlat.safeInsets,
                                         divisions: [], occlusions: [])
        XCTAssertEqual(bare.fitted(size: bare.size, safeInsets: bare.safeInsets, shape: bare.shape), bare)
    }

    // MARK: Live reader

    private final class ChromeBox { var chrome = WindowChrome.unknown }

    private struct ChromeProbe: View {
        let box: ChromeBox
        @Environment(\.windowChrome) private var chrome

        var body: some View {
            Color.clear.onChange(of: chrome, initial: true) { _, new in box.chrome = new }
        }
    }

    /// The chrome `readsWindowShape()` builds for a hosted window of `size` with these extra side insets.
    @MainActor
    private func liveChrome(size: CGSize, leading: CGFloat = 0, trailing: CGFloat = 0) -> WindowChrome {
        let box = ChromeBox()
        let host = UIHostingController(rootView: ChromeProbe(box: box).readsWindowShape())
        let container = UIViewController()
        container.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: leading, bottom: 0, right: trailing)
        container.addChild(host)
        container.view.addSubview(host.view)
        host.view.frame = CGRect(origin: .zero, size: size)
        host.didMove(toParent: container)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = container
        window.isHidden = false
        for _ in 0..<5 {
            container.view.setNeedsLayout()
            container.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        window.isHidden = true
        return box.chrome
    }

    /// The root reader measures the window's own safe area, so a dock strip with nothing reported finds its entry.
    @MainActor
    func testTheLiveReaderFindsTheStripAndItsEntryWithNothingReported() {
        let cases: [(DuoPostures.Entry, CGFloat, CGFloat)] = [
            (DuoPostures.closed, 0, 84), (DuoPostures.tentRight, 0, 84), (DuoPostures.tentLeft, 84, 0),
        ]
        for (entry, leading, trailing) in cases {
            let chrome = liveChrome(size: entry.size, leading: leading, trailing: trailing)
            #if compiler(>=6.4)
            if #available(iOS 27.1, *) { continue }  // The system may report regions there; this checks the fallback.
            #endif
            XCTAssertEqual(chrome.size, entry.size, entry.name)
            XCTAssertEqual(chrome.safeInsets.leading, leading, accuracy: 0.5, entry.name)
            XCTAssertEqual(chrome.safeInsets.trailing, trailing, accuracy: 0.5, entry.name)
            XCTAssertEqual(chrome.strip?.side, entry.stripSide, entry.name)
            XCTAssertEqual(chrome.source, .fallback(entry.name))
            XCTAssertEqual(chrome.clock, entry.clock, entry.name)
            XCTAssertEqual(chrome.cutout, entry.cutout, entry.name)
        }
    }

    /// Sol P1 confirm F3: turning the tent over must select the other strip's hardware, not keep the old entry.
    func testTurningTheTentOverSelectsTheOtherEntry() {
        for (from, to) in [(DuoPostures.tentRight, DuoPostures.tentLeft), (DuoPostures.tentLeft, DuoPostures.tentRight)] {
            let turned = from.chrome.fitted(size: to.size, safeInsets: to.safeInsets, shape: to.shape)
            XCTAssertEqual(turned.source, .fallback(to.name), "\(from.name) -> \(to.name)")
            XCTAssertEqual(turned.clock, to.clock, "\(from.name) -> \(to.name)")
            XCTAssertEqual(turned.cutout, to.cutout, "\(from.name) -> \(to.name)")
        }
    }
}
