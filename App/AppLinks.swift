import Foundation

/// Every web address the app can show, in one place. The app itself never connects to any of them: a link is only opened when
/// the person taps it, in their browser, and only from About in Settings (and the licence screen under it).
enum AppLinks {
  /// The source code, which the GNU General Public License asks to be offered with every copy.
  static let source = URL(string: "https://github.com/tinylevers/Mantissa")!
  /// The licence text in full.
  static let licenseText = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!
  /// What the app does with data (none), on the apps' website, and where to ask for help.
  static let privacyPolicy = URL(string: "https://tinylevers.pages.dev/mantissa/privacy/")!
  static let support = URL(string: "https://tinylevers.pages.dev/mantissa/support/")!
}
