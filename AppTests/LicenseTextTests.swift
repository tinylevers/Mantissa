import XCTest

@testable import Mantissa

/// The licence text that ships in the app is the licence, word for word: the screen only changes how its lines break.
@MainActor
final class LicenseTextTests: XCTestCase {
  private func words(_ text: String) -> [String] {
    text.split(whereSeparator: \.isWhitespace).map(String.init)
  }

  private func bundledText() throws -> String {
    try XCTUnwrap(LicenseText.load(from: Bundle(for: AppModel.self)), "GPL-3.0.txt is not in the app's bundle")
  }

  func testTheBundledTextIsTheGNUGeneralPublicLicenseVersion3() throws {
    let text = try bundledText()
    XCTAssertTrue(text.contains("GNU GENERAL PUBLIC LICENSE"))
    XCTAssertTrue(text.contains("Version 3, 29 June 2007"))
    XCTAssertTrue(text.contains("TERMS AND CONDITIONS"))
    XCTAssertTrue(text.contains("END OF TERMS AND CONDITIONS"))
    XCTAssertTrue(text.contains("<https://www.gnu.org/licenses/why-not-lgpl.html>."))
  }

  func testTheScreenShowsEveryWordInTheSameOrder() throws {
    let text = try bundledText()
    let shown = LicenseText.paragraphs(from: text).joined(separator: " ")
    XCTAssertEqual(words(shown), words(text))
  }

  func testTheTextIsSplitIntoParagraphsAndListItems() throws {
    let paragraphs = LicenseText.paragraphs(from: try bundledText())
    XCTAssertGreaterThan(paragraphs.count, 100)
    XCTAssertTrue(paragraphs.allSatisfy { !$0.isEmpty && !$0.hasPrefix(" ") && !$0.hasSuffix(" ") })
    XCTAssertTrue(paragraphs[0].hasPrefix("GNU GENERAL PUBLIC LICENSE"))
    // The items of a list stand on their own: "a) Convey the object code …" does not run into "b) Convey …".
    XCTAssertTrue(paragraphs.contains { $0.hasPrefix("a) Convey the object code") })
    XCTAssertTrue(paragraphs.contains { $0.hasPrefix("b) Convey the object code") })
    XCTAssertFalse(paragraphs.contains { $0.contains(" b) Convey the object code") })
  }

  func testBlankLinesAndListItemsStartParagraphs() {
    let text = "First line\nsecond line\n\n   Third paragraph\n    a) item one\n    b) item two\nrest of two\n"
    XCTAssertEqual(
      LicenseText.paragraphs(from: text),
      ["First line second line", "Third paragraph", "a) item one", "b) item two rest of two"])
  }
}
