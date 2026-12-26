import MantissaCore
import SwiftUI

/// The kinds the history sorts problems by: the engine's kinds, and the problems that are only drawn.
enum HistoryKind: String, CaseIterable, Codable, Identifiable, Sendable {
  case arithmetic, algebra, functions, calculus, matrices, statistics, numberTheory, graph

  var id: String { rawValue }

  init(_ kind: ProblemKind) {
    switch kind {
    case .arithmetic: self = .arithmetic
    case .algebra: self = .algebra
    case .functions: self = .functions
    case .calculus: self = .calculus
    case .matrices: self = .matrices
    case .statistics: self = .statistics
    case .numberTheory: self = .numberTheory
    }
  }

  /// The kind of a problem from its text; a text that cannot be read (it could once) is counted as arithmetic.
  static func of(text: String, isGraphOnly: Bool) -> HistoryKind {
    if isGraphOnly { return .graph }
    return ProblemKind(classifying: text).map(HistoryKind.init) ?? .arithmetic
  }

  var title: LocalizedStringKey {
    switch self {
    case .arithmetic: return "Arithmetic"
    case .algebra: return "Algebra"
    case .functions: return "Functions"
    case .calculus: return "Calculus"
    case .matrices: return "Matrices"
    case .statistics: return "Statistics"
    case .numberTheory: return "Number theory"
    case .graph: return "Graphs"
    }
  }

  /// The same words as text, for what is read out or shared.
  var name: String {
    switch self {
    case .arithmetic: return Localizer.string("Arithmetic")
    case .algebra: return Localizer.string("Algebra")
    case .functions: return Localizer.string("Functions")
    case .calculus: return Localizer.string("Calculus")
    case .matrices: return Localizer.string("Matrices")
    case .statistics: return Localizer.string("Statistics")
    case .numberTheory: return Localizer.string("Number theory")
    case .graph: return Localizer.string("Graphs")
    }
  }

  var systemImage: String {
    switch self {
    case .arithmetic: return "plus.forwardslash.minus"
    case .algebra: return "x.squareroot"
    case .functions: return "function"
    case .calculus: return "sum"
    case .matrices: return "square.grid.3x3"
    case .statistics: return "chart.bar"
    case .numberTheory: return "number"
    case .graph: return "chart.xyaxis.line"
    }
  }
}

/// A folder the person made to keep problems together (an exam, a lab). A problem is in one folder at most; one in none is
/// in temp.
struct HistoryFolder: Codable, Identifiable, Equatable {
  var id = UUID()
  var name: String
}

/// What the history is narrowed to. Everything that is set must hold (a problem passes only if it passes all of them).
struct HistoryFilter: Equatable {
  /// Words that must all be found, each in the problem, in an answer, in the note or in the name of the folder (not across two
  /// of them).
  var text = ""
  var kind: HistoryKind?
  var savedOnly = false
  var folder = FolderFilter.all

  var isActive: Bool {
    !HistorySearch.terms(of: text).isEmpty || kind != nil || savedOnly || folder != .all
  }
}

/// Which folders' problems are shown.
enum FolderFilter: Hashable {
  case all
  /// The problems in no folder.
  case temp
  case folder(HistoryFolder.ID)

  /// The folder, or temp when it is `nil`.
  static func of(_ id: HistoryFolder.ID?) -> FolderFilter { id.map(FolderFilter.folder) ?? .temp }

  var folderID: HistoryFolder.ID? {
    if case .folder(let id) = self { return id }
    return nil
  }
}

/// How search reads text: without case, without spaces, without round brackets (the history keeps `x^(2)` for what is typed `x²`,
/// and a person searches for `x^2`), and with the typographic signs the answers use written as the keys write them, so that `-`
/// finds `−` and `/` finds `÷`.
enum HistorySearch {
  static func normalized(_ text: String) -> String {
    var result = ""
    result.reserveCapacity(text.count)
    for character in text.lowercased() {
      if character.isWhitespace { continue }
      switch character {
      case "(", ")": continue
      case "−", "–", "—": result.append("-")
      case "×", "·", "⋅": result.append("*")
      case "÷": result.append("/")
      case "²": result.append("^2")
      case "³": result.append("^3")
      default: result.append(character)
      }
    }
    return result
  }

  /// The words of a query, each normalised; a query of spaces has none.
  static func terms(of query: String) -> [String] {
    query.split(whereSeparator: \.isWhitespace).map { normalized(String($0)) }.filter { !$0.isEmpty }
  }
}

/// What was done with a file that was imported.
struct HistoryImportResult: Equatable {
  /// Problems that were not in the history.
  var added = 0
  /// Problems that were, whose date, star, note or folder may have been completed.
  var alreadyThere = 0
  var foldersAdded = 0
}

enum HistoryImportError: Error, Equatable {
  /// The file is not a history that Mantissa made.
  case notAHistory
  /// The file was made by a newer version of the app, which this one does not know how to read.
  case newerVersion
  case tooLarge
}

/// The file the history is kept in, and the backup that is the same thing: a version, the problems and the folders.
struct HistoryFile: Codable {
  static let currentVersion = 2
  /// The largest file, in bytes, and the most problems that an import takes.
  static let sizeLimit = 20_000_000
  static let entryLimit = 20_000

  var version = HistoryFile.currentVersion
  var entries: [HistoryEntry]
  var folders: [HistoryFolder]

  /// Folders were called lists up to 1.2, and the file still calls them that.
  enum CodingKeys: String, CodingKey {
    case version, entries
    case folders = "lists"
  }

  enum Reading {
    case current(HistoryFile)
    /// Version 1: a bare array of problems.
    case legacy([HistoryEntry])
    case newer
    case unreadable
  }

  static func read(_ data: Data) -> Reading {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    if let file = try? decoder.decode(HistoryFile.self, from: data) {
      return file.version > currentVersion ? .newer : .current(file)
    }
    // A file of a newer version may not decode as this one's: it still says so.
    if let probe = try? decoder.decode(Probe.self, from: data), probe.version > currentVersion { return .newer }
    if let old = try? decoder.decode([HistoryEntry].self, from: data) { return .legacy(old) }
    return .unreadable
  }

  private struct Probe: Decodable { var version: Int }

  func encoded(pretty: Bool = false) throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    if pretty { encoder.outputFormatting = [.prettyPrinted, .sortedKeys] }
    return try encoder.encode(self)
  }
}

// MARK: Sharing as text

extension HistoryEntry {
  /// One problem as a line of text: `x^2-5x+6=0 → x = 2, x = 3`, with its note after it.
  func shareLine() -> String {
    let problem = lines.map { MathEditor(lines: [$0]).text }.joined(separator: "; ")
    var line = problem
    if !exact.isEmpty {
      line += " → " + exact.plainText
    } else if let decimal {
      line += " ≈ " + decimal.plainText
    } else {
      line += " (" + Localizer.string("Graph") + ")"
    }
    if let note { line += " — " + note }
    return line
  }
}

extension HistoryStore {
  /// Problems as text, one to a line, under a title when there is one.
  func shareText(of entries: [HistoryEntry], title: String? = nil) -> String {
    var lines: [String] = []
    if let title { lines += [title, ""] }
    lines += entries.map { $0.shareLine() }
    return lines.joined(separator: "\n")
  }
}
