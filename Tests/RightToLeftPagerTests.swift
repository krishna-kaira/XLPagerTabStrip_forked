//
//  RightToLeftPagerTests.swift
//  XLPagerTabStripTests
//
//  Every scenario runs in LTR and RTL. LTR expectations are the values the unpatched
//  library produces; RTL expectations are their mirror (index 0 at the trailing edge).
//

import XCTest
import UIKit
@testable import XLPagerTabStrip

// MARK: - Fixtures

enum Direction: String, CaseIterable {
    case ltr
    case rtl
}

/// How the tab strip's flow layout is built.
enum TabLayout: String {
    /// Plain `UICollectionViewFlowLayout`, as Zeus' pager bases use today.
    case plain
    /// Reference layout whose tabs mirror reliably in RTL (see `MirroringFlowLayout`).
    case mirroring
    /// Flow layout subclass that only returns `flipsHorizontallyInOppositeLayoutDirection == true`.
    case flipping
    /// No outlets: the library creates the button bar and its layout.
    case libraryDefault

    func makeLayout() -> UICollectionViewFlowLayout? {
        switch self {
        case .plain: return UICollectionViewFlowLayout()
        case .mirroring: return MirroringFlowLayout()
        case .flipping: return FlippingFlowLayout()
        case .libraryDefault: return nil
        }
    }
}

final class FlippingFlowLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }
}

/// Test-only reference for a tab layout that mirrors in RTL whatever the item widths. Returning `true` from
/// `flipsHorizontallyInOppositeLayoutDirection` makes UIKit lay the flow out left to right (observed on the
/// iOS 27 simulator); the layout then mirrors its own attributes when the collection view is RTL.
final class MirroringFlowLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }

    private var isRightToLeft: Bool { collectionView?.effectiveUserInterfaceLayoutDirection == .rightToLeft }
    private var mirrorWidth: CGFloat { max(super.collectionViewContentSize.width, collectionView?.bounds.width ?? 0) }

    override var collectionViewContentSize: CGSize {
        let size = super.collectionViewContentSize
        return isRightToLeft ? CGSize(width: mirrorWidth, height: size.height) : size
    }

    private func mirrored(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        guard isRightToLeft, let copy = attributes.copy() as? UICollectionViewLayoutAttributes else { return attributes }
        copy.frame.origin.x = mirrorWidth - attributes.frame.maxX
        return copy
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard isRightToLeft else { return super.layoutAttributesForElements(in: rect) }
        let physical = CGRect(x: mirrorWidth - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
        return super.layoutAttributesForElements(in: physical)?.map(mirrored)
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        return super.layoutAttributesForItem(at: indexPath).map(mirrored)
    }
}

struct IndicatorEvent: Equatable, CustomStringConvertible {
    let from: Int
    let to: Int
    let progress: CGFloat
    let changed: Bool

    var description: String { "(\(from)->\(to) p=\(progress) changed=\(changed))" }
}

private let pageWidth: CGFloat = 400
private let screenSize = CGSize(width: pageWidth, height: 800)
private let barHeight: CGFloat = 44
private let shortTitles = ["One", "Two", "Three", "Four"]
private let longTitles = ["Announcements and news", "Upcoming events this week", "Frequently asked questions", "Documents and files library"]

final class PageChild: UIViewController, IndicatorInfoProvider {
    private let info: IndicatorInfo

    init(_ title: String) {
        info = IndicatorInfo(title: title)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func indicatorInfo(for pagerTabStripController: PagerTabStripViewController) -> IndicatorInfo {
        return info
    }
}

/// Builds the root view the way a xib would: a screen-sized view, and (optionally) the
/// `buttonBarView` / `containerView` outlets.
@MainActor
private func loadPagerView(_ controller: UIViewController, layout: UICollectionViewFlowLayout?) -> (ButtonBarView?, UIScrollView?) {
    let root = UIView(frame: CGRect(origin: .zero, size: screenSize))
    controller.view = root
    guard let layout = layout else { return (nil, nil) }
    layout.scrollDirection = .horizontal
    let bar = ButtonBarView(frame: CGRect(x: 0, y: 0, width: screenSize.width, height: barHeight), collectionViewLayout: layout)
    bar.autoresizingMask = .flexibleWidth
    let container = UIScrollView(frame: CGRect(x: 0, y: barHeight, width: screenSize.width, height: screenSize.height - barHeight))
    container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    root.addSubview(bar)
    root.addSubview(container)
    return (bar, container)
}

final class ButtonBarPager: ButtonBarPagerTabStripViewController {
    var pages: [UIViewController]
    let tabLayout: TabLayout
    private(set) var events: [IndicatorEvent] = []
    private(set) var appearCount = 0

    init(pages: [UIViewController], tabLayout: TabLayout) {
        self.pages = pages
        self.tabLayout = tabLayout
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func loadView() {
        let (bar, container) = loadPagerView(self, layout: tabLayout.makeLayout())
        if let bar = bar { buttonBarView = bar }
        if let container = container { containerView = container }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appearCount += 1
    }

    override func viewControllers(for pagerTabStripController: PagerTabStripViewController) -> [UIViewController] {
        return pages
    }

    override func updateIndicator(for viewController: PagerTabStripViewController, fromIndex: Int, toIndex: Int, withProgressPercentage progressPercentage: CGFloat, indexWasChanged: Bool) {
        super.updateIndicator(for: viewController, fromIndex: fromIndex, toIndex: toIndex, withProgressPercentage: progressPercentage, indexWasChanged: indexWasChanged)
        events.append(IndicatorEvent(from: fromIndex, to: toIndex, progress: progressPercentage, changed: indexWasChanged))
    }

    override func updateIndicator(for viewController: PagerTabStripViewController, fromIndex: Int, toIndex: Int) {
        super.updateIndicator(for: viewController, fromIndex: fromIndex, toIndex: toIndex)
        events.append(IndicatorEvent(from: fromIndex, to: toIndex, progress: -1, changed: fromIndex != toIndex))
    }

    func resetEvents() { events.removeAll() }
}

final class BaseButtonBarPager: ExampleBaseButtonBarPagerTabStripViewController {
    var pages: [UIViewController]
    let tabLayout: TabLayout
    private(set) var events: [IndicatorEvent] = []

    init(pages: [UIViewController], tabLayout: TabLayout) {
        self.pages = pages
        self.tabLayout = tabLayout
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func loadView() {
        let (bar, container) = loadPagerView(self, layout: tabLayout.makeLayout())
        if let bar = bar { buttonBarView = bar }
        if let container = container { containerView = container }
    }

    override func viewControllers(for pagerTabStripController: PagerTabStripViewController) -> [UIViewController] {
        return pages
    }

    override func updateIndicator(for viewController: PagerTabStripViewController, fromIndex: Int, toIndex: Int) {
        super.updateIndicator(for: viewController, fromIndex: fromIndex, toIndex: toIndex)
        events.append(IndicatorEvent(from: fromIndex, to: toIndex, progress: -1, changed: fromIndex != toIndex))
    }

    func resetEvents() { events.removeAll() }
}

final class PlainPager: PagerTabStripViewController, PagerTabStripDataSource, PagerTabStripDelegate {
    var pages: [UIViewController]
    private(set) var events: [IndicatorEvent] = []

    init(pages: [UIViewController]) {
        self.pages = pages
        super.init(nibName: nil, bundle: nil)
        datasource = self
        delegate = self
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func loadView() {
        _ = loadPagerView(self, layout: nil)
    }

    override func viewControllers(for pagerTabStripController: PagerTabStripViewController) -> [UIViewController] {
        return pages
    }

    func updateIndicator(for viewController: PagerTabStripViewController, fromIndex: Int, toIndex: Int) {
        events.append(IndicatorEvent(from: fromIndex, to: toIndex, progress: -1, changed: fromIndex != toIndex))
    }

    func resetEvents() { events.removeAll() }
}

final class FakeTransitionCoordinator: NSObject, UIViewControllerTransitionCoordinator {
    private var completions: [(UIViewControllerTransitionCoordinatorContext) -> Void] = []

    func animate(alongsideTransition animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?, completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)? = nil) -> Bool {
        if let completion = completion { completions.append(completion) }
        return true
    }

    func animateAlongsideTransition(in view: UIView?, animation: ((UIViewControllerTransitionCoordinatorContext) -> Void)?, completion: ((UIViewControllerTransitionCoordinatorContext) -> Void)? = nil) -> Bool {
        if let completion = completion { completions.append(completion) }
        return true
    }

    func notifyWhenInteractionEnds(_ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void) {}
    func notifyWhenInteractionChanges(_ handler: @escaping (UIViewControllerTransitionCoordinatorContext) -> Void) {}

    var isAnimated: Bool { false }
    var presentationStyle: UIModalPresentationStyle { .none }
    var initiallyInteractive: Bool { false }
    var isInterruptible: Bool { false }
    var isInteractive: Bool { false }
    var isCancelled: Bool { false }
    var transitionDuration: TimeInterval { 0 }
    var percentComplete: CGFloat { 1 }
    var completionVelocity: CGFloat { 1 }
    var completionCurve: UIView.AnimationCurve { .linear }
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { nil }
    func view(forKey key: UITransitionContextViewKey) -> UIView? { nil }
    var containerView: UIView { UIView() }
    var targetTransform: CGAffineTransform { .identity }

    func finish() {
        completions.forEach { $0(self) }
        completions.removeAll()
    }
}

// MARK: - Helpers

@MainActor
private func forceRightToLeft(_ view: UIView) {
    view.semanticContentAttribute = .forceRightToLeft
    view.subviews.forEach(forceRightToLeft)
}

@MainActor
private func spinRunLoop(_ seconds: TimeInterval = 0.05) {
    RunLoop.current.run(until: Date().addingTimeInterval(seconds))
}

/// Physical `contentOffset.x` that shows logical page `index`, written out independently of the library.
private func expectedPageOffset(_ index: Int, count: Int, width: CGFloat = pageWidth, _ direction: Direction) -> CGFloat {
    return direction == .ltr ? CGFloat(index) * width : CGFloat(count - 1 - index) * width
}

/// UIScrollView's animated `setContentOffset` does not advance in a hostless test process, so
/// animated moves are finished the way UIKit would: final offset, then the end-of-animation callback.
@MainActor
private func finishContainerScroll(_ pager: PagerTabStripViewController, at index: Int, count: Int, _ direction: Direction) {
    pager.containerView.setContentOffset(CGPoint(x: expectedPageOffset(index, count: count, direction), y: 0), animated: false)
    pager.scrollViewDidEndScrollingAnimation(pager.containerView)
}

/// Root of the test window. Appearance is forwarded by hand so the pager sees the same order as in an
/// app (viewWillAppear, layout, viewDidAppear); a bare window root gets viewDidAppear before any layout here.
final class ManualAppearanceContainer: UIViewController {
    override var shouldAutomaticallyForwardAppearanceMethods: Bool { false }

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: screenSize))
    }
}

@MainActor
final class Host {
    let window: UIWindow
    let container = ManualAppearanceContainer()
    let controller: UIViewController

    init(_ controller: UIViewController, _ direction: Direction, useTraitOverride: Bool = false) {
        self.controller = controller
        window = UIWindow(frame: CGRect(origin: .zero, size: screenSize))
        if direction == .rtl, useTraitOverride, #available(iOS 17.0, *) {
            window.traitOverrides.layoutDirection = .rightToLeft
        }
        window.rootViewController = container
        window.isHidden = false
        container.view.layoutIfNeeded()

        controller.loadViewIfNeeded()
        if direction == .rtl, !useTraitOverride {
            window.semanticContentAttribute = .forceRightToLeft
            forceRightToLeft(container.view)
            forceRightToLeft(controller.view)
        }
        container.addChild(controller)
        controller.view.frame = container.view.bounds
        controller.beginAppearanceTransition(true, animated: false)
        container.view.addSubview(controller.view)
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        controller.endAppearanceTransition()
        controller.didMove(toParent: container)
        spinRunLoop()
    }

    func resize(to size: CGSize) {
        window.frame = CGRect(origin: .zero, size: size)
        container.view.frame = window.bounds
        controller.view.frame = container.view.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    func tearDown() {
        window.isHidden = true
        window.rootViewController = nil
    }
}

// MARK: - Tests

@MainActor
final class RightToLeftPagerTests: XCTestCase {

    private var hosts: [Host] = []

    override func tearDown() {
        hosts.forEach { $0.tearDown() }
        hosts.removeAll()
        super.tearDown()
    }

    /// RTL uses the mirroring reference layout unless a test asks otherwise; LTR uses the plain layout Zeus uses today.
    private func makeButtonBarPager(_ direction: Direction, titles: [String] = shortTitles, tabLayout: TabLayout? = nil, configure: (ButtonBarPager) -> Void = { _ in }) -> ButtonBarPager {
        let pager = ButtonBarPager(pages: titles.map(PageChild.init), tabLayout: tabLayout ?? defaultTabLayout(direction))
        configure(pager)
        hosts.append(Host(pager, direction))
        return pager
    }

    private func defaultTabLayout(_ direction: Direction) -> TabLayout {
        return direction == .rtl ? .mirroring : .plain
    }

    private func cellFrame(_ buttonBar: ButtonBarView, _ index: Int) -> CGRect {
        return buttonBar.layoutAttributesForItem(at: IndexPath(item: index, section: 0))!.frame
    }

    private func assertIndicatorUnderCell(_ buttonBar: ButtonBarView, _ index: Int, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let cell = cellFrame(buttonBar, index)
        XCTAssertEqual(buttonBar.selectedBar.frame.minX, cell.minX, accuracy: 0.5, "indicator x, \(context)", file: file, line: line)
        XCTAssertEqual(buttonBar.selectedBar.frame.width, cell.width, accuracy: 0.5, "indicator width, \(context)", file: file, line: line)
    }

    private func assertShowsPage(_ pager: PagerTabStripViewController, _ pages: [UIViewController], _ index: Int, _ direction: Direction, width: CGFloat = pageWidth, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let expected = expectedPageOffset(index, count: pages.count, width: width, direction)
        XCTAssertEqual(pager.currentIndex, index, "currentIndex, \(context)", file: file, line: line)
        XCTAssertEqual(pager.containerView.contentOffset.x, expected, accuracy: 0.5, "contentOffset, \(context)", file: file, line: line)
        XCTAssertTrue(pages[index].parent === pager, "child \(index) attached, \(context)", file: file, line: line)
        XCTAssertEqual(pages[index].view.frame.minX, expected, accuracy: 0.5, "child \(index) frame, \(context)", file: file, line: line)
    }

    /// `mirrored == true` means index 0 is the rightmost tab.
    private func assertTabOrder(_ buttonBar: ButtonBarView, count: Int, mirrored: Bool, _ context: String = "", file: StaticString = #filePath, line: UInt = #line) {
        for index in 1..<count {
            let previous = cellFrame(buttonBar, index - 1)
            let current = cellFrame(buttonBar, index)
            if mirrored {
                XCTAssertGreaterThan(previous.minX, current.minX, "tab \(index - 1) right of tab \(index) \(context)", file: file, line: line)
            } else {
                XCTAssertLessThan(previous.minX, current.minX, "tab \(index - 1) left of tab \(index) \(context)", file: file, line: line)
            }
        }
    }

    private func assertCellVisible(_ buttonBar: ButtonBarView, _ index: Int, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let cell = cellFrame(buttonBar, index)
        let visible = CGRect(origin: buttonBar.contentOffset, size: buttonBar.bounds.size)
        XCTAssertGreaterThanOrEqual(cell.minX, visible.minX - 0.5, "tab \(index) visible (left), \(context)", file: file, line: line)
        XCTAssertLessThanOrEqual(cell.maxX, visible.maxX + 0.5, "tab \(index) visible (right), \(context)", file: file, line: line)
    }

    // MARK: Environment

    func testDirectionIsAppliedToPagerHierarchy() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            let expected: UIUserInterfaceLayoutDirection = direction == .ltr ? .leftToRight : .rightToLeft
            XCTAssertEqual(pager.view.effectiveUserInterfaceLayoutDirection, expected, direction.rawValue)
            XCTAssertEqual(pager.buttonBarView.effectiveUserInterfaceLayoutDirection, expected, direction.rawValue)
            XCTAssertEqual(pager.containerView.effectiveUserInterfaceLayoutDirection, expected, direction.rawValue)
            XCTAssertEqual(pager.appearCount, 1, "\(direction.rawValue) appearance delivered once")
        }
    }

    /// Q-18 evidence: what UIKit does with the tab strip in RTL, on the simulator these tests run on.
    /// - plain flow layout, equal-width tabs (stretched to fill): mirrored, although the property reports `false`;
    /// - plain flow layout, text-sized tabs of differing widths: not mirrored;
    /// - subclass returning `flipsHorizontallyInOppositeLayoutDirection == true`: not mirrored;
    /// - `MirroringFlowLayout`: mirrored, leading inset (`sectionInset.left`) on the physical right.
    func testUIKitTabStripMirroringInRTL() {
        let uniform = makeButtonBarPager(.rtl, titles: shortTitles, tabLayout: .plain)
        XCTAssertFalse(uniform.buttonBarView.collectionViewLayout.flipsHorizontallyInOppositeLayoutDirection)
        assertTabOrder(uniform.buttonBarView, count: 4, mirrored: true, "plain, equal widths")

        let textSized = makeButtonBarPager(.rtl, titles: longTitles, tabLayout: .plain)
        assertTabOrder(textSized.buttonBarView, count: 4, mirrored: false, "plain, differing widths")

        let flipping = makeButtonBarPager(.rtl, titles: shortTitles, tabLayout: .flipping)
        assertTabOrder(flipping.buttonBarView, count: 4, mirrored: false, "flipping subclass")

        var frames: [Direction: [CGRect]] = [:]
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction, titles: longTitles, tabLayout: .mirroring) {
                $0.settings.style.buttonBarLeftContentInset = 10
                $0.settings.style.buttonBarRightContentInset = 30
            }
            assertTabOrder(pager.buttonBarView, count: longTitles.count, mirrored: direction == .rtl, "mirroring layout \(direction.rawValue)")
            let contentWidth = pager.buttonBarView.contentSize.width
            let first = cellFrame(pager.buttonBarView, 0)
            XCTAssertEqual(direction == .ltr ? first.minX : contentWidth - first.maxX, 10, accuracy: 0.5, direction.rawValue)
            frames[direction] = (0..<longTitles.count).map { cellFrame(pager.buttonBarView, $0) }
        }
        let contentWidth = frames[.ltr]!.last!.maxX + 30
        for (ltr, rtl) in zip(frames[.ltr]!, frames[.rtl]!) {
            XCTAssertEqual(rtl.minX, contentWidth - ltr.maxX, accuracy: 0.5)
            XCTAssertEqual(rtl.width, ltr.width, accuracy: 0.5)
        }
    }

    // MARK: Initial state

    func testInitialSelectionShowsIndexZeroAtLeadingEdge() {
        for direction in Direction.allCases {
            for titles in [shortTitles, longTitles] {
                let pager = makeButtonBarPager(direction, titles: titles)
                let context = "\(direction.rawValue) \(titles == shortTitles ? "short" : "long")"
                XCTAssertEqual(pager.containerView.contentSize.width, pageWidth * 4, accuracy: 0.5, context)
                assertShowsPage(pager, pager.pages, 0, direction, context)
                XCTAssertFalse(pager.events.isEmpty, "indicator was positioned, \(context)")
                XCTAssertFalse(pager.events.contains { $0.changed }, "no index change on first layout, \(context): \(pager.events)")
                XCTAssertFalse(pager.events.contains { $0.to != 0 || $0.from != 0 }, "first layout reports only index 0, \(context): \(pager.events)")
                assertTabOrder(pager.buttonBarView, count: titles.count, mirrored: direction == .rtl, context)
                assertIndicatorUnderCell(pager.buttonBarView, 0, context)
                assertCellVisible(pager.buttonBarView, 0, context)
                if titles == longTitles {
                    let maxOffset = pager.buttonBarView.contentSize.width - pager.buttonBarView.bounds.width
                    XCTAssertEqual(pager.buttonBarView.contentOffset.x, direction == .ltr ? 0 : maxOffset, accuracy: 0.5, context)
                }
            }
        }
    }

    func testInitialSelectionWithLibraryCreatedButtonBar() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction, tabLayout: .libraryDefault)
            assertShowsPage(pager, pager.pages, 0, direction, "\(direction.rawValue) library button bar")
            assertIndicatorUnderCell(pager.buttonBarView, 0, "\(direction.rawValue) library button bar")
        }
    }

    func testInitialSelectionWithWindowTraitOverride() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("traitOverrides needs iOS 17") }
        let pager = ButtonBarPager(pages: shortTitles.map(PageChild.init), tabLayout: .mirroring)
        hosts.append(Host(pager, .rtl, useTraitOverride: true))
        XCTAssertEqual(pager.view.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertEqual(pager.buttonBarView.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        assertShowsPage(pager, pager.pages, 0, .rtl, "trait override")
        assertTabOrder(pager.buttonBarView, count: shortTitles.count, mirrored: true, "trait override")
        assertIndicatorUnderCell(pager.buttonBarView, 0, "trait override")
    }

    /// Existing behaviour, kept in both directions: an index requested before the first layout is dropped,
    /// because the first `updateContent()` resets `preCurrentIndex` before `viewDidAppear` reads it.
    func testPreselectionBeforeFirstLayoutMatchesLTR() {
        for direction in Direction.allCases {
            let pager = ButtonBarPager(pages: shortTitles.map(PageChild.init), tabLayout: defaultTabLayout(direction))
            pager.moveToViewController(at: 2, animated: false)
            XCTAssertEqual(pager.preCurrentIndex, 2)
            hosts.append(Host(pager, direction))
            XCTAssertEqual(pager.appearCount, 1, direction.rawValue)
            assertShowsPage(pager, pager.pages, 0, direction, "preselected \(direction.rawValue)")
            assertIndicatorUnderCell(pager.buttonBarView, 0, "preselected \(direction.rawValue)")
        }
    }

    func testMoveBeforeAppearanceAfterFirstLayout() {
        for direction in Direction.allCases {
            let pager = ButtonBarPager(pages: shortTitles.map(PageChild.init), tabLayout: defaultTabLayout(direction))
            let host = Host(pager, direction)
            hosts.append(host)
            pager.beginAppearanceTransition(false, animated: false)
            pager.endAppearanceTransition()
            host.window.isHidden = true
            pager.view.removeFromSuperview()

            pager.moveToViewController(at: 2, animated: true)
            XCTAssertEqual(pager.preCurrentIndex, 2, direction.rawValue)
            pager.beginAppearanceTransition(true, animated: false)
            host.container.view.addSubview(pager.view)
            host.window.isHidden = false
            pager.view.layoutIfNeeded()
            pager.endAppearanceTransition()

            // viewDidAppear starts an animated, skip-intermediate move: the current child is parked in slot 1.
            XCTAssertEqual(pager.containerView.contentOffset.x, expectedPageOffset(1, count: 4, direction), accuracy: 0.5, "\(direction.rawValue) jump slot")
            XCTAssertEqual(pager.pages[0].view.frame.minX, expectedPageOffset(1, count: 4, direction), accuracy: 0.5, "\(direction.rawValue) parked child")
            finishContainerScroll(pager, at: 2, count: 4, direction)
            assertShowsPage(pager, pager.pages, 2, direction, "\(direction.rawValue) after appearance")
            assertIndicatorUnderCell(pager.buttonBarView, 2, "\(direction.rawValue) after appearance")
        }
    }

    // MARK: Index from offset

    func testIndexForEachPageOffset() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            for index in [1, 2, 3, 2, 0, 3, 0] {
                let context = "\(direction.rawValue) page \(index)"
                pager.containerView.contentOffset = CGPoint(x: expectedPageOffset(index, count: 4, direction), y: 0)
                assertShowsPage(pager, pager.pages, index, direction, context)
                XCTAssertEqual(pager.pageFor(contentOffset: pager.containerView.contentOffset.x), index, context)
                XCTAssertEqual(pager.pageOffsetForChild(at: index), expectedPageOffset(index, count: 4, direction), accuracy: 0.5, context)
                XCTAssertEqual(try pager.offsetForChild(viewController: pager.pages[index]), expectedPageOffset(index, count: 4, direction), accuracy: 0.5, context)
                assertIndicatorUnderCell(pager.buttonBarView, index, context)
            }
        }
    }

    func testOnlyNeighbouringChildrenAreAttached() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            pager.containerView.contentOffset = CGPoint(x: expectedPageOffset(1, count: 4, direction) + (direction == .ltr ? 100 : -100), y: 0)
            let attached = pager.pages.indices.filter { pager.pages[$0].parent === pager }
            XCTAssertEqual(attached, [1, 2], direction.rawValue)
            for index in attached {
                XCTAssertEqual(pager.pages[index].view.frame.minX, expectedPageOffset(index, count: 4, direction), accuracy: 0.5, "\(direction.rawValue) child \(index)")
            }
        }
    }

    // MARK: Programmatic moves

    func testMoveToViewControllerNotAnimated() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            for index in [2, 0, 3, 1] {
                XCTAssertTrue(pager.canMoveTo(index: index))
                pager.moveToViewController(at: index, animated: false)
                assertShowsPage(pager, pager.pages, index, direction, "\(direction.rawValue) move to \(index)")
                assertIndicatorUnderCell(pager.buttonBarView, index, "\(direction.rawValue) move to \(index)")
                XCTAssertFalse(pager.canMoveTo(index: index))
            }
            pager.moveTo(viewController: pager.pages[3], animated: false)
            assertShowsPage(pager, pager.pages, 3, direction, "\(direction.rawValue) moveTo(viewController:)")
            XCTAssertFalse(pager.canMoveTo(index: 4))
        }
    }

    func testMoveToViewControllerAnimatedSkipsIntermediate() {
        var events: [Direction: [IndicatorEvent]] = [:]
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            pager.resetEvents()
            pager.moveToViewController(at: 3, animated: true)

            // Jump: the current child is parked in page slot 2, then the scroll animates to slot 3.
            XCTAssertEqual(pager.containerView.contentOffset.x, expectedPageOffset(2, count: 4, direction), accuracy: 0.5, direction.rawValue)
            XCTAssertEqual(pager.pages[0].view.frame.minX, expectedPageOffset(2, count: 4, direction), accuracy: 0.5, "\(direction.rawValue) current child parked in slot 2")
            XCTAssertNil(pager.pages[1].parent, "\(direction.rawValue) intermediate child 1 never attached")
            XCTAssertNil(pager.pages[2].parent, "\(direction.rawValue) intermediate child 2 never attached")
            XCTAssertFalse(pager.view.isUserInteractionEnabled, direction.rawValue)

            finishContainerScroll(pager, at: 3, count: 4, direction)
            assertShowsPage(pager, pager.pages, 3, direction, "\(direction.rawValue) after animation")
            assertIndicatorUnderCell(pager.buttonBarView, 3, "\(direction.rawValue) after animation")
            XCTAssertTrue(pager.view.isUserInteractionEnabled, direction.rawValue)

            pager.moveToViewController(at: 0, animated: false)
            assertShowsPage(pager, pager.pages, 0, direction, "\(direction.rawValue) back to 0")
            XCTAssertNil(pager.pages[3].parent, "\(direction.rawValue) child 3 detached")
            events[direction] = pager.events
        }
        XCTAssertEqual(events[.rtl], events[.ltr])
    }

    // MARK: Progressive tracking

    /// Logical offsets of a scripted swipe (LTR x). RTL uses the mirrored physical x.
    private let swipeScript: [CGFloat] = [0, 50, 150, 199, 200, 201, 260, 400, 520, 800, 1000, 1200, 1290, 1200, 800, 700, 600, 400, 300, 0, -80, -20, 0]

    func testProgressiveCallbacksAndIndicatorMatchLTR() {
        for titles in [shortTitles, longTitles] {
            var events: [Direction: [IndicatorEvent]] = [:]
            var bars: [Direction: [CGRect]] = [:]
            var strips: [Direction: [CGFloat]] = [:]
            var cells: [Direction: [CGRect]] = [:]
            var indices: [Direction: [Int]] = [:]
            var stripLimit: CGFloat = 0
            for direction in Direction.allCases {
                let pager = makeButtonBarPager(direction, titles: titles)
                pager.resetEvents()
                var barFrames: [CGRect] = []
                var stripOffsets: [CGFloat] = []
                var currentIndices: [Int] = []
                for logical in swipeScript {
                    let x = direction == .ltr ? logical : pageWidth * 3 - logical
                    pager.containerView.contentOffset = CGPoint(x: x, y: 0)
                    barFrames.append(pager.buttonBarView.selectedBar.frame)
                    stripOffsets.append(pager.buttonBarView.contentOffset.x)
                    currentIndices.append(pager.currentIndex)
                }
                events[direction] = pager.events
                bars[direction] = barFrames
                strips[direction] = stripOffsets
                indices[direction] = currentIndices
                cells[direction] = (0..<4).map { cellFrame(pager.buttonBarView, $0) }
                stripLimit = max(0, pager.buttonBarView.contentSize.width - pager.buttonBarView.bounds.width)
            }
            let tag = titles == shortTitles ? "short" : "long"
            XCTAssertEqual(indices[.ltr], [0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 3, 3, 3, 3, 2, 2, 2, 1, 1, 0, 0, 0, 0], tag)
            XCTAssertEqual(indices[.rtl], indices[.ltr], tag)
            XCTAssertEqual(events[.rtl], events[.ltr], tag)

            // Tabs are mirrored, so the indicator and the strip scroll must be mirrored too.
            let axis = cells[.rtl]![0].maxX + cells[.ltr]![0].minX
            for step in swipeScript.indices {
                let ltr = bars[.ltr]![step], rtl = bars[.rtl]![step]
                XCTAssertEqual(rtl.minX, axis - ltr.maxX, accuracy: 0.5, "\(tag) indicator x at step \(step) (logical \(swipeScript[step]))")
                XCTAssertEqual(rtl.width, ltr.width, accuracy: 0.5, "\(tag) indicator width at step \(step)")
                XCTAssertEqual(strips[.rtl]![step], stripLimit - strips[.ltr]![step], accuracy: 0.5, "\(tag) strip offset at step \(step)")
            }
        }
    }

    func testElasticIndicatorPastFirstAndLastTab() {
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            let first = cellFrame(pager.buttonBarView, 0)
            let last = cellFrame(pager.buttonBarView, 3)

            // Pull past index 0 (LTR: content dragged right; RTL: dragged left).
            pager.containerView.contentOffset = CGPoint(x: direction == .ltr ? -100 : pageWidth * 3 + 100, y: 0)
            let beforeFirst = pager.buttonBarView.selectedBar.frame
            if direction == .ltr {
                XCTAssertLessThan(beforeFirst.minX, first.minX, "indicator moves outward past tab 0")
            } else {
                XCTAssertGreaterThan(beforeFirst.maxX, first.maxX, "indicator moves outward past tab 0")
            }

            pager.moveToViewController(at: 3, animated: false)
            pager.containerView.contentOffset = CGPoint(x: direction == .ltr ? pageWidth * 3 + 100 : -100, y: 0)
            let afterLast = pager.buttonBarView.selectedBar.frame
            if direction == .ltr {
                XCTAssertGreaterThan(afterLast.maxX, last.maxX, "indicator moves outward past last tab")
            } else {
                XCTAssertLessThan(afterLast.minX, last.minX, "indicator moves outward past last tab")
            }
        }
    }

    // MARK: Tab strip scrolling and alignment

    func testLongTabStripScrollMirrorsLTR() {
        for alignment in [SelectedBarAlignment.center, .left, .right, .progressive] {
            var offsets: [Direction: [CGFloat]] = [:]
            var limits: [Direction: CGFloat] = [:]
            for direction in Direction.allCases {
                let pager = makeButtonBarPager(direction, titles: longTitles) {
                    $0.settings.style.buttonBarLeftContentInset = 10
                    $0.settings.style.buttonBarRightContentInset = 30
                }
                pager.buttonBarView.selectedBarAlignment = alignment
                var values: [CGFloat] = []
                for index in [1, 2, 3, 1, 0] {
                    pager.moveToViewController(at: index, animated: false)
                    values.append(pager.buttonBarView.contentOffset.x)
                    assertIndicatorUnderCell(pager.buttonBarView, index, "\(direction.rawValue) \(alignment) tab \(index)")
                    if alignment != .progressive {
                        assertCellVisible(pager.buttonBarView, index, "\(direction.rawValue) \(alignment) tab \(index)")
                    }
                }
                offsets[direction] = values
                limits[direction] = pager.buttonBarView.contentSize.width - pager.buttonBarView.bounds.width
            }
            XCTAssertEqual(limits[.rtl]!, limits[.ltr]!, accuracy: 0.5)
            for (ltr, rtl) in zip(offsets[.ltr]!, offsets[.rtl]!) {
                XCTAssertEqual(rtl, limits[.ltr]! - ltr, accuracy: 0.5, "\(alignment): RTL strip offset mirrors LTR")
            }
        }
    }

    func testLeadingAndTrailingAlignmentInRTL() {
        let pager = makeButtonBarPager(.rtl, titles: longTitles) {
            $0.settings.style.buttonBarLeftContentInset = 10
            $0.settings.style.buttonBarRightContentInset = 30
        }
        let buttonBar = pager.buttonBarView!
        let width = buttonBar.bounds.width

        buttonBar.selectedBarAlignment = .left
        pager.moveToViewController(at: 2, animated: false)
        XCTAssertEqual(cellFrame(buttonBar, 2).maxX - buttonBar.contentOffset.x, width - 10, accuracy: 0.5, ".left = leading edge + leading inset")

        buttonBar.selectedBarAlignment = .right
        pager.moveToViewController(at: 1, animated: false)
        XCTAssertEqual(cellFrame(buttonBar, 1).minX - buttonBar.contentOffset.x, 30, accuracy: 0.5, ".right = trailing edge + trailing inset")
    }

    /// Zeus today: plain flow layout with text-sized tabs, which UIKit leaves in LTR order. Pages are still RTL,
    /// the indicator lands under the tab of the current index, and the strip scrolls as in LTR.
    func testRTLPagesWithUnmirroredTabs() {
        let ltr = makeButtonBarPager(.ltr, titles: longTitles)
        let rtl = makeButtonBarPager(.rtl, titles: longTitles, tabLayout: .plain)
        assertTabOrder(rtl.buttonBarView, count: 4, mirrored: false, "unmirrored tabs")
        assertShowsPage(rtl, rtl.pages, 0, .rtl, "unmirrored tabs initial")
        assertIndicatorUnderCell(rtl.buttonBarView, 0, "unmirrored tabs initial")
        XCTAssertEqual(rtl.buttonBarView.contentOffset.x, ltr.buttonBarView.contentOffset.x, accuracy: 0.5)
        for index in [1, 3, 2, 0] {
            ltr.moveToViewController(at: index, animated: false)
            rtl.moveToViewController(at: index, animated: false)
            assertShowsPage(rtl, rtl.pages, index, .rtl, "unmirrored tabs \(index)")
            assertIndicatorUnderCell(rtl.buttonBarView, index, "unmirrored tabs \(index)")
            XCTAssertEqual(rtl.buttonBarView.contentOffset.x, ltr.buttonBarView.contentOffset.x, accuracy: 0.5, "unmirrored strip scrolls like LTR, tab \(index)")
        }
    }

    /// Plain flow layout with equal-width tabs, which UIKit mirrors natively.
    func testRTLWithNativelyMirroredTabs() {
        var events: [Direction: [IndicatorEvent]] = [:]
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction, tabLayout: .plain)
            assertTabOrder(pager.buttonBarView, count: 4, mirrored: direction == .rtl, direction.rawValue)
            assertShowsPage(pager, pager.pages, 0, direction, "\(direction.rawValue) plain initial")
            assertIndicatorUnderCell(pager.buttonBarView, 0, "\(direction.rawValue) plain initial")
            pager.resetEvents()
            for logical in swipeScript {
                pager.containerView.contentOffset = CGPoint(x: direction == .ltr ? logical : pageWidth * 3 - logical, y: 0)
            }
            for index in [2, 0, 3, 1] {
                pager.moveToViewController(at: index, animated: false)
                assertShowsPage(pager, pager.pages, index, direction, "\(direction.rawValue) plain \(index)")
                assertIndicatorUnderCell(pager.buttonBarView, index, "\(direction.rawValue) plain \(index)")
            }
            events[direction] = pager.events
        }
        XCTAssertEqual(events[.rtl], events[.ltr])
    }

    func testSingleTab() {
        for direction in Direction.allCases {
            for tabLayout in [TabLayout.plain, .mirroring] {
                let label = "\(direction.rawValue) \(tabLayout.rawValue)"
                let pager = makeButtonBarPager(direction, titles: ["One"], tabLayout: tabLayout) {
                    $0.settings.style.buttonBarLeftContentInset = 10
                    $0.settings.style.buttonBarRightContentInset = 30
                    $0.settings.style.buttonBarItemsShouldFillAvailableWidth = false
                }
                assertShowsPage(pager, pager.pages, 0, direction, label)
                assertIndicatorUnderCell(pager.buttonBarView, 0, label)
                assertCellVisible(pager.buttonBarView, 0, label)
            }
        }
    }

    // MARK: Common (non-progressive) behaviour

    func testCommonBehaviourBaseButtonBarPager() {
        var events: [Direction: [IndicatorEvent]] = [:]
        for direction in Direction.allCases {
            let pager = BaseButtonBarPager(pages: shortTitles.map(PageChild.init), tabLayout: defaultTabLayout(direction))
            pager.pagerBehaviour = .common(skipIntermediateViewControllers: true)
            hosts.append(Host(pager, direction))
            assertShowsPage(pager, pager.pages, 0, direction, "\(direction.rawValue) initial")
            assertTabOrder(pager.buttonBarView, count: 4, mirrored: direction == .rtl)
            assertIndicatorUnderCell(pager.buttonBarView, 0, "\(direction.rawValue) initial")
            pager.resetEvents()
            for index in [1, 3, 2, 0] {
                pager.moveToViewController(at: index, animated: false)
                assertShowsPage(pager, pager.pages, index, direction, "\(direction.rawValue) common \(index)")
                assertIndicatorUnderCell(pager.buttonBarView, index, "\(direction.rawValue) common \(index)")
            }
            events[direction] = pager.events
        }
        XCTAssertEqual(events[.rtl], events[.ltr])
    }

    func testPlainPagerDelegateIndices() {
        var events: [Direction: [IndicatorEvent]] = [:]
        for direction in Direction.allCases {
            let pager = PlainPager(pages: shortTitles.map(PageChild.init))
            hosts.append(Host(pager, direction))
            assertShowsPage(pager, pager.pages, 0, direction, "\(direction.rawValue) initial")
            pager.resetEvents()
            for logical in swipeScript {
                let x = direction == .ltr ? logical : pageWidth * 3 - logical
                pager.containerView.contentOffset = CGPoint(x: x, y: 0)
            }
            events[direction] = pager.events
        }
        XCTAssertEqual(events[.rtl], events[.ltr])
    }

    // MARK: Reload and rotation

    /// Reload may emit a different number of redundant callbacks per direction (in LTR UIKit's own offset clamp adds
    /// one), so per reload this asserts that every callback names the expected index and the last one matches LTR.
    func testReloadPagerTabStripView() {
        // (index before reload, page count after reload, expected index after reload)
        let steps = [(3, 3, 2), (1, 4, 1), (1, 2, 1), (0, 4, 0), (3, 1, 0), (0, 3, 0)]
        var lastEvents: [Direction: [IndicatorEvent?]] = [:]
        for direction in Direction.allCases {
            let pager = makeButtonBarPager(direction)
            for (before, count, expected) in steps {
                let label = "\(direction.rawValue) \(before) -> \(count) pages"
                pager.moveToViewController(at: before, animated: false)
                pager.resetEvents()
                pager.pages = Array(shortTitles.prefix(count)).map(PageChild.init)
                pager.reloadPagerTabStripView()
                pager.view.layoutIfNeeded()

                XCTAssertFalse(pager.events.isEmpty, label)
                for event in pager.events {
                    XCTAssertEqual(event.to, expected, "\(label) \(event)")
                }
                lastEvents[direction, default: []].append(pager.events.last)
                assertShowsPage(pager, pager.pages, expected, direction, label)
                XCTAssertEqual(pager.containerView.contentSize.width, pageWidth * CGFloat(count), accuracy: 0.5, label)
                assertTabOrder(pager.buttonBarView, count: count, mirrored: direction == .rtl, label)
                assertIndicatorUnderCell(pager.buttonBarView, expected, label)
                let attached = pager.pages.indices.filter { pager.pages[$0].parent === pager }
                XCTAssertEqual(attached, [expected], "\(label) only the current child is attached")
            }
        }
        XCTAssertEqual(lastEvents[.rtl], lastEvents[.ltr])
    }

    func testRotationKeepsLogicalPage() {
        var events: [Direction: [IndicatorEvent]] = [:]
        for direction in Direction.allCases {
            let pager = ButtonBarPager(pages: shortTitles.map(PageChild.init), tabLayout: defaultTabLayout(direction))
            let host = Host(pager, direction)
            hosts.append(host)
            pager.moveToViewController(at: 1, animated: false)
            pager.resetEvents()

            let coordinator = FakeTransitionCoordinator()
            let landscape = CGSize(width: 800, height: 400)
            pager.viewWillTransition(to: landscape, with: coordinator)
            host.resize(to: landscape)
            coordinator.finish()
            pager.view.layoutIfNeeded()

            assertShowsPage(pager, pager.pages, 1, direction, width: 800, "\(direction.rawValue) landscape")
            XCTAssertEqual(pager.containerView.contentSize.width, 800 * 4, accuracy: 0.5)
            assertIndicatorUnderCell(pager.buttonBarView, 1, "\(direction.rawValue) landscape")

            pager.viewWillTransition(to: screenSize, with: coordinator)
            host.resize(to: screenSize)
            coordinator.finish()
            pager.view.layoutIfNeeded()
            assertShowsPage(pager, pager.pages, 1, direction, "\(direction.rawValue) portrait again")
            assertIndicatorUnderCell(pager.buttonBarView, 1, "\(direction.rawValue) portrait again")
            events[direction] = pager.events
        }
        XCTAssertEqual(events[.rtl], events[.ltr])
    }

    func testLayoutDirectionChangeAfterFirstLayout() {
        let pager = makeButtonBarPager(.ltr, tabLayout: .mirroring)
        pager.moveToViewController(at: 1, animated: false)
        assertShowsPage(pager, pager.pages, 1, .ltr, "before switch")

        hosts.last!.window.semanticContentAttribute = .forceRightToLeft
        forceRightToLeft(pager.view)
        pager.view.setNeedsLayout()
        pager.view.layoutIfNeeded()
        assertShowsPage(pager, pager.pages, 1, .rtl, "after switch to RTL")
        XCTAssertNil(pager.pages[0].parent, "child 0 detached after switch")
    }

    // MARK: LTR trace (diffed before/after the RTL change)

    private func ltrTrace(tabLayout: TabLayout) -> [String] {
        func fmt(_ rect: CGRect) -> String { "\(rect.origin.x),\(rect.origin.y),\(rect.width),\(rect.height)" }
        var lines: [String] = []
        for titles in [shortTitles, longTitles] {
            let pager = makeButtonBarPager(.ltr, titles: titles, tabLayout: tabLayout)
            let tag = titles == shortTitles ? "short" : "long"
            let cells = (0..<titles.count).map { fmt(cellFrame(pager.buttonBarView, $0)) }.joined(separator: "|")
            lines.append("\(tag) initial offset=\(pager.containerView.contentOffset.x) size=\(pager.containerView.contentSize.width) bar=\(fmt(pager.buttonBarView.selectedBar.frame)) strip=\(pager.buttonBarView.contentOffset.x) cells=\(cells) events=\(pager.events)")
            pager.resetEvents()
            for logical in swipeScript {
                pager.containerView.contentOffset = CGPoint(x: logical, y: 0)
                let frames = pager.pages.map { $0.parent == nil ? "-" : fmt($0.view.frame) }.joined(separator: "|")
                lines.append("\(tag) x=\(logical) index=\(pager.currentIndex) bar=\(fmt(pager.buttonBarView.selectedBar.frame)) strip=\(pager.buttonBarView.contentOffset.x) children=\(frames)")
            }
            lines.append("\(tag) events=\(pager.events)")
            for alignment in [SelectedBarAlignment.center, .left, .right, .progressive] {
                pager.buttonBarView.selectedBarAlignment = alignment
                for index in [2, 3, 1, 0] {
                    pager.moveToViewController(at: index, animated: false)
                    lines.append("\(tag) \(alignment) move=\(index) offset=\(pager.containerView.contentOffset.x) bar=\(fmt(pager.buttonBarView.selectedBar.frame)) strip=\(pager.buttonBarView.contentOffset.x)")
                }
            }
            pager.resetEvents()
            pager.moveToViewController(at: 3, animated: true)
            lines.append("\(tag) skip jump offset=\(pager.containerView.contentOffset.x) child0=\(fmt(pager.pages[0].view.frame))")
            finishContainerScroll(pager, at: 3, count: 4, .ltr)
            pager.pages = Array(titles.prefix(3)).map(PageChild.init)
            pager.reloadPagerTabStripView()
            pager.view.layoutIfNeeded()
            lines.append("\(tag) reload offset=\(pager.containerView.contentOffset.x) index=\(pager.currentIndex) bar=\(fmt(pager.buttonBarView.selectedBar.frame)) events=\(pager.events)")
        }
        return lines
    }

    func testPrintLTRTrace() {
        for line in ltrTrace(tabLayout: .plain) { print("LTRTRACE \(line)") }
    }

    /// If Zeus adopts a self-mirroring tab layout, LTR must not change.
    func testMirroringLayoutIsInertInLTR() {
        XCTAssertEqual(ltrTrace(tabLayout: .mirroring), ltrTrace(tabLayout: .plain))
    }
}
