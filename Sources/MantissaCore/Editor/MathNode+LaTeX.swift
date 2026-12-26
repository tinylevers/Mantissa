// A formula as LaTeX, for pasting into a report: `\frac{\sqrt{6}-\sqrt{2}}{4}`, `x=2,\ x=3`.
//
// The output is the body of a maths environment, without the delimiters. It needs `amsmath` only for matrices,
// `\operatorname` and `\text`.

extension Array where Element == MathNode {
  public var latex: String {
    var writer = LaTeXWriter()
    for node in self { writer.append(node) }
    return writer.text
  }
}

private struct LaTeXWriter {
  private(set) var text = ""

  private var endsRaised = false

  /// Adds a piece, with the space a command word needs before a letter (`\pi x`, not `\pix`).
  private mutating func add(_ piece: String) {
    if let first = piece.first, first.isASCII, first.isLetter, endsWithCommandWord { text += " " }
    text += piece
    endsRaised = false
  }

  /// Adds an exponent, which needs something to sit on when there is nothing before it or it follows another one.
  private mutating func raise(_ content: String) {
    if text.isEmpty || endsRaised { text += "{}" }
    add("^{\(content)}")
    endsRaised = true
  }

  private var endsWithCommandWord: Bool {
    let letters = text.reversed().prefix { $0.isASCII && $0.isLetter }
    return !letters.isEmpty && text.dropLast(letters.count).last == "\\"
  }

  mutating func append(_ node: MathNode) {
    switch node {
    case .symbol(let symbol):
      if let content = Self.raised[symbol] { raise(content) } else { add(Self.symbol(symbol)) }
    case .fraction(let numerator, let denominator):
      add("\\frac{\(numerator.latex)}{\(denominator.latex)}")
    case .radical(let index, let radicand):
      let degree = index.map { "[\($0.latex)]" } ?? ""
      add("\\sqrt\(degree){\(radicand.latex)}")
    case .superscript(let content):
      raise(content.latex)
    case .group(let content):
      add("\\left(\(content.latex)\\right)")
    case .absolute(let content):
      add("\\left|\(content.latex)\\right|")
    case .function(let name, let argument):
      add(Self.function(name, argument))
    case .logarithm(let base, let argument):
      add("\\log_{\(base.latex)}\\left(\(argument.latex)\\right)")
    case .calculus(let kind, let slots):
      add(Self.calculus(kind, slots.map(\.latex)))
    case .matrix(let rows, let columns, let cells):
      let lines = (0..<rows).map { row in
        (0..<columns).map { cells[row * columns + $0].latex }.joined(separator: " & ")
      }
      add("\\begin{bmatrix}\(lines.joined(separator: " \\\\ "))\\end{bmatrix}")
    }
  }

  /// Signs that are exponents of their own: the degree sign and the ones of a one-sided limit or a unit.
  private static let raised: [String: String] = [
    "°": "\\circ", "⁺": "+", "⁻": "-", "¹": "1", "²": "2", "³": "3",
  ]

  private static let named: [String: String] = [
    "−": "-", "×": "\\times ", "÷": "\\div ", "≠": "\\neq ", "≤": "\\le ", "≥": "\\ge ", "≈": "\\approx ",
    "∞": "\\infty",
    "∪": "\\cup ", "%": "\\%", "°": "^{\\circ}", "{": "\\{", "}": "\\}", "⁺": "^{+}", "⁻": "^{-}", "¹": "^{1}",
    "²": "^{2}",
    "³": "^{3}", "π": "\\pi", "α": "\\alpha", "β": "\\beta", "γ": "\\gamma", "δ": "\\delta", "ε": "\\varepsilon",
    "ζ": "\\zeta", "η": "\\eta", "θ": "\\theta", "ι": "\\iota", "κ": "\\kappa", "λ": "\\lambda", "μ": "\\mu",
    "ν": "\\nu",
    "ξ": "\\xi", "ο": "o", "ρ": "\\rho", "σ": "\\sigma", "τ": "\\tau", "υ": "\\upsilon", "φ": "\\varphi", "χ": "\\chi",
    "ψ": "\\psi", "ω": "\\omega", "Γ": "\\Gamma", "Δ": "\\Delta", "Θ": "\\Theta", "Λ": "\\Lambda", "Ξ": "\\Xi",
    "Π": "\\Pi", "Σ": "\\Sigma", "Φ": "\\Phi", "Ψ": "\\Psi", "Ω": "\\Omega", " ": "\\ ",
  ]

  private static let subscripts: [Character: Character] = [
    "₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9",
  ]

  private static func symbol(_ symbol: String) -> String {
    if let command = named[symbol] { return command }
    // A coefficient of a fitted curve, `a₂`.
    if symbol.count > 1, let first = symbol.first, symbol.dropFirst().allSatisfy({ subscripts[$0] != nil }) {
      return "\(first)_{\(String(symbol.dropFirst().compactMap { subscripts[$0] }))}"
    }
    // Words (the captions of a report, `No solution`) are text, not a product of letters.
    if symbol.count > 1 { return "\\text{\(escaped(symbol))}" }
    if let character = symbol.first, !character.isASCII, character.isLetter { return "\\text{\(symbol)}" }
    return escaped(symbol)
  }

  private static func escaped(_ text: String) -> String {
    text.reduce(into: "") { result, character in
      if "#$%&_{}".contains(character) { result.append("\\") }
      result.append(character)
    }
  }

  private static let operators: [String: String] = [
    "sin": "\\sin", "cos": "\\cos", "tan": "\\tan", "cot": "\\cot", "sec": "\\sec", "csc": "\\csc", "sinh": "\\sinh",
    "cosh": "\\cosh", "tanh": "\\tanh", "coth": "\\coth", "asin": "\\arcsin", "acos": "\\arccos", "atan": "\\arctan",
    "ln": "\\ln", "log": "\\log", "exp": "\\exp", "min": "\\min", "max": "\\max", "gcd": "\\gcd", "det": "\\det",
    "arg": "\\arg", "re": "\\operatorname{Re}", "im": "\\operatorname{Im}",
  ]

  private static func function(_ name: String, _ argument: [MathNode]) -> String {
    let inner = argument.latex
    let isOneArgument = !argument.contains(.symbol(","))
    switch name {
    case "floor" where isOneArgument: return "\\left\\lfloor \(inner)\\right\\rfloor"
    case "ceil" where isOneArgument: return "\\left\\lceil \(inner)\\right\\rceil"
    case "conj" where isOneArgument: return "\\overline{\(inner)}"
    case "nCr":
      let parts = argument.split(separator: .symbol(","), omittingEmptySubsequences: false)
      if parts.count == 2 { return "\\binom{\(Array(parts[0]).latex)}{\(Array(parts[1]).latex)}" }
    default: break
    }
    let head = operators[name] ?? "\\operatorname{\(escaped(name))}"
    return "\(head)\\left(\(inner)\\right)"
  }

  private static func calculus(_ kind: CalculusKind, _ slots: [String]) -> String {
    switch kind {
    case .integral:
      // The integrand, the variable, the lower and the upper end.
      let ends = slots[2].isEmpty && slots[3].isEmpty ? "" : "_{\(slots[2])}^{\(slots[3])}"
      return "\\int\(ends) \(slots[0]) \\,d\(slots[1])"
    case .sum:
      return "\\sum_{\(slots[1])=\(slots[2])}^{\(slots[3])} \(slots[0])"
    case .limit:
      return "\\lim_{\(slots[1]) \\to \(slots[2])} \(slots[0])"
    case .derivative:
      return "\\frac{d}{d\(slots[1])}\\left(\(slots[0])\\right)"
    }
  }
}
