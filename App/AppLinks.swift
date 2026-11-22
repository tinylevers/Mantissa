import Foundation

/// Every web address the app can show, in one place. The app itself never connects to any of them: a link is only opened when
/// the person taps it, in their browser.
enum AppLinks {
  /// The source code, which the GNU General Public License asks to be offered with every copy.
  static let source = URL(string: "https://github.com/kosuke-apps/Mantissa")!
  /// The licence text in full.
  static let licenseText = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!
}
