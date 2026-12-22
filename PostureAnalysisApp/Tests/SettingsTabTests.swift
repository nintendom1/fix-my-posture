import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// Settings as the shell's fifth tab: it keeps its page like the others, and the five items fit the bar.
@MainActor
final class SettingsTabTests: XCTestCase {
    private func settle(_ window: UIWindow, for seconds: Double = 0.1) {
        let end = Date(timeIntervalSinceNow: seconds)
        repeat {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            window.rootViewController?.view.setNeedsLayout()
            window.rootViewController?.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        } while Date() < end
    }

    private func host<Content: View>(_ content: Content, size: CGSize) throws -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = try UIWindow(windowScene: XCTUnwrap(scene))
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: content)
        window.makeKeyAndVisible()
        settle(window, for: 0.4)
        return window
    }

    private func views<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }

    private func navigation(_ controller: UIViewController?) -> [UINavigationController] {
        guard let controller else { return [] }
        return ((controller as? UINavigationController).map { [$0] } ?? [])
            + controller.children.flatMap { navigation($0) }
    }

    /// The stack on the screen: the others are kept out of the window while their tab is not chosen.
    private func shownStack(in window: UIWindow) throws -> UINavigationController {
        let shown = navigation(window.rootViewController).filter { $0.view.window != nil }
        XCTAssertEqual(shown.count, 1, "one stack on the screen: the shell's own does not wrap Settings'")
        return try XCTUnwrap(shown.first)
    }

    private func isBarShown(in window: UIWindow) throws -> Bool {
        let bar = try XCTUnwrap(views(UITabBar.self, in: window).first)
        let frame = bar.convert(bar.bounds, to: window)
        return !bar.isHidden && bar.alpha > 0.01 && frame.minY < window.bounds.maxY - 1
    }

    func testTheShellKeepsSettingsPageWhileAnotherTabIsShownAndAnotherTapReturnsToItsRoot() throws {
        let environment = AppEnvironment(inMemory: true, configuration: .init(skipOpening: true))
        let window = try host(AppShellView(environment: environment), size: DesignWindow.fixedSize)
        defer { window.isHidden = true }
        let router = environment.router
        XCTAssertEqual(SnapshotHost.tabBarButtons(in: window).count, 5)

        router.select(.settings)
        settle(window, for: 0.4)
        router.settingsPath = [.privacy]
        settle(window, for: 0.8)
        let stack = try shownStack(in: window)
        XCTAssertEqual(stack.viewControllers.count, 2)
        let page = stack.topViewController

        router.select(.routines)
        settle(window, for: 0.4)
        XCTAssertFalse(try shownStack(in: window) === stack)
        router.select(.settings)
        settle(window, for: 0.4)
        XCTAssertTrue(try shownStack(in: window) === stack)
        XCTAssertTrue(stack.topViewController === page, "the same page, not one like it")
        XCTAssertTrue(try isBarShown(in: window))

        router.select(.settings)
        settle(window, for: 0.8)
        XCTAssertEqual(stack.viewControllers.count, 1)
    }

    /// A calibration is one task with its own way out, so no other tab can be chosen in the middle of it.
    func testTheTabsStepAsideForACalibrationInSettings() throws {
        let environment = AppEnvironment(inMemory: true, configuration: .init(skipOpening: true))
        let window = try host(AppShellView(environment: environment), size: DesignWindow.fixedSize)
        defer { window.isHidden = true }
        environment.router.select(.settings)
        settle(window, for: 0.4)
        XCTAssertTrue(try isBarShown(in: window))

        environment.settingsViewModel.openCalibration(kind: .initial)
        XCTAssertTrue(environment.router.isCalibratingInSettings)
        settle(window, for: 1)
        XCTAssertFalse(try isBarShown(in: window))

        environment.settingsViewModel.calibration?.finish()
        settle(window, for: 1)
        XCTAssertTrue(try isBarShown(in: window))
    }

    /// Every fold and turn, with the strip coming and going: the same tab, the same page, scrolled to the same place.
    func testFoldingKeepsThePageOpenInSettings() throws {
        let router = AppRouter(selectedTab: .settings)
        // The longest page, which scrolls in every posture.
        router.settingsPath = [.acknowledgements]
        let walk = DuoAuditTests.everyChange
        let box = ChromeBox(chrome: DuoPostureFixtures.duo[walk[0]].chrome)
        let window = try host(FoldingSettings(box: box, router: router), size: CGSize(width: 951, height: 951))
        defer { window.isHidden = true }
        let stack = try shownStack(in: window)
        let page = try XCTUnwrap(stack.topViewController)
        XCTAssertEqual(stack.viewControllers.count, 2)
        let scroll = try XCTUnwrap(views(UIScrollView.self, in: page.view).first)
        scroll.contentOffset.y = 200
        for index in walk.dropFirst() {
            let fixture = DuoPostureFixtures.duo[index]
            box.chrome = fixture.chrome
            settle(window, for: 0.05)
            XCTAssertEqual(router.settingsPath, [.acknowledgements], fixture.name)
            XCTAssertTrue(try shownStack(in: window) === stack, "\(fixture.name): the same stack")
            XCTAssertTrue(stack.topViewController === page, "\(fixture.name): the same page")
            XCTAssertTrue(views(UIScrollView.self, in: page.view).first === scroll, "\(fixture.name): the same scroll view")
            XCTAssertEqual(scroll.contentOffset.y, 200, accuracy: 1, "\(fixture.name): the scroll offset")
        }
    }

    // MARK: Five items

    /// The bar fills the selected symbol, which shows only where the plain one is not filled already.
    func testTheSettingsSymbolIsFilledOnlyWhenSelected() throws {
        let symbol = try XCTUnwrap(IconMap.symbol(for: AppTab.settings.materialIcon))
        XCTAssertFalse(symbol.hasSuffix(".fill"), symbol)
        XCTAssertNotNil(UIImage(systemName: symbol + ".fill"))
    }

    /// The narrowest phone, at the standard and the largest text: no label is cut short or meets the next.
    func testFiveLabelsFitTheNarrowestPhone() throws {
        TabBarAppearance.configure()
        for size in [DynamicTypeSize.large, .accessibility5] {
            let window = try host(SettingsFixtures.tabView().environment(\.dynamicTypeSize, size),
                                  size: DesignWindow.compactSize)
            defer { window.isHidden = true }
            let bar = try XCTUnwrap(views(UITabBar.self, in: window).first)
            let titles = AppTab.allCases.map(\.title)
            let labels = views(UILabel.self, in: bar).filter { titles.contains($0.text ?? "") }
            XCTAssertEqual(Set(labels.compactMap(\.text)), Set(titles), "\(size)")
            for label in labels {
                let name = "\(size) \(label.text ?? "")"
                XCTAssertLessThanOrEqual(label.intrinsicContentSize.width, label.bounds.width + 0.5, name)
                let frame = label.convert(label.bounds, to: window)
                XCTAssertTrue(window.bounds.contains(frame), "\(name) \(frame)")
                for other in labels where other.text != label.text {
                    XCTAssertFalse(frame.intersects(other.convert(other.bounds, to: window)), "\(name) meets \(other.text ?? "")")
                }
            }
        }
    }
}

private struct FoldingSettings: View {
    let box: ChromeBox
    let router: AppRouter

    var body: some View {
        let chrome = box.chrome
        SettingsFixtures.tabView(router: router)
            .frame(width: chrome.size.width, height: chrome.size.height)
            .windowChrome(chrome)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
    }
}
