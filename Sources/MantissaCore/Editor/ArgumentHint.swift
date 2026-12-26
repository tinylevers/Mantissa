/// What the arguments of a function are, for the one the cursor is in: `normalcdf(x, μ, σ)`. Only functions whose arguments
/// have an order to remember have one (`docs/statistics.md`, `Builder`).
public struct ArgumentHint: Equatable, Sendable {
  public enum Parameter: Equatable, Sendable {
    /// Written the same in every language.
    case letter(String)
    /// Said in words, which the app translates.
    case data, table, degree, base
  }

  /// The function's name as it stands in the formula.
  public var function: String
  public var parameters: [Parameter]
  /// Which parameter the cursor is at; `nil` past the last one.
  public var current: Int?
}

extension MathEditor {
  /// For the innermost function around the cursor that has one.
  public var argumentHint: ArgumentHint? {
    for depth in cursor.path.indices.reversed() {
      let step = cursor.path[depth]
      let outer = Self.sequence(in: lines[cursor.line], path: cursor.path[..<depth])
      guard case .function(let name, let argument) = outer[step.index],
        let function = FunctionName(rawValue: name) ?? FunctionName.aliases[name]
      else { continue }
      // Where the cursor is in this argument: its own offset, or the structure of the argument that it is inside.
      let position = depth + 1 < cursor.path.count ? cursor.path[depth + 1].index : cursor.offset
      let parts = Self.arguments(of: argument)
      guard let parameters = Self.parameters(of: function, arguments: parts) else { continue }
      let index = Self.arguments(of: Array(argument[..<position])).count - 1
      return ArgumentHint(function: name, parameters: parameters, current: index < parameters.count ? index : nil)
    }
    return nil
  }

  /// The argument cut at its commas; a comma inside brackets typed one by one belongs to what is in them.
  private static func arguments(of nodes: [MathNode]) -> [[MathNode]] {
    var parts: [[MathNode]] = [[]]
    var open = 0
    for node in nodes {
      if case .symbol("(") = node { open += 1 }
      if case .symbol(")") = node { open -= 1 }
      if case .symbol(",") = node, open <= 0 {
        parts.append([])
      } else {
        parts[parts.count - 1].append(node)
      }
    }
    return parts
  }

  private static func parameters(of function: FunctionName, arguments: [[MathNode]]) -> [ArgumentHint.Parameter]? {
    func letters(_ names: String...) -> [ArgumentHint.Parameter] { names.map { .letter($0) } }
    // A table of two columns holds both variables.
    var isTable = false
    if arguments[0].count == 1, case .matrix(_, let columns, _) = arguments[0][0] { isTable = columns == 2 }

    switch function {
    case .binompdf, .binomcdf: return letters("n", "p", "k")
    case .binominv: return letters("n", "p", "q")
    case .poissonpdf, .poissoncdf: return letters("λ", "k")
    case .poissoninv: return letters("λ", "q")
    case .geompdf, .geomcdf: return letters("p", "k")
    case .geominv: return letters("p", "q")
    case .hyperpdf, .hypercdf: return letters("N", "K", "n", "k")
    case .uniformpdf, .uniformcdf: return letters("x", "a", "b")
    case .uniforminv: return letters("p", "a", "b")
    case .exponentialpdf, .exponentialcdf: return letters("x", "λ")
    case .exponentialinv: return letters("p", "λ")
    case .normalpdf, .normalcdf: return letters("x", "μ", "σ")
    case .normalinv: return letters("p", "μ", "σ")
    case .tpdf, .tcdf: return letters("x", "ν")
    case .tinv: return letters("p", "ν")
    case .chisqpdf, .chisqcdf: return letters("x", "k")
    case .chisqinv: return letters("p", "k")
    case .fpdf, .fcdf: return letters("x", "d₁", "d₂")
    case .finv: return letters("p", "d₁", "d₂")
    case .nCr, .nPr: return letters("n", "r")
    case .mod, .beta: return letters("a", "b")
    case .root: return letters("x", "n")
    case .gammainc: return letters("a", "x")
    case .gammaincinv: return letters("a", "p")
    case .betainc: return letters("x", "a", "b")
    case .betaincinv: return letters("p", "a", "b")
    case .dot, .cross: return letters("u", "v")
    case .quartile: return [.data, .letter("k")]
    case .percentile: return [.data, .letter("p")]
    case .cov, .covp, .corr, .slope, .intercept, .linreg, .expreg, .powreg, .logreg:
      return isTable ? [.table] : letters("x", "y")
    case .polyreg: return isTable ? [.table, .degree] : letters("x", "y") + [.degree]
    // These are mostly given one argument; the second one is named once a comma asks for it.
    case .log: return arguments.count > 1 ? [.letter("x"), .base] : nil
    case .atan: return arguments.count > 1 ? letters("y", "x") : nil
    default: return nil
    }
  }
}
