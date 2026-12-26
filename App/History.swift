import MantissaCore
import Observation
import SwiftUI

/// One solved problem: what was typed and what it came to.
struct HistoryEntry: Codable, Identifiable, Equatable {
  var id = UUID()
  var date: Date
  var lines: [[MathNode]]
  /// The exact answer and, when there is one, the decimal, as they were shown.
  var exact: [MathNode]
  var decimal: [MathNode]?
  /// Saved problems are kept when the history is cleared and never dropped to make room.
  var isSaved = false
  /// The kind of calculation. Only a problem read from a file of version 1 lacks it, until the store has classified it.
  var kind: HistoryKind?
  /// One line of the person's own words about it.
  var note: String?
  /// The folder it is kept in; `nil` is temp. A problem in a folder is kept like a saved one.
  var folderID: HistoryFolder.ID?

  /// Folders were called lists up to 1.2, and the file still calls them that.
  enum CodingKeys: String, CodingKey {
    case id, date, lines, exact, decimal, isSaved, kind, note
    case folderID = "listID"
  }

  /// The problem as the parser reads it, which is also how two entries are told to be the same.
  var text: String { MathEditor(lines: lines).text }

  /// A function that is only drawn has no answer to keep.
  var isGraphOnly: Bool { exact.isEmpty && decimal == nil }
}

/// The history, kept in a small JSON file in the app's own storage. Nothing leaves the phone, except what the person exports.
@MainActor @Observable
final class HistoryStore {
  private(set) var entries: [HistoryEntry] = []
  private(set) var folders: [HistoryFolder] = []

  /// What search looks in, by entry, until something changes: one string for each field (see `searchFields(of:)`).
  @ObservationIgnored private var searchTexts: [HistoryEntry.ID: [String]] = [:]
  /// The bytes of a version 1 file that was read, kept until the first write so that a copy of it can be made.
  @ObservationIgnored private var legacyData: Data?

  private let fileURL: URL?
  private let limit: Int

  /// `fileURL` is where the history is kept; `nil` keeps it in memory only (for tests and previews).
  init(fileURL: URL?, limit: Int = 300) {
    self.fileURL = fileURL
    self.limit = limit
    load()
  }

  /// The history in the app's own storage.
  convenience init() {
    self.init(fileURL: Self.defaultFileURL)
  }

  nonisolated static var defaultFileURL: URL? {
    guard
      let base = try? FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    else { return nil }
    return base.appendingPathComponent("history.json")
  }

  // MARK: Changing the history

  /// Remembers a solved problem in `folder` (`nil` for temp), newest first, and gives its id when it is a new entry.
  ///
  /// `replacing` is the entry made for this formula while it was only half typed: it gives way if it has been typed on and
  /// nothing has been done to it since (no star, no note, not moved).
  ///
  /// The same problem again moves to the top instead of repeating, keeping its star and its note. In temp that is the problem
  /// wherever it already is, so that nothing is taken out of a folder by working in temp. In a folder it is the copy in that
  /// folder, or else the one in temp, which moves in; a copy in another folder stays where it is.
  @discardableResult
  func record(
    lines: [[MathNode]], exact: [MathNode], decimal: [MathNode]?, folder: HistoryFolder.ID? = nil,
    replacing: HistoryEntry.ID? = nil, date: Date = Date()
  ) -> HistoryEntry.ID? {
    let folder = self.folder(folder)?.id
    if let index = entries.firstIndex(where: { $0.id == replacing }), !entries[index].isSaved,
      entries[index].note == nil,
      entries[index].folderID == folder, MathEditor.isTypedOn(entries[index].lines, into: lines)
    {
      entries.remove(at: index)
    }
    let text = MathEditor(lines: lines).text
    var entry = HistoryEntry(date: date, lines: lines, exact: exact, decimal: decimal)
    entry.kind = HistoryKind.of(text: text, isGraphOnly: entry.isGraphOnly)
    let index =
      if let folder {
        entries.firstIndex { $0.folderID == folder && $0.text == text }
          ?? entries.firstIndex { $0.folderID == nil && $0.text == text }
      } else {
        entries.firstIndex { $0.text == text }
      }
    if let index {
      let earlier = entries.remove(at: index)
      entry.id = earlier.id
      entry.isSaved = earlier.isSaved
      entry.note = earlier.note
      entry.folderID = earlier.folderID
    }
    if let folder { entry.folderID = folder }
    entries.insert(entry, at: 0)
    trim()
    changed()
    return index == nil ? entry.id : nil
  }

  func toggleSaved(_ id: HistoryEntry.ID) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    entries[index].isSaved.toggle()
    changed()
  }

  func delete(_ ids: some Collection<HistoryEntry.ID>) {
    entries.removeAll { ids.contains($0.id) }
    changed()
  }

  /// Removes everything except the saved problems and those in folders, or those too when `keepingSaved` is false. A folder
  /// that is left with nothing stays, empty.
  func clear(keepingSaved: Bool = true) {
    entries = keepingSaved ? entries.filter { $0.isSaved || $0.folderID != nil } : []
    changed()
  }

  /// Drops the oldest problems that are neither saved nor in a folder once there are more than `limit` of them.
  private func trim() {
    var unsaved = 0
    entries = entries.filter { entry in
      if entry.isSaved || entry.folderID != nil { return true }
      unsaved += 1
      return unsaved <= limit
    }
  }

  // MARK: Notes and folders

  /// The longest note, in characters.
  static let noteLimit = 200
  /// The longest name of a folder, in characters.
  static let folderNameLimit = 60

  /// Whether a folder may not be called this: `temp` is the place that is no folder, and two of them could not be told apart.
  static func isTempName(_ name: String) -> Bool {
    cleaned(name, limit: folderNameLimit)?.caseInsensitiveCompare("temp") == .orderedSame
  }

  /// Sets the note of a problem to `note`, trimmed and cut to `noteLimit`; no text takes the note away.
  func setNote(_ note: String?, of id: HistoryEntry.ID) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    entries[index].note = Self.cleaned(note, limit: Self.noteLimit)
    changed()
  }

  /// Moves a problem to a folder, or to temp with `nil`. One taken out of a folder is saved, so that the move cannot cost it
  /// its place in the history.
  func assign(_ id: HistoryEntry.ID, to folderID: HistoryFolder.ID?) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    if let folderID {
      guard folder(folderID) != nil else { return }
    } else if entries[index].folderID != nil {
      entries[index].isSaved = true
    }
    entries[index].folderID = folderID
    changed()
  }

  /// Makes a folder, or returns the one that already has this name (the case does not count). `nil` if the name is empty.
  @discardableResult
  func createFolder(named name: String) -> HistoryFolder? {
    guard let name = Self.cleaned(name, limit: Self.folderNameLimit), !Self.isTempName(name) else { return nil }
    if let existing = folders.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return existing }
    let folder = HistoryFolder(name: name)
    folders.append(folder)
    changed()
    return folder
  }

  /// Renames a folder; the same name as another one, or no name, changes nothing and gives `false`.
  @discardableResult
  func renameFolder(_ id: HistoryFolder.ID, to name: String) -> Bool {
    guard let index = folders.firstIndex(where: { $0.id == id }),
      let name = Self.cleaned(name, limit: Self.folderNameLimit), !Self.isTempName(name)
    else { return false }
    if folders.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return false }
    folders[index].name = name
    changed()
    return true
  }

  /// Removes a folder. Its problems go to temp, saved.
  func deleteFolder(_ id: HistoryFolder.ID) {
    folders.removeAll { $0.id == id }
    for index in entries.indices where entries[index].folderID == id {
      entries[index].folderID = nil
      entries[index].isSaved = true
    }
    changed()
  }

  func folder(_ id: HistoryFolder.ID?) -> HistoryFolder? { id.flatMap { id in folders.first { $0.id == id } } }

  /// The count of problems in each folder.
  func count(in folder: HistoryFolder.ID) -> Int { entries.filter { $0.folderID == folder }.count }

  /// `text` without the whitespace around it and cut to `limit` characters; `nil` if nothing is left.
  static func cleaned(_ text: String?, limit: Int) -> String? {
    guard let text else { return nil }
    let trimmed = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
  }

  // MARK: Searching

  /// The problems that pass `filter`, in the order the history keeps them.
  func entries(matching filter: HistoryFilter) -> [HistoryEntry] {
    guard filter.isActive else { return entries }
    let terms = HistorySearch.terms(of: filter.text)
    return entries.filter { entry in
      if filter.savedOnly && !entry.isSaved { return false }
      if let kind = filter.kind, entry.kind != kind { return false }
      switch filter.folder {
      case .all: break
      case .temp: if entry.folderID != nil { return false }
      case .folder(let id): if entry.folderID != id { return false }
      }
      if terms.isEmpty { return true }
      let fields = searchFields(of: entry)
      // Each word has to be found in a field; a word is never found across the end of one field and the start of the next.
      return terms.allSatisfy { term in fields.contains { $0.contains(term) } }
    }
  }

  /// What search looks in, each field on its own and normalised: the problem line by line, in two forms, the answers, the
  /// note and the name of the folder.
  ///
  /// The problem is looked at as it is shown (`xx − 5 = 0`, what a person reads on the screen and searches for) and as the
  /// parser reads it (`x*x−5=0`, with a sign between letters), so that both find it. The fields are not joined into one
  /// text: the end of a problem and the start of its answer would make a word that is in neither.
  private func searchFields(of entry: HistoryEntry) -> [String] {
    if let cached = searchTexts[entry.id] { return cached }
    var parts: [String] = []
    for line in entry.lines {
      parts.append(line.plainText)
      parts.append(line.parserText)
    }
    parts.append(entry.exact.plainText)
    if let decimal = entry.decimal { parts.append(decimal.plainText) }
    if let note = entry.note { parts.append(note) }
    if let name = folder(entry.folderID)?.name { parts.append(name) }
    let fields = parts.map(HistorySearch.normalized).filter { !$0.isEmpty }
    searchTexts[entry.id] = fields
    return fields
  }

  // MARK: Storage

  /// What the storage notes after everything that changes the history.
  private func changed() {
    searchTexts = [:]
    save()
  }

  private func load() {
    guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
    switch HistoryFile.read(data) {
    case .current(let file):
      entries = file.entries
      folders = file.folders
    case .legacy(let old):
      entries = old
      legacyData = data
    case .newer:
      setAside(fileURL, as: "history-from-a-newer-version.json")
    case .unreadable:
      setAside(fileURL, as: "history-unreadable.json")
    }
    repair()
  }

  /// Gives a problem that has no kind its kind, and takes a folder that is gone out of the problems that named it.
  private func repair() {
    let ids = Set(folders.map(\.id))
    for index in entries.indices {
      if entries[index].kind == nil {
        entries[index].kind = HistoryKind.of(text: entries[index].text, isGraphOnly: entries[index].isGraphOnly)
      }
      if let folderID = entries[index].folderID, !ids.contains(folderID) { entries[index].folderID = nil }
    }
  }

  /// A file that cannot be read is moved next to where it was, so that it is never written over, and the app starts empty.
  private func setAside(_ url: URL, as name: String) {
    let manager = FileManager.default
    var target = url.deletingLastPathComponent().appendingPathComponent(name)
    if manager.fileExists(atPath: target.path) {
      let stamp = Int(Date().timeIntervalSince1970)
      target = url.deletingLastPathComponent().appendingPathComponent("\(stamp)-\(name)")
    }
    try? manager.moveItem(at: url, to: target)
  }

  private func save() {
    guard let fileURL else { return }
    if let legacyData {
      // The first write of the new format leaves the old file's bytes beside it.
      let copy = fileURL.deletingLastPathComponent().appendingPathComponent("history-v1.json")
      if !FileManager.default.fileExists(atPath: copy.path) { try? legacyData.write(to: copy, options: .atomic) }
      self.legacyData = nil
    }
    guard let data = try? HistoryFile(entries: entries, folders: folders).encoded() else { return }
    try? data.write(to: fileURL, options: .atomic)
  }

  // MARK: Backup

  /// The whole history, folders and notes included, as one file that `importBackup` reads.
  func exportBackup() throws -> Data { try HistoryFile(entries: entries, folders: folders).encoded(pretty: true) }

  /// Adds what is in a file made by `exportBackup` (or by version 1 of the app) to the history. A problem that is already there,
  /// by its text in the same folder (or with one of the two in temp), stays as it is, with the later date, a star it has in
  /// either, and the note and the folder of whichever has one (this history's first). A folder is matched by its name, and
  /// made when there is none. Nothing is removed.
  @discardableResult
  func importBackup(_ data: Data) throws(HistoryImportError) -> HistoryImportResult {
    if data.count > HistoryFile.sizeLimit { throw .tooLarge }
    let incoming: HistoryFile
    switch HistoryFile.read(data) {
    case .current(let file): incoming = file
    case .legacy(let old): incoming = HistoryFile(entries: old, folders: [])
    case .newer: throw .newerVersion
    case .unreadable: throw .notAHistory
    }
    if incoming.entries.count > HistoryFile.entryLimit { throw .tooLarge }

    var result = HistoryImportResult()
    var folderIDs: [HistoryFolder.ID: HistoryFolder.ID] = [:]
    for folder in incoming.folders {
      // The problems of a folder that cannot be made go to temp.
      guard let name = Self.cleaned(folder.name, limit: Self.folderNameLimit), !Self.isTempName(name) else { continue }
      if let existing = folders.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
        folderIDs[folder.id] = existing.id
      } else {
        folders.append(HistoryFolder(name: name))
        folderIDs[folder.id] = folders[folders.count - 1].id
        result.foldersAdded += 1
      }
    }

    var addedIDs: Set<HistoryEntry.ID> = []
    let known = Set(entries.map(\.id))
    for var entry in incoming.entries {
      entry.note = Self.cleaned(entry.note, limit: Self.noteLimit)
      entry.folderID = entry.folderID.flatMap { folderIDs[$0] }
      let text = entry.text
      let index =
        entries.firstIndex { $0.folderID == entry.folderID && $0.text == text }
        ?? entries.firstIndex { ($0.folderID == nil || entry.folderID == nil) && $0.text == text }
      if let index {
        entries[index].date = max(entries[index].date, entry.date)
        entries[index].isSaved = entries[index].isSaved || entry.isSaved
        entries[index].note = entries[index].note ?? entry.note
        entries[index].folderID = entries[index].folderID ?? entry.folderID
        result.alreadyThere += 1
      } else {
        if known.contains(entry.id) || addedIDs.contains(entry.id) { entry.id = UUID() }
        entry.kind = entry.kind ?? HistoryKind.of(text: text, isGraphOnly: entry.isGraphOnly)
        entries.append(entry)
        addedIDs.insert(entry.id)
      }
    }
    entries.sort { $0.date > $1.date }
    trim()
    let present = Set(entries.map(\.id))
    result.added = addedIDs.intersection(present).count
    changed()
    return result
  }
}
