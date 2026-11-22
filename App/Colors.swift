import SwiftUI

extension Color {
  /// The accent colour for small text and glyphs that sit on a tint or on the keyboard's grey: a little darker than the accent
  /// in the light appearance (the accent itself reaches 4.0:1 on its own tint, this reaches 5 or more), the same in the dark one.
  static let accentText = Color("AccentText")

  /// Text and glyphs that support the main content (the ≈ sign, captions, a placeholder). The system's secondary label is
  /// 3.3:1 on the answer card, too faint for small text; this is a plain black or white at 62 %, which is 5:1 or more on every
  /// surface the app draws it on.
  static let supporting = Color.primary.opacity(0.62)
}
