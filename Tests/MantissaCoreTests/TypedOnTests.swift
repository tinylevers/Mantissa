import Testing

@testable import MantissaCore

@Suite("Whether a formula has only been typed on")
struct TypedOnTests {
  private enum Key {
    case text(String)
    case fraction, power, root, right, left, backspace, newLine
  }

  private func apply(_ keys: [Key], to editor: inout MathEditor) {
    for key in keys {
      switch key {
      case .text(let text): for character in text { editor.insert(String(character)) }
      case .fraction: editor.insertFraction()
      case .power: editor.insertPower()
      case .root: editor.insertRadical()
      case .right: editor.moveRight()
      case .left: editor.moveLeft()
      case .backspace: editor.backspace()
      case .newLine: editor.newLine()
      }
    }
  }

  private func typedOn(_ first: [Key], then more: [Key]) -> Bool {
    var editor = MathEditor()
    apply(first, to: &editor)
    let earlier = editor.lines
    apply(more, to: &editor)
    return MathEditor.isTypedOn(earlier, into: editor.lines)
  }

  @Test("More at the end")
  func more() {
    #expect(typedOn([.text("8+7")], then: [.text("5")]))
    #expect(typedOn([.text("8+7")], then: [.text("×2")]))
    #expect(typedOn([.text("x")], then: [.power, .text("2")]))
  }

  @Test("More inside the structure that ends the formula")
  func inside() {
    #expect(typedOn([.root, .text("2")], then: [.text("5")]))
    #expect(typedOn([.text("sin(2")], then: [.text("5")]))
    #expect(typedOn([.text("1+sin(2"), .power, .text("2")], then: [.text("3")]))
    #expect(typedOn([.text("1"), .fraction, .text("2")], then: [.text("5"), .right, .text("+1")]))
    #expect(typedOn([.text("2^")], then: []))
  }

  @Test("The fraction key takes the number before it")
  func fraction() {
    #expect(typedOn([.text("1+25")], then: [.fraction, .text("4")]))
  }

  @Test("Another equation below")
  func system() {
    #expect(typedOn([.text("x+y=3")], then: [.newLine, .text("x−y=1")]))
  }

  @Test("Anything taken away or changed before the end is another formula")
  func changed() {
    #expect(!typedOn([.text("8+75")], then: [.backspace]))
    #expect(!typedOn([.text("8+75")], then: [.backspace, .text("9")]))
    #expect(!typedOn([.text("5×3")], then: [.left, .left, .left, .text("2")]))
    #expect(
      !typedOn([.text("1"), .fraction, .text("2"), .right, .text("+1")], then: [.left, .left, .left, .text("0")]))
    #expect(
      !typedOn([.text("x+y=3"), .newLine, .text("x=1")], then: [.backspace, .backspace, .backspace, .backspace]))
  }
}
