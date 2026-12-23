import SwiftUI
import UIKit

enum TabBarAppearance {
    @MainActor
    static func configure() {
        let appearance = make(style: .design)
        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.selectionIndicatorImage = appearance.selectionIndicatorImage
    }

    static func make(style: TabBarStyle) -> UITabBarAppearance {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        switch style.backgroundBlur {
        case .darkMaterial: appearance.backgroundEffect = UIBlurEffect(style: .systemMaterialDark)
        case .lightMaterial: appearance.backgroundEffect = UIBlurEffect(style: .systemMaterialLight)
        }
        appearance.backgroundColor = style.background.uiColor
        appearance.shadowColor = style.hairlineColor.uiColor
        appearance.selectionIndicatorImage = plateImage(style.selectionPlate)

        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = style.inactiveColor.uiColor
        itemAppearance.normal.titleTextAttributes = [
            .foregroundColor: style.inactiveColor.uiColor,
            .font: font(style.titleFont)
        ]
        itemAppearance.selected.iconColor = style.selectedColor.uiColor
        itemAppearance.selected.titleTextAttributes = [
            .foregroundColor: style.selectedColor.uiColor,
            .font: font(style.selectedTitleFont)
        ]

        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance
        return appearance
    }

    /// The pill UIKit centers behind the selected item.
    static func plateImage(_ plate: TabBarSelectionPlate) -> UIImage {
        let size = CGSize(width: plate.width, height: plate.height)
        return UIGraphicsImageRenderer(size: size).image { _ in
            plate.color.uiColor.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2).fill()
        }
        .withRenderingMode(.alwaysOriginal)
    }

    private static func font(_ title: TabBarTitleFont) -> UIFont {
        let weight: UIFont.Weight
        switch title.weight {
        case .medium: weight = .medium
        case .semibold: weight = .semibold
        case .heavy: weight = .heavy
        }
        let base = UIFont.systemFont(ofSize: title.pointSize, weight: weight)
        guard title.rounded, let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: descriptor, size: title.pointSize)
    }
}

extension TabBarColor {
    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: alpha) }
}

/// Bounces the selected tab's symbol once. A SwiftUI `tabItem` ignores `symbolEffect`, so this runs the same effect on
/// the image view inside the native `UITabBar`. If UIKit ever lays the bar out differently, nothing is found and the
/// tab simply does not bounce.
enum TabBarBounce {
    @MainActor
    static func bounceItem(at index: Int) {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        for window in windows {
            guard let tabBar = tabBar(in: window) else { continue }
            symbolViews(in: tabBar, at: index).forEach { $0.addSymbolEffect(.bounce) }
            return
        }
    }

    @MainActor
    static func tabBar(in view: UIView) -> UITabBar? {
        if let tabBar = view as? UITabBar { return tabBar }
        // A plain loop: `lazy.compactMap(...).first` runs the search twice at every level, which doubles with depth.
        for subview in view.subviews {
            if let found = tabBar(in: subview) { return found }
        }
        return nil
    }

    /// The symbol image views of the item at `index`, counted in reading order. Usually one; a glass bar (iOS 26 and
    /// later) draws its row of items twice, plain and through the lens over the selected tab, and both must move.
    @MainActor
    static func symbolViews(in tabBar: UITabBar, at index: Int) -> [UIImageView] {
        let isRightToLeft = tabBar.effectiveUserInterfaceLayoutDirection == .rightToLeft
        return itemRows(in: tabBar).compactMap { row in
            var buttons = row.sorted { $0.frame.minX < $1.frame.minX }
            if isRightToLeft { buttons.reverse() }
            return buttons.indices.contains(index) ? firstSymbolView(in: buttons[index]) : nil
        }
    }

    /// Every view's own controls, where there is exactly one per tab. Any other set of controls means an unfamiliar
    /// bar: better no bounce than the wrong item.
    @MainActor
    private static func itemRows(in view: UIView) -> [[UIView]] {
        let controls = view.subviews.filter { $0 is UIControl }
        if controls.count == AppTab.allCases.count { return [controls] }
        return view.subviews.flatMap { itemRows(in: $0) }
    }

    @MainActor
    private static func firstSymbolView(in view: UIView) -> UIImageView? {
        if let imageView = view as? UIImageView, imageView.image?.isSymbolImage == true { return imageView }
        for subview in view.subviews {
            if let found = firstSymbolView(in: subview) { return found }
        }
        return nil
    }
}
