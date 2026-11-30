import Testing

@testable import MantissaCore

/// The kind of a problem, against a table written by hand from the rules in `ProblemKind`'s documentation: each row is a text and the
/// kind it must have. The mixed rows pin the order in which the rules apply.
@Suite("Problem kinds")
struct ProblemKindTests {
  struct Row: Sendable, CustomTestStringConvertible {
    var text: String
    var kind: ProblemKind
    var testDescription: String { "\(text) → \(kind.rawValue)" }
  }

  static let rows: [Row] = [
    // Arithmetic: numbers only, the four operations, powers and roots, constants, factorials, percentages, and the rounding functions.
    Row(text: "2+3", kind: .arithmetic),
    Row(text: "7/12-1/4", kind: .arithmetic),
    Row(text: "2^10", kind: .arithmetic),
    Row(text: "(1+2)*(3-4)/5", kind: .arithmetic),
    Row(text: "sqrt(2)", kind: .arithmetic),
    Row(text: "root(3, 27)", kind: .arithmetic),
    Row(text: "cbrt(8)+1", kind: .arithmetic),
    Row(text: "pi*2", kind: .arithmetic),
    Row(text: "e", kind: .arithmetic),
    Row(text: "5!", kind: .arithmetic),
    Row(text: "20%", kind: .arithmetic),
    Row(text: "30°", kind: .arithmetic),
    Row(text: "abs(-3)", kind: .arithmetic),
    Row(text: "floor(2.7)+ceil(1.2)", kind: .arithmetic),
    Row(text: "round(3.14159)", kind: .arithmetic),
    Row(text: "min(4, 2, 9)", kind: .arithmetic),
    Row(text: "max(4, 2, 9)", kind: .arithmetic),
    Row(text: "sign(-5)", kind: .arithmetic),
    Row(text: "1.5e3", kind: .arithmetic),

    // Algebra: an equation, an inequality or a system, or an expression with a letter in it.
    Row(text: "x^2-5x+6=0", kind: .algebra),
    Row(text: "2x+1=7", kind: .algebra),
    Row(text: "x>1", kind: .algebra),
    Row(text: "1<x<=5", kind: .algebra),
    Row(text: "x+y=3\nx-y=1", kind: .algebra),
    Row(text: "x^2-4", kind: .algebra),
    Row(text: "(x+1)^2", kind: .algebra),
    Row(text: "a*b+a*c", kind: .algebra),
    Row(text: "3=3", kind: .algebra),
    Row(text: "sin(x)", kind: .algebra),
    Row(text: "e^x", kind: .algebra),
    Row(text: "sin(x)=1/2", kind: .algebra),

    // Functions: transcendental functions and complex numbers of numbers.
    Row(text: "sin(30°)", kind: .functions),
    Row(text: "cos(pi/3)", kind: .functions),
    Row(text: "tan(1)", kind: .functions),
    Row(text: "asin(1/2)", kind: .functions),
    Row(text: "sinh(1)", kind: .functions),
    Row(text: "acosh(2)", kind: .functions),
    Row(text: "cot(1)+sec(2)", kind: .functions),
    Row(text: "ln(10)", kind: .functions),
    Row(text: "log(100)", kind: .functions),
    Row(text: "exp(2)", kind: .functions),
    Row(text: "i^2", kind: .functions),
    Row(text: "(1+2i)*(3-i)", kind: .functions),
    Row(text: "re(3+4i)", kind: .functions),
    Row(text: "conj(1+i)", kind: .functions),
    Row(text: "arg(1+i)", kind: .functions),
    Row(text: "sqrt(-4)+i", kind: .functions),

    // Calculus.
    Row(text: "diff(x^2, x)", kind: .calculus),
    Row(text: "int(x^2, x)", kind: .calculus),
    Row(text: "int(sin(x), x, 0, pi)", kind: .calculus),
    Row(text: "lim(sin(x)/x, x, 0)", kind: .calculus),
    Row(text: "sum(k, k, 1, 10)", kind: .calculus),
    Row(text: "diff(ln(x), x) + 1", kind: .calculus),

    // Matrices: a matrix or a vector, or a function that makes or takes one, also in a worksheet.
    Row(text: "[[1,2],[3,4]]", kind: .matrices),
    Row(text: "[[1,2],[3,4]]^(-1)", kind: .matrices),
    Row(text: "det([[1,2],[3,4]])", kind: .matrices),
    Row(text: "transpose([[1,2,3]])", kind: .matrices),
    Row(text: "rank([[1,2],[2,4]])", kind: .matrices),
    Row(text: "dot([[1],[2]], [[3],[4]])", kind: .matrices),
    Row(text: "identity(3)", kind: .matrices),
    Row(text: "eigvals([[2,0],[0,3]])", kind: .matrices),
    Row(text: "A = [[1,2],[3,4]]\nA^2", kind: .matrices),

    // Statistics: data, regressions, distributions, and the special functions they are written with.
    Row(text: "mean(1,2,3,4)", kind: .statistics),
    Row(text: "median(5,1,3)", kind: .statistics),
    Row(text: "stdev(2,4,4,4,5,5,7,9)", kind: .statistics),
    Row(text: "stats(2,4,4,4,5,5,7,9)", kind: .statistics),
    Row(text: "linreg([[1,2],[2,4],[3,5]])", kind: .statistics),
    Row(text: "corr([[1,2],[2,4],[3,5]])", kind: .statistics),
    Row(text: "binompdf(10, 0.5, 3)", kind: .statistics),
    Row(text: "normalcdf(1.96)", kind: .statistics),
    Row(text: "tinv(0.975, 10)", kind: .statistics),
    Row(text: "erf(1)", kind: .statistics),
    Row(text: "gamma(5)", kind: .statistics),
    Row(text: "betainc(0.5, 2, 3)", kind: .statistics),

    // Number theory.
    Row(text: "gcd(12, 18)", kind: .numberTheory),
    Row(text: "lcm(4, 6)", kind: .numberTheory),
    Row(text: "mod(17, 5)", kind: .numberTheory),
    Row(text: "nCr(5, 2)", kind: .numberTheory),
    Row(text: "nPr(5, 2)", kind: .numberTheory),
    Row(text: "gcd(12, 18) + 5!", kind: .numberTheory),

    // The order of the rules.
    Row(text: "mean([[1,2],[3,4]])", kind: .statistics),  // statistics before matrices
    Row(text: "int(det([[x]]), x)", kind: .calculus),  // calculus before matrices
    Row(text: "diff(sin(x), x)", kind: .calculus),  // calculus before algebra and functions
    Row(text: "gcd(x, 4)", kind: .numberTheory),  // number theory before algebra
    Row(text: "mod(x, 3) = 1", kind: .numberTheory),
    Row(text: "det([[sin(1)]])", kind: .matrices),  // matrices before functions
    Row(text: "x + sin(1)", kind: .algebra),  // algebra before functions
    Row(text: "sin(1) + 2", kind: .functions),  // functions before arithmetic
    Row(text: "normalcdf(sin(1))", kind: .statistics),
  ]

  @Test("A problem has the kind its marks give", arguments: rows)
  func kind(of row: Row) {
    #expect(ProblemKind(classifying: row.text) == row.kind, "\(row.text)")
  }

  @Test("Text that cannot be read has no kind")
  func unreadableTextHasNoKind() {
    for text in ["", "2+", "((", "sin(", "x=", "3 3 +"] {
      #expect(ProblemKind(classifying: text) == nil, "\(text)")
    }
  }

  @Test("The kind does not depend on spaces or on the line breaks of a system")
  func spacesDoNotMatter() {
    #expect(ProblemKind(classifying: " x ^ 2 - 5 x + 6 = 0 ") == .algebra)
    #expect(ProblemKind(classifying: "x + y = 3 ; x - y = 1") == .algebra)
  }

  @Test("Every kind is used by the table")
  func theTableCoversEveryKind() {
    #expect(Set(Self.rows.map(\.kind)) == Set(ProblemKind.allCases))
  }

  @Test("A kind is stored as its name")
  func rawValuesAreTheNamesTheStorageUses() {
    #expect(
      ProblemKind.allCases.map(\.rawValue) == [
        "arithmetic", "algebra", "functions", "calculus", "matrices", "statistics", "numberTheory",
      ])
  }
}
