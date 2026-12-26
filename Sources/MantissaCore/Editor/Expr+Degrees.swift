// An `Expr` as it is written while the calculator works in degrees.

extension Expr {
  /// Whether π appears in the expression: the parser reads an argument that writes π as radians.
  var writesPi: Bool { !collect(where: { $0 == .pi }).isEmpty }

  /// Whether a sine, cosine or tangent here has an angle that neither unit can write: a radian argument in which π does not
  /// appear, as `sin(π·x/π)` leaves behind. Written in degrees it would need π, which would be read as radians.
  var hasUnwritableAngle: Bool {
    !collectAll(where: { part in
      guard case .function(let function, let arguments) = part, [.sin, .cos, .tan].contains(function) else {
        return false
      }
      let radians = arguments[0].writtenInDegrees()
      return !radians.writesPi && (radians * Builder.radiansToDegrees).writesPi
    }).isEmpty
  }

  /// The expression with its trigonometry relabelled for degrees: what is returned is only for writing out, never for
  /// further arithmetic, since a function in it takes or gives degrees.
  ///
  /// - `sin(πx/180)` is written `sin(x)`. An argument that would still write π keeps its radian form, which the parser
  ///   reads as radians.
  /// - An inverse function gives degrees on its way back in, so `180·asin(x)/π` is written `asin(x)`, and a bare radian
  ///   `atan(x)` (an antiderivative of `1/(1 + x²)`) is written `π·atan(x)/180`.
  ///
  /// Sums, products and powers are rebuilt so that the conversion factors cancel. Functions are not applied again: they
  /// would be worked out in radians.
  func writtenInDegrees() -> Expr {
    switch self {
    case .number, .constant, .symbol:
      return self
    case .sum(let terms):
      return Expr.makeSum(terms.map { $0.writtenInDegrees() })
    case .product(let factors):
      return Expr.makeProduct(factors.map { $0.writtenInDegrees() })
    case .power(let base, let exponent):
      return Expr.makePower(base.writtenInDegrees(), exponent.writtenInDegrees())
    case .function(let function, let arguments):
      let parts = arguments.map { $0.writtenInDegrees() }
      switch function {
      case .sin, .cos, .tan:
        let degrees = parts[0] * Builder.radiansToDegrees
        return .function(function, degrees.writesPi ? parts : [degrees])
      case .asin, .acos, .atan:
        return Expr.makeProduct([.function(function, parts), Builder.degreesToRadians])
      default:
        return .function(function, parts)
      }
    }
  }
}
