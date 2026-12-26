import Testing

@testable import MantissaCore

@Suite("The order of a function's arguments")
struct ArgumentHintTests {
  private func type(_ keys: String, into editor: inout MathEditor) {
    for key in keys { editor.insert(String(key)) }
  }

  private func hint(after keys: String) -> ArgumentHint? {
    var editor = MathEditor()
    type(keys, into: &editor)
    return editor.argumentHint
  }

  @Test("The argument being typed is picked out")
  func current() {
    #expect(
      hint(after: "normalcdf(") == ArgumentHint(function: "normalcdf", parameters: letters("x", "μ", "σ"), current: 0))
    #expect(hint(after: "normalcdf(1,0,")?.current == 2)
    #expect(hint(after: "nCr(5,")?.current == 1)
    // Past the last argument nothing is picked out.
    #expect(hint(after: "nCr(5,2,")?.current == nil)
  }

  @Test("It follows the cursor, also into a structure and back out")
  func cursor() {
    var editor = MathEditor()
    type("binompdf(10,", into: &editor)
    editor.insertFraction()
    editor.insert("1")
    #expect(editor.argumentHint?.current == 1, "inside a fraction that is the second argument")
    editor.moveRight()
    editor.insert("2")
    editor.moveRight()
    editor.insert(",")
    #expect(editor.argumentHint?.current == 2)
    for _ in 0..<9 { editor.moveLeft() }
    #expect(editor.argumentHint?.current == 0)
    editor.moveLeft()
    #expect(editor.argumentHint == nil, "outside the function")
  }

  @Test("The innermost function that has one")
  func innermost() {
    #expect(hint(after: "nCr(sin(2")?.function == "nCr")
    #expect(hint(after: "nCr(mod(7,3")?.function == "mod")
    #expect(hint(after: "nCr(mod(7,3),")?.function == "nCr")
  }

  @Test("Functions of one argument have none")
  func none() {
    #expect(hint(after: "sin(2") == nil)
    #expect(hint(after: "mean(1,2,") == nil)
    #expect(hint(after: "2+3") == nil)
  }

  @Test("A second argument that is usually left out is named once a comma asks for it")
  func optional() {
    #expect(hint(after: "log(8") == nil)
    #expect(hint(after: "log(8,")?.parameters == [.letter("x"), .base])
    #expect(hint(after: "atan(1,")?.parameters == letters("y", "x"))
  }

  @Test("A table of two columns holds both variables")
  func tables() {
    var editor = MathEditor()
    type("linreg(", into: &editor)
    #expect(editor.argumentHint?.parameters == letters("x", "y"))
    editor.insertMatrix(rows: 3, columns: 2)
    editor.moveRight()
    #expect(editor.argumentHint?.parameters == [.table])
  }

  @Test("Every function that takes two or more arguments in an order has one, as long as the most it takes")
  func complete() {
    // Their arguments have no order, or are a list of data.
    let unordered: Set<FunctionName> = [
      .gcd, .lcm, .min, .max, .count, .total, .sumsq, .mean, .median, .mode, .range, .sort, .variance, .stdev, .varp,
      .stdevp, .iqr, .stats,
    ]
    for function in FunctionName.allCases where !function.isCalculus && !unordered.contains(function) {
      let most = function.arities.upperBound
      guard most > 1 else { continue }
      var editor = MathEditor()
      editor.insertFunction(function.rawValue)
      for _ in 1..<most { editor.insert(",") }
      let hint = editor.argumentHint
      let count = hint?.parameters.count
      // The regressions and their like take two vectors, or one table.
      #expect(count == most, "\(function.rawValue) takes \(most)")
      #expect(hint?.current == most - 1, "\(function.rawValue)")
    }
  }

  private func letters(_ names: String...) -> [ArgumentHint.Parameter] { names.map { .letter($0) } }
}
