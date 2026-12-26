/// Whether one formula is another that has been typed on: everything that was there is still there, and what is new is at the
/// end. The history uses it to tell a formula that was only half typed from one worth keeping beside the next.
extension MathEditor {
  public static func isTypedOn(_ earlier: [[MathNode]], into later: [[MathNode]]) -> Bool {
    // Earlier equations of a system are as they were, the last one may have grown, and more may follow.
    guard let last = earlier.last, later.count >= earlier.count else { return false }
    let index = earlier.count - 1
    return Array(earlier[..<index]) == Array(later[..<index]) && grows(last, into: later[index])
  }

  private static func grows(_ earlier: [MathNode], into later: [MathNode]) -> Bool {
    let shared = zip(earlier, later).prefix { $0 == $1 }.count
    if shared == earlier.count { return true }
    guard shared < later.count else { return false }
    // The fraction key takes what is before it as the numerator.
    if case .fraction(let numerator, _) = later[shared], numerator == Array(earlier[shared...]) { return true }
    // Otherwise only the last node may differ, and only by having been typed into.
    return shared == earlier.count - 1 && grows(earlier[shared], into: later[shared])
  }

  private static func grows(_ earlier: MathNode, into later: MathNode) -> Bool {
    let count = earlier.slotCount
    // The same structure: with the other's slots put in, one becomes the other.
    guard count > 0, later.slotCount == count,
      (0..<count).reduce(earlier, { $0.replacingSlot($1, with: later.slot($1)) }) == later,
      let changed = (0..<count).first(where: { earlier.slot($0) != later.slot($0) })
    else { return false }
    // One slot has been typed on; the ones after it are as they were, or had nothing in them yet.
    return grows(earlier.slot(changed), into: later.slot(changed))
      && ((changed + 1)..<count).allSatisfy { earlier.slot($0).isEmpty || earlier.slot($0) == later.slot($0) }
  }
}
