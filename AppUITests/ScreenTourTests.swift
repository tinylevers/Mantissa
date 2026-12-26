import XCTest

/// Walks the main screens and saves a picture of each one, with the accessibility tree the system builds for it, so that the
/// larger-text, dark-appearance and contrast checks can be done by looking and measuring.
///
/// It does nothing unless `MANTISSA_TOUR_DIR` names a folder. Run it with the folder and, if wanted, a text size and an
/// appearance (the variables reach the tests when they are passed to `xcodebuild` with the prefix `TEST_RUNNER_`):
///
///     TEST_RUNNER_MANTISSA_TOUR_DIR=/path TEST_RUNNER_MANTISSA_TOUR_SIZE=UICTContentSizeCategoryAccessibilityXXXL \
///     TEST_RUNNER_MANTISSA_TOUR_STYLE=Dark xcodebuild test -scheme MantissaUITests -only-testing:MantissaUITests/ScreenTourTests …
///
/// A debug build takes `-MantissaInput` on the launch line, which types a formula, so each state can be reached without tapping
/// keys.
final class ScreenTourTests: XCTestCase {
  private var directory: URL?

  override func setUpWithError() throws {
    continueAfterFailure = true
    let environment = ProcessInfo.processInfo.environment
    guard let path = environment["MANTISSA_TOUR_DIR"], !path.isEmpty else {
      throw XCTSkip("MANTISSA_TOUR_DIR is not set")
    }
    directory = URL(fileURLWithPath: path, isDirectory: true)
    try FileManager.default.createDirectory(at: directory!, withIntermediateDirectories: true)
  }

  private func launch(_ input: String? = nil, keyboardMode: String = "standard") -> XCUIApplication {
    let environment = ProcessInfo.processInfo.environment
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    if let size = environment["MANTISSA_TOUR_SIZE"], !size.isEmpty {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
    }
    if let style = environment["MANTISSA_TOUR_STYLE"], !style.isEmpty {
      app.launchArguments += ["-AppleInterfaceStyle", style]
    }
    if let input { app.launchArguments += ["-MantissaInput", input] }
    app.launchArguments += ["-keyboardMode", keyboardMode]
    app.launch()
    return app
  }

  /// Saves the picture and the tree of the screen as `<name>.png` and `<name>.tree.txt`.
  private func record(_ app: XCUIApplication, _ name: String) throws {
    Thread.sleep(forTimeInterval: 1.0)
    let directory = try XCTUnwrap(directory)
    try XCUIScreen.main.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    try app.debugDescription.write(
      to: directory.appendingPathComponent("\(name).tree.txt"), atomically: true, encoding: .utf8)
  }

  func testTheAnswerScreens() throws {
    try record(launch(), "01-empty")
    try record(launch("sqrt(2)+1/3"), "02-answer")
    try record(launch("x^2-5x+6=0"), "03-equation")
    try record(launch("x+y=3\nx-y=1"), "04-system")
    try record(launch("int(x^2,x)"), "05-integral")
    try record(launch("[[1,2],[3,4]]^(-1)"), "06-matrix")
    try record(launch("stats(2,4,4,4,5,5,7,9)"), "07-statistics")
    try record(launch("linreg([[1,2],[2,4],[3,5],[4,4],[5,5]])"), "08-regression")
    try record(launch("sin(x)"), "09-graph")
  }

  func testTheKeyboardPages() throws {
    let app = launch("x^2")
    try record(app, "10-keys-basic")
    for page in ["Functions", "Trig", "Calculus"] {
      app.buttons[page].tap()
      try record(app, "11-keys-\(page.lowercased())")
    }
    let matrix = launch(keyboardMode: "matrix")
    matrix.buttons["Matrix"].tap()
    try record(matrix, "12-keys-matrix")
    let statistics = launch(keyboardMode: "statistics")
    statistics.buttons["Statistics"].tap()
    try record(statistics, "13-keys-statistics")
    statistics.buttons["Probability"].tap()
    try record(statistics, "14-keys-probability")
  }

  func testHistoryAndSettings() throws {
    let app = launch("x^2-5x+6=0")
    app.buttons["History"].tap()
    XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
    try record(app, "15-history")

    let settings = launch()
    settings.buttons["Settings"].tap()
    XCTAssertTrue(settings.navigationBars["Settings"].waitForExistence(timeout: 5))
    try record(settings, "16-settings")
    settings.swipeUp()
    try record(settings, "17-settings-about")
    // At the largest text sizes the row is further down.
    var swipes = 0
    while !settings.buttons["License"].isHittable && swipes < 6 {
      settings.swipeUp()
      swipes += 1
    }
    settings.buttons["License"].tap()
    XCTAssertTrue(settings.navigationBars["License"].waitForExistence(timeout: 5))
    try record(settings, "18-license")
    settings.swipeUp()
    try record(settings, "19-license-links")
    settings.buttons["Full text of the license"].tap()
    XCTAssertTrue(settings.navigationBars["GNU General Public License"].waitForExistence(timeout: 5))
    try record(settings, "20-license-text")
  }

  /// The history with problems of several kinds in it: the filters, the search, a problem's Edit screen, the menu and the lists.
  func testTheOrganisedHistory() throws {
    // Each problem is recorded once its answer has stood for a moment, so each gets a launch of its own.
    for problem in ["2+3", "x^2-5x+6=0", "sin(30°)", "int(x^2,x)", "mean(1,2,3,4)", "gcd(12,18)", "sin(x)"] {
      let seed = launch(problem)
      Thread.sleep(forTimeInterval: 2.5)
      seed.terminate()
    }
    let app = launch()
    app.buttons["History"].tap()
    XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
    try record(app, "21-history")

    app.buttons["Kind"].tap()
    try record(app, "22-history-kinds")
    let statistics = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Statistics'")).firstMatch
    if statistics.waitForExistence(timeout: 3) { statistics.tap() }
    try record(app, "23-history-by-kind")
    app.buttons["Kind"].tap()
    let all = app.buttons["All kinds"].firstMatch
    if all.waitForExistence(timeout: 3) { all.tap() }

    let search = app.textFields["Search the history"]
    if search.waitForExistence(timeout: 3) {
      search.tap()
      search.typeText("x^2")
    }
    try record(app, "24-history-search")
    if app.buttons["Clear the search"].exists { app.buttons["Clear the search"].tap() }
    // The search key puts the keyboard away.
    if app.keyboards.buttons["Search"].exists { app.keyboards.buttons["Search"].tap() }

    // The Edit screen of the first problem, with a note and a new list.
    // The first row that is a problem (the cell above it is the day's heading).
    let firstRow = app.cells.containing(.button, identifier: "star").firstMatch
    // A long press opens the menu of the row, which has "Edit" in it (a swipe shows the same action).
    firstRow.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 1.2)
    if app.buttons["Edit"].waitForExistence(timeout: 3) { app.buttons["Edit"].tap() }
    XCTAssertTrue(app.navigationBars["Problem"].waitForExistence(timeout: 5))
    let note = app.textFields["Note"]
    if note.exists {
      note.tap()
      note.typeText("check the sample size")
    }
    try record(app, "25-history-edit")
    app.navigationBars["Problem"].buttons["Done"].tap()
    try record(app, "26-history-with-a-note")

    app.buttons["More"].tap()
    try record(app, "27-history-menu")
    let folders = app.buttons["Folders…"]
    if folders.waitForExistence(timeout: 3) { folders.tap() }
    try record(app, "28-history-folders")
  }
}
