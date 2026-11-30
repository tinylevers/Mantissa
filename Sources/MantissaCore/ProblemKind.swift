/// What kind of calculation a problem is, so that the history can be sorted and filtered by it.
///
/// The kind is read from how the text parses (which functions it uses, whether it has a letter or a matrix in it, whether it is an
/// equation), never from looking for words in it, and it does not depend on the answer. When a problem has the marks of several
/// kinds, the first of these wins:
///
/// 1. `statistics`: a statistic of data, a regression, a probability distribution, or one of the special functions they are
///    written with (`erf`, `gamma`, `betainc`, …).
/// 2. `calculus`: `diff`, `int`, `lim`, `sum`.
/// 3. `matrices`: a matrix or a vector written out, or a function that makes or takes one (`det`, `inverse`, `eigvals`, …), also in
///    a worksheet of lines.
/// 4. `numberTheory`: `gcd`, `lcm`, `mod`, `nCr`, `nPr`.
/// 5. `algebra`: an equation, an inequality or a system, or an expression with a letter in it.
/// 6. `functions`: a trigonometric, hyperbolic, exponential or logarithmic function, or a complex number (`i`, `re`, `im`, `conj`,
///    `arg`) of numbers.
/// 7. `arithmetic`: everything else: the four operations, powers and roots, constants, factorials, percentages, `abs`, `floor`,
///    `round`, `min`, `max`, `sign`.
public enum ProblemKind: String, CaseIterable, Sendable, Codable {
  case arithmetic
  case algebra
  case functions
  case calculus
  case matrices
  case statistics
  case numberTheory

  /// The kind of `text`, or `nil` if it cannot be read.
  public init?(classifying text: String) {
    guard let statement = try? Parser.parse(text) else { return nil }
    var marks = Marks()
    marks.visit(statement)
    self = marks.kind(of: statement)
  }
}

/// What a statement is made of, as far as its kind goes.
private struct Marks {
  var functions: Set<FunctionName> = []
  var hasLetter = false
  var hasImaginaryUnit = false

  mutating func visit(_ statement: Statement) {
    switch statement {
    case .expression(let syntax): visit(syntax)
    case .relation(let chain):
      visit(chain.first)
      for link in chain.links { visit(link.operand) }
    case .system(let parts): for part in parts { visit(part) }
    }
  }

  mutating func visit(_ syntax: Syntax) {
    switch syntax {
    case .number, .infinity: break
    case .symbol: hasLetter = true
    case .constant(let constant): if constant == .i { hasImaginaryUnit = true }
    case .negate(let operand), .postfix(_, let operand): visit(operand)
    case .binary(_, let left, let right):
      visit(left)
      visit(right)
    case .call(let function, let arguments):
      functions.insert(function)
      for argument in arguments { visit(argument) }
    case .radical(let index, let radicand):
      if let index { visit(index) }
      visit(radicand)
    case .matrix(let rows): for row in rows { for cell in row { visit(cell) } }
    }
  }

  func kind(of statement: Statement) -> ProblemKind {
    if functions.contains(where: { $0.isStatisticsFunction || $0.isDistribution || Self.special.contains($0) }) {
      return .statistics
    }
    if functions.contains(where: \.isCalculus) { return .calculus }
    if statement.involvesMatrix { return .matrices }
    if !functions.isDisjoint(with: Self.numberTheory) { return .numberTheory }
    if hasLetter || statement.isEquationOrSystem { return .algebra }
    if hasImaginaryUnit || !functions.isDisjoint(with: Self.transcendental) { return .functions }
    return .arithmetic
  }

  /// The special functions the distributions are written with, which are also functions of their own.
  private static let special: Set<FunctionName> = [
    .erf, .erfc, .probit, .gamma, .beta, .gammainc, .gammaincinv, .betainc, .betaincinv,
  ]

  private static let numberTheory: Set<FunctionName> = [.gcd, .lcm, .mod, .nCr, .nPr]

  /// Trigonometric, hyperbolic, exponential and logarithmic functions, and the functions of a complex number.
  private static let transcendental: Set<FunctionName> = [
    .sin, .cos, .tan, .asin, .acos, .atan, .cot, .sec, .csc, .acot, .asec, .acsc,
    .sinh, .cosh, .tanh, .asinh, .acosh, .atanh, .coth, .sech, .csch, .acoth, .asech, .acsch,
    .ln, .log, .exp, .re, .im, .conj, .arg,
  ]
}

extension Statement {
  fileprivate var isEquationOrSystem: Bool {
    switch self {
    case .expression: return false
    case .relation, .system: return true
    }
  }
}
