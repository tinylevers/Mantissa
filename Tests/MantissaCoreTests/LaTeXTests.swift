import Testing

@testable import MantissaCore

@Suite("LaTeX of a formula")
struct LaTeXTests {
  private func typed(_ text: String) throws -> [MathNode] {
    var editor = MathEditor()
    let pasted = editor.paste(text)
    try #require(pasted, "\(text)")
    return editor.lines[0]
  }

  private func answer(_ text: String) throws -> String {
    Typesetter.nodes(for: try Calculator().evaluate(text).exact).latex
  }

  @Test(
    "An answer",
    arguments: [
      ("sin(15°)", "\\frac{\\sqrt{6}-\\sqrt{2}}{4}"), ("π/6", "\\frac{\\pi}{6}"), ("x^2-5x+6", "x^{2}-5x+6"),
      ("2π*x", "2\\pi x"), ("log(5,3)", "\\log_{3}\\left(5\\right)"), ("|x|", "\\left|x\\right|"),
      ("sin(x)", "\\sin\\left(x\\right)"), ("asin(x)", "\\arcsin\\left(x\\right)"), ("2^(1/3)", "2^{\\frac{1}{3}}"),
    ])
  func answers(input: String, expected: String) throws {
    #expect(try answer(input) == expected, "\(input)")
  }

  @Test(
    "What is typed",
    arguments: [
      ("x^2-5x+6=0", "x^{2}-5x+6=0"), ("3×4", "3\\times 4"), ("x≤2", "x\\le 2"), ("30°", "30^{\\circ}"),
      ("50%", "50\\%"), ("int(x^2,x,0,1)", "\\int_{0}^{1} x^{2} \\,dx"), ("int(x,x)", "\\int x \\,dx"),
      ("sum(k,k,1,∞)", "\\sum_{k=1}^{\\infty} k"), ("lim(x,x,0)", "\\lim_{x \\to 0} x"),
      ("diff(x^3,x)", "\\frac{d}{dx}\\left(x^{3}\\right)"), ("nCr(5,2)", "\\binom{5}{2}"),
      ("floor(2.5)", "\\left\\lfloor 2.5\\right\\rfloor"), ("mean(1,2)", "\\operatorname{mean}\\left(1,2\\right)"),
      ("[[1,2],[3,4]]", "\\begin{bmatrix}1 & 2 \\\\ 3 & 4\\end{bmatrix}"), ("πr", "\\pi r"), ("αβ", "\\alpha\\beta"),
    ])
  func typedFormulas(input: String, expected: String) throws {
    #expect(try typed(input).latex == expected, "\(input)")
  }

  @Test("An exponent after an exponent is given something to sit on")
  func exponents() {
    let squared = [MathNode.symbol("x"), .superscript([.symbol("2")])]
    #expect((squared + [.symbol("°")]).latex == "x^{2}{}^{\\circ}")
    #expect((squared + [.superscript([.symbol("3")])]).latex == "x^{2}{}^{3}")
    #expect([MathNode.symbol("0"), .symbol("⁺")].latex == "0^{+}")
  }

  @Test("A division sign is kept as one")
  func division() {
    #expect([MathNode.symbol("4"), .symbol("÷"), .symbol("5")].latex == "4\\div 5")
  }

  @Test("Words stay words, and a subscript is a subscript")
  func words() {
    #expect([MathNode.symbol("No"), .symbol(" "), .symbol("solution")].latex == "\\text{No}\\ \\text{solution}")
    #expect([MathNode.symbol("a₂"), .symbol("x")].latex == "a_{2}x")
    #expect([MathNode.superscript([.symbol("2")])].latex == "{}^{2}")
  }
}
