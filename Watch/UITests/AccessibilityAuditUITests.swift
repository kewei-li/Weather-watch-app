import XCTest

/// H4 — automated accessibility gate for every key screen.
///
/// Each key screen is launched in isolation (one test method per screen so a
/// failure names exactly which screen regressed) via the DEBUG launch
/// arguments the app already honors in `RootView`/`DebugScreens.swift`, then
/// `performAccessibilityAudit()` is run against the settled UI. The audit
/// throwing — e.g. an unlabeled control, a contrast failure, a clipped element,
/// a too-small hit target — is surfaced as a test failure, which turns CI red.
/// That red is the intended gate: these screens must pass Apple's built-in
/// accessibility audit on every run.
///
/// Runs against the Debug build so `-skipOnboarding`, `-debugScreenAlerts`, and
/// `-debugScreenMap` resolve to real screens.
final class AccessibilityAuditUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        // A launch/settle failure should stop the method immediately rather
        // than run the audit against a blank or half-built screen.
        continueAfterFailure = false
    }

    // MARK: - Screens

    /// Main overview (F1): `-skipOnboarding` seeds sample data and shows the
    /// live `ContentView`. San Francisco is the first seeded location
    /// (sortOrder 0) and, with no prior `lastViewedLocationId`, the one shown.
    func testOverviewAccessibilityAudit() throws {
        let app = launch(["-skipOnboarding"])
        try settle(
            app,
            until: app.staticTexts["San Francisco"],
            describing: "overview"
        )
        try audit(app)
    }

    /// Alert center (F3): `-debugScreenAlerts` shows `AlertCenterView` seeded
    /// with the mock CAP sample alerts. Each row collapses its children into a
    /// single combined accessibility label, so we wait on the row element whose
    /// label contains the (time-independent) "Flood Watch" event name.
    func testAlertsAccessibilityAudit() throws {
        let app = launch(["-debugScreenAlerts"])
        try settle(
            app,
            until: elementContaining(app, "Flood Watch"),
            describing: "alert center"
        )
        try audit(app)
    }

    /// Weather map preview (F6a): `-debugScreenMap` shows `MapPreviewPage` for a
    /// sample location. The "Map" title is always rendered once the page lays
    /// out.
    func testMapAccessibilityAudit() throws {
        let app = launch(["-debugScreenMap"])
        try settle(
            app,
            until: app.staticTexts["Map"],
            describing: "map preview"
        )
        try audit(app)
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// Any element (regardless of type) whose accessibility label contains the
    /// given substring. Used for rows that expose a single combined label.
    private func elementContaining(_ app: XCUIApplication, _ substring: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS[c] %@", substring)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// Waits for the screen to present real content before auditing so the
    /// audit never runs against a loading spinner or a blank frame.
    private func settle(
        _ app: XCUIApplication,
        until element: XCUIElement,
        describing screen: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertTrue(
            element.waitForExistence(timeout: 15),
            "\(screen) did not present expected content before the accessibility audit",
            file: file,
            line: line
        )
    }

    /// Runs Apple's built-in accessibility audit. `performAccessibilityAudit()`
    /// exists on watchOS 10+; the deployment target is watchOS 26, so the
    /// `#available` check is always satisfied here but is kept for correctness.
    private func audit(_ app: XCUIApplication) throws {
        if #available(watchOS 10, *) {
            // Full default audit (contrast, clipped/truncated text, element
            // descriptions, traits, …) is enforced as a hard gate. The ONE
            // narrow exception is the system vertical-page indicator: see
            // shouldIgnore(_:).
            try app.performAccessibilityAudit { @Sendable issue in
                Self.shouldIgnore(issue)
            }
        } else {
            throw XCTSkip("performAccessibilityAudit requires watchOS 10 or later")
        }
    }

    /// Returns true to suppress an audit issue (not a failure), false to let it
    /// fail the test.
    ///
    /// The only suppressed case is the platform's own vertical-page indicator
    /// (`PUICMaterialPageIndicatorView`), which the audit's hit-region check
    /// flags at ~6 pt wide. It is a *system* control the app cannot resize, and
    /// paging is driven by swipe/Digital Crown over the whole screen — the 6 pt
    /// dots are never the tap target. The product's committed target-size
    /// conformance is WCAG 2.5.8 (≥ 24×24 pt) for *self-drawn* controls, which
    /// is verified by design review; this heuristic (~44 pt) exceeds that and
    /// only trips on a non-interactive system indicator. Every other hit-region
    /// issue — i.e. on an app-drawn control — still fails the gate.
    @available(watchOS 10, *)
    private static func shouldIgnore(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard issue.auditType == .hitRegion else { return false }
        let detail = issue.detailedDescription ?? ""
        return detail.contains("PageIndicator")
    }
}
