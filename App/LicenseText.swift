import SwiftUI

/// The full text of the GNU General Public License, version 3, which ships inside the app (`GPL-3.0.txt`, the same text as
/// the repository's `LICENSE` without its first line), so that it can be read with no network.
enum LicenseText {
  /// The paragraphs of the text. The file keeps the licence's own line breaks (at about 78 characters), which a phone cannot
  /// show; a paragraph is the lines between two blank lines, or one item of a list ("a) …") on its own, with its lines joined by
  /// single spaces. No word is added, dropped or reordered.
  static func paragraphs(from text: String) -> [String] {
    var paragraphs: [String] = []
    var lines: [String] = []
    func finish() {
      if !lines.isEmpty { paragraphs.append(lines.joined(separator: " ")) }
      lines = []
    }
    for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.isEmpty {
        finish()
      } else {
        if isListItem(raw) { finish() }
        lines.append(line)
      }
    }
    finish()
    return paragraphs
  }

  /// A line that opens an item of a list: indented, then a letter and a closing bracket (`    a) Convey the object code …`).
  private static func isListItem(_ line: Substring) -> Bool {
    let indent = line.prefix { $0 == " " }.count
    guard indent >= 2 else { return false }
    let rest = line.dropFirst(indent)
    guard rest.count >= 3 else { return false }
    let characters = Array(rest.prefix(3))
    return characters[0].isLowercase && characters[1] == ")" && characters[2] == " "
  }

  /// The text in the app's bundle, or `nil` if it is missing.
  static func load(from bundle: Bundle = .main) -> String? {
    guard let url = bundle.url(forResource: "GPL-3.0", withExtension: "txt") else { return nil }
    return try? String(contentsOf: url, encoding: .utf8)
  }
}

/// The licence text as a screen of its own, reached from the licence screen.
struct LicenseTextView: View {
  private let paragraphs = LicenseText.load().map(LicenseText.paragraphs(from:)) ?? []

  var body: some View {
    ScrollView {
      if paragraphs.isEmpty {
        Text("The license text could not be loaded. It is at the address on the previous screen.")
          .padding()
      } else {
        LazyVStack(alignment: .leading, spacing: 10) {
          ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
            Text(verbatim: paragraph).font(.footnote)
          }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .navigationTitle(Localizer.string("GNU General Public License"))
    .navigationBarTitleDisplayMode(.inline)
  }
}
