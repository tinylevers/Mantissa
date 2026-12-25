import Foundation
import Testing

@testable import MantissaCore

private final class Box<Value>: @unchecked Sendable {
  var value: Value?
}

/// Runs `body` on a thread with 8 MB of stack and waits for it. Under AddressSanitizer a level of the parser takes about
/// ten times the stack it takes in a release build, so a formula near the limit does not fit on the 512 KB of a test's
/// thread. What the app has is measured in a release build (see design.md), not by these tests.
func onLargeStack<Value: Sendable>(_ body: @escaping @Sendable () -> Value) -> Value {
  let box = Box<Value>()
  let done = DispatchSemaphore(value: 0)
  let thread = Thread {
    box.value = body()
    done.signal()
  }
  thread.stackSize = 8 << 20
  thread.start()
  done.wait()
  return box.value!
}

/// Formulas nested or chained far beyond anything written by hand: refused, where they used to run the stack out.
@Suite("Limits on nesting and length")
struct LimitTests {
  private func nested(_ open: String, _ count: Int, close: String = ")") -> String {
    String(repeating: open, count: count) + "2" + String(repeating: close, count: count)
  }

  private func reason(_ text: String) -> ParseError.Reason? {
    onLargeStack {
      do {
        _ = try Parser.parse(text)
        return nil
      } catch {
        return (error as? ParseError)?.reason
      }
    }
  }

  @Test(
    "Brackets, functions, signs and exponents are followed only so far",
    arguments: ["(", "sqrt(", "sin(", "-", "2^", "√-"])
  func nesting(open: String) {
    let close = open.hasSuffix("(") ? ")" : ""
    #expect(reason(nested(open, 15, close: close)) == nil)
    #expect(reason(nested(open, 500, close: close)) == .tooDeep)
  }

  @Test("Sums, products and factorials go on for a thousand operators and no further", arguments: ["+1", "*1", "!"])
  func chains(link: String) {
    #expect(reason("1" + String(repeating: link, count: Parser.maximumChain)) == nil)
    #expect(reason("1" + String(repeating: link, count: Parser.maximumChain + 1)) == .tooDeep)
  }

  @Test("The arguments of a function are not a chain")
  func arguments() {
    #expect(reason("mean(" + Array(repeating: "1+1", count: 100).joined(separator: ",") + ")") == nil)
  }

  private func depth(_ editor: MathEditor) -> Int { editor.lines.map(\.nestingDepth).max() ?? 0 }

  @Test("No key nests structures further than the limit")
  func keys() {
    let keys: [(String, (inout MathEditor) -> Void)] = [
      ("root", { $0.insertRadical() }), ("power", { $0.insertPower() }), ("group", { $0.insert("(") }),
      ("logarithm", { $0.insertLogarithm() }), ("integral", { $0.insertCalculus(.integral) }),
      (
        "fraction taking the one before it",
        {
          if $0.lines == [[]] { $0.insert("2") }
          $0.insertFraction()
          $0.insert("3")
          $0.moveRight()
        }
      ),
    ]
    for (name, press) in keys {
      var editor = MathEditor()
      for _ in 0..<100 { press(&editor) }
      #expect(depth(editor) == MathEditor.maximumDepth, "\(name)")
      #expect(editor.isValid, "\(name)")
    }
  }

  @Test("A function typed by name stays letters where it cannot go")
  func typedName() {
    var editor = MathEditor()
    for _ in 0..<MathEditor.maximumDepth { editor.insertGroup() }
    for character in "sin(" { editor.insert(String(character)) }
    #expect(depth(editor) == MathEditor.maximumDepth)
    #expect(editor.text.contains("s*i*n"))
  }

  @Test("The deepest formula the keys give is read by the parser")
  func deepestIsRead() {
    var fractions = MathEditor()
    for _ in 0..<MathEditor.maximumDepth {
      fractions.insert("2")
      fractions.insertFraction()
    }
    fractions.insert("2")
    var powers = MathEditor()
    powers.insert("x")
    for _ in 0..<MathEditor.maximumDepth {
      powers.insertPower()
      powers.insert("x")
    }
    #expect(depth(fractions) == MathEditor.maximumDepth)
    #expect(reason(fractions.text) == nil)
    #expect(reason(powers.text) == nil)
  }

  @Test("A pasted formula that would nest too deeply changes nothing")
  func paste() {
    var editor = MathEditor()
    for _ in 0..<15 { editor.insertRadical() }
    let before = editor
    let tooDeep = editor.paste(nested("sqrt(", 10))
    #expect(!tooDeep)
    #expect(editor == before)
    let fits = editor.paste(nested("sqrt(", 3))
    #expect(fits)
  }
}
