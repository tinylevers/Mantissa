import MantissaCore
import XCTest

@testable import Mantissa

/// What a statistics report looks like on the screen: a caption and a value on each row, and the words for what cannot be done.
final class StatisticsDisplayTests: XCTestCase {
  private func solutions(_ text: String) -> SolutionsDisplay? {
    if case .solutions(let solutions) = AppModel.outcome(for: text, calculator: Calculator(), digits: 12) {
      return solutions
    }
    return nil
  }

  func testTheSummaryOfSomeDataHasACaptionAndAValueOnEachRow() throws {
    let report = try XCTUnwrap(solutions("stats(2,4,4,4,5,5,7,9)"))
    XCTAssertEqual(report.kind, .report)
    let rows = report.lines.map { ($0.caption ?? "", $0.exact.plainText) }
    XCTAssertEqual(rows.map(\.0).prefix(4), ["Count", "Mean", "Total", "Sum of squares"])
    XCTAssertEqual(rows[0].1, "8")
    XCTAssertEqual(rows[1].1, "5")
    // The deviations are roots; the decimal of the sample one is beneath it.
    let sample = try XCTUnwrap(report.lines.first { $0.caption == "Sample standard deviation" })
    XCTAssertEqual(sample.decimal?.plainText, "2.1380899353")
    let population = try XCTUnwrap(report.lines.first { $0.caption == "Population standard deviation" })
    XCTAssertEqual(population.exact.plainText, "2")
    XCTAssertNil(population.decimal)
    XCTAssertEqual(report.lines.last?.caption, "Mode")
  }

  func testTheFittedLineIsWrittenAsAnEquation() throws {
    let report = try XCTUnwrap(solutions("linreg([[1,2],[2,4],[3,5],[4,4],[5,5]])"))
    XCTAssertEqual(report.lines.first?.caption, "Line")
    XCTAssertEqual(report.lines.first?.exact.plainText, "y = 3x/5 + 11/5")
    let slope = try XCTUnwrap(report.lines.first { $0.caption == "Slope" })
    XCTAssertEqual(slope.exact.plainText, "3/5")
    XCTAssertEqual(slope.decimal?.plainText, "0.6")
    // The one-line summary for the history is the first three rows.
    XCTAssertEqual(report.summary.plainText.hasPrefix("Line = y = "), true)
  }

  /// A regression test of 1.2.1: with variables in italic, words that were a symbol to a letter were set as variables.
  func testTheWordsOfAnAnswerAreNotSetAsVariables() throws {
    let report = try XCTUnwrap(solutions("stats(2,4,4,4,5,5,7,9)"))
    XCTAssertTrue(report.summary.contains(.symbol("Count")))
    XCTAssertFalse(report.summary.contains(.symbol("C")))
    XCTAssertEqual(try XCTUnwrap(solutions("x+1=x")).summary, [.symbol("No"), .symbol(" "), .symbol("solution")])
  }

  /// What 1.2.0 wrote into the history: a symbol to a letter.
  func testTheWordsOfAnOlderHistoryAreJoinedToBeShown() {
    func letters(_ text: String) -> [MathNode] { text.map { .symbol(String($0)) } }
    XCTAssertEqual(
      SolutionsDisplay.joiningWords(letters("No solution")),
      [.symbol("No"), .symbol(" "), .symbol("solution")])
    XCTAssertEqual(SolutionsDisplay.joiningWords(letters("False")), [.symbol("False")])
    XCTAssertEqual(
      SolutionsDisplay.joiningWords(letters("Count = 8, Mean = 5")),
      [.symbol("Count")] + letters(" = 8, ") + [.symbol("Mean")] + letters(" = 5"))
    // The letters of a product, and of unknowns after a comma, stay the variables they are.
    for answer in ["2ab", "x=2, y=3", "abc+1"] {
      XCTAssertEqual(SolutionsDisplay.joiningWords(letters(answer)), letters(answer), answer)
    }
  }

  func testAPolynomialFitHasItsCoefficientsAndAHeading() throws {
    let report = try XCTUnwrap(solutions("polyreg([[0,3],[1,2],[2,3],[3,6]], 2)"))
    XCTAssertEqual(report.heading?.plainText, "y = a₂x^2 + a₁x + a₀")
    XCTAssertEqual(report.lines.map { $0.caption ?? "" }.prefix(4), ["Curve", "a₂", "a₁", "a₀"])
    XCTAssertEqual(report.lines[1].exact.plainText, "1")
    XCTAssertEqual(report.lines[2].exact.plainText, "−2")
  }

  func testAnExponentialFitIsDecimalsOnly() throws {
    let report = try XCTUnwrap(solutions("expreg([[0,2],[1,6],[2,18],[3,54]])"))
    XCTAssertEqual(report.heading?.plainText, "y = ab^x")
    let a = try XCTUnwrap(report.lines.first { $0.caption == "a" })
    XCTAssertEqual(a.exact.plainText, "≈2")
    XCTAssertNil(a.decimal)
    let b = try XCTUnwrap(report.lines.first { $0.caption == "b" })
    XCTAssertEqual(b.exact.plainText, "≈3")
  }

  func testAReportIsCopiedWholeAsLines() throws {
    let report = try XCTUnwrap(solutions("linreg([[1,2],[2,4],[3,5],[4,4],[5,5]])"))
    let lines = try XCTUnwrap(report.reportText).split(separator: "\n").map(String.init)
    XCTAssertEqual(lines[0], "Line = y = 3x/5 + 11/5")
    XCTAssertEqual(lines[1], "Slope = 3/5 ≈ 0.6")
    XCTAssertEqual(lines.last, "Count = 5")
    XCTAssertNil(solutions("x^2-4=0")?.reportText)
  }

  func testAColumnOfModesIsOneRow() throws {
    let report = try XCTUnwrap(solutions("stats(3,1,3,1,2)"))
    XCTAssertEqual(report.lines.last?.caption, "Mode")
    XCTAssertEqual(report.lines.last?.exact.plainText, "1, 3")
  }

  func testWhatCannotBeWorkedOutSaysSo() {
    XCTAssertEqual(AppModel.outcome(for: "stdev(5)", calculator: Calculator(), digits: 12), .failure(.needsMoreData))
    XCTAssertEqual(AppModel.outcome(for: "mode(1,2,3)", calculator: Calculator(), digits: 12), .failure(.noMode))
    XCTAssertEqual(
      AppModel.outcome(for: "slope([[1],[1]],[[1],[2]])", calculator: Calculator(), digits: 12), .failure(.noSpread))
    XCTAssertEqual(
      AppModel.outcome(for: "mean([[1],[2]],[[1],[2],[3]])", calculator: Calculator(), digits: 12),
      .failure(.sizesDoNotFit))
  }

  func testAReportOnALineOfAWorksheetIsShownRowByRow() throws {
    let report = try XCTUnwrap(solutions("D = [[1],[2],[6]]\nstats(D)"))
    XCTAssertEqual(report.lines.first?.caption, "Count")
    XCTAssertEqual(report.lines.first?.exact.plainText, "3")
  }
}
