import SwiftUI

/// Where "Workout complete" puts its results and its actions. Every rectangle is in the view's own coordinates.
/// A phone, a short or tall window and a flat sideways one keep today's single page (`isSplit` false); a half-open
/// fold gives the results one side and the big buttons the other, with nothing within `foldMargin` of the fold.
struct WorkoutCompleteLayout: Equatable {
    static let foldMargin: CGFloat = 20
    /// The gap a tent's buttons keep from its stage.
    static let tentGap: CGFloat = 8
    /// The share of a tent's width the buttons take, on the left.
    static let tentButtonsShare: CGFloat = 0.38
    static let margin: CGFloat = 20
    /// The results never grow wider, so the stats and rows stay readable and clear of the camera cutout.
    static let resultsMaxWidth: CGFloat = 520
    static let buttonGap: CGFloat = 14
    static let closeSize: CGFloat = 44
    /// Room above the buttons for Close: laptop, one row; book and tent, also past the sideways camera cutout.
    static let laptopCloseRow: CGFloat = 48
    /// The gap a book's buttons keep below the sideways cutout.
    static let closeRowCutoutGap: CGFloat = 14
    /// The flat cutout's bottom (62) and the gap: 76. P4 may read the posture's own cutout.
    static var bookCloseRow: CGFloat { DuoPostures.flat.cutout.maxY + closeRowCutoutGap }
    static let bottomPad: CGFloat = 12
    static let fullCheckSize: CGFloat = 120
    static let smallestCheckSize: CGFloat = 48
    /// What the page needs besides the check mark and the exercise rows, and each row.
    static let fixedContentHeight: CGFloat = 190
    static let rowHeight: CGFloat = 52

    let isSplit: Bool
    let results: CGRect
    let done: CGRect
    /// Empty when there is no View in history.
    let history: CGRect
    let close: CGRect
    let checkSize: CGFloat

    /// The old signature, through `chrome(frame:from:shape:)` with nothing reported.
    static func make(frame: CGRect, shape: WindowShape, rowCount: Int, offersHistory: Bool) -> WorkoutCompleteLayout {
        make(frame: frame, chrome: chrome(frame: frame, from: .unknown, shape: shape), rowCount: rowCount,
             offersHistory: offersHistory)
    }

    /// The window's chrome for a view at `frame`: its insets are what the frame leaves at the top and on the left, so
    /// a frame that starts after a left strip mirrors, exactly as the frame alone said before.
    static func chrome(frame: CGRect, from chrome: WindowChrome, shape: WindowShape) -> WindowChrome {
        chrome.fitted(size: CGSize(width: frame.maxX, height: frame.maxY),
                      safeInsets: EdgeInsets(top: max(0, frame.minY), leading: max(0, frame.minX), bottom: 0, trailing: 0),
                      shape: shape)
    }

    /// - Parameters:
    ///   - frame: the view's rectangle in the window.
    ///   - chrome: the window's hardware; its shape picks the page, and a left strip flips a tent's.
    static func make(frame: CGRect, chrome: WindowChrome, rowCount: Int, offersHistory: Bool) -> WorkoutCompleteLayout {
        let shape = chrome.shape
        let inline = WorkoutCompleteLayout(isSplit: false, results: CGRect(origin: .zero, size: frame.size),
                                           done: .zero, history: .zero, close: .zero, checkSize: fullCheckSize)
        switch shape {
        case .phone, .short, .tall, .wide(gutter: nil):
            return inline
        case .laptop(let fold):
            let height = max(0, fold.minY - foldMargin - frame.minY)
            let width = min(frame.width - 2 * margin, resultsMaxWidth)
            let results = CGRect(x: (frame.width - width) / 2, y: 0, width: width, height: height)
            let top = max(0, fold.maxY + foldMargin - frame.minY)
            let actions = CGRect(x: margin, y: top, width: max(0, frame.width - 2 * margin),
                                 height: max(0, frame.height - top - bottomPad))
            let close = CGRect(x: actions.maxX - closeSize, y: actions.minY, width: closeSize, height: closeSize)
            return split(results: results, actions: actions, closeRow: laptopCloseRow, close: close,
                         rowCount: rowCount, offersHistory: offersHistory)
        case .shortWide:
            // Tent mode: the book page. No camera shows here, so the line sits where the results need the room (they
            // hold long exercise names), not where the workout's stage begins.
            let stageLeft = frame.minX + frame.width * tentButtonsShare
            let divider = CGRect(x: stageLeft, y: frame.minY, width: 0, height: frame.height)
            let layout = book(frame: frame, gutter: divider, gap: tentGap, rowCount: rowCount, offersHistory: offersHistory)
            // A strip on the left (the frame starts after it) puts the results on its side and the buttons on the
            // other: the same page, flipped across the frame.
            guard chrome.isMirrored else { return layout }
            func flip(_ rect: CGRect) -> CGRect {
                rect == .zero ? rect : CGRect(x: frame.width - rect.minX - rect.width, y: rect.minY,
                                              width: rect.width, height: rect.height)
            }
            return WorkoutCompleteLayout(isSplit: true, results: flip(layout.results), done: flip(layout.done),
                                         history: flip(layout.history), close: flip(layout.close),
                                         checkSize: layout.checkSize)
        case .wide(.some(let gutter)):
            return book(frame: frame, gutter: gutter, gap: foldMargin, rowCount: rowCount, offersHistory: offersHistory)
        }
    }

    private static func book(frame: CGRect, gutter: CGRect, gap: CGFloat, rowCount: Int, offersHistory: Bool)
        -> WorkoutCompleteLayout {
        let rightX = gutter.maxX + gap - frame.minX
        let width = min(max(0, frame.width - rightX - margin), resultsMaxWidth)
        let results = CGRect(x: rightX + (frame.width - rightX - margin - width) / 2, y: 0, width: width,
                             height: frame.height)
        let actionsWidth = max(0, gutter.minX - gap - frame.minX - margin)
        let actions = CGRect(x: margin, y: 0, width: actionsWidth, height: max(0, frame.height - bottomPad))
        let close = CGRect(x: actions.minX, y: 0, width: closeSize, height: closeSize)
        return split(results: results, actions: actions, closeRow: bookCloseRow, close: close,
                     rowCount: rowCount, offersHistory: offersHistory)
    }

    /// The check mark gives way first: it shrinks until the rest fits, then the page scrolls.
    static func checkSize(forHeight height: CGFloat, rowCount: Int) -> CGFloat {
        let spare = height - fixedContentHeight - CGFloat(rowCount) * rowHeight
        return min(fullCheckSize, max(smallestCheckSize, spare))
    }

    private static func split(results: CGRect, actions: CGRect, closeRow: CGFloat, close: CGRect, rowCount: Int,
                              offersHistory: Bool) -> WorkoutCompleteLayout {
        let buttons = CGRect(x: actions.minX, y: actions.minY + closeRow, width: actions.width,
                             height: max(0, actions.height - closeRow))
        let done: CGRect
        let history: CGRect
        if offersHistory {
            // Done is the bigger of the two.
            let doneHeight = ((buttons.height - buttonGap) * 0.6).rounded()
            done = CGRect(x: buttons.minX, y: buttons.minY, width: buttons.width, height: doneHeight)
            history = CGRect(x: buttons.minX, y: done.maxY + buttonGap, width: buttons.width,
                             height: max(0, buttons.height - doneHeight - buttonGap))
        } else {
            done = buttons
            history = .zero
        }
        return WorkoutCompleteLayout(isSplit: true, results: results, done: done, history: history, close: close,
                                     checkSize: checkSize(forHeight: results.height, rowCount: rowCount))
    }
}
