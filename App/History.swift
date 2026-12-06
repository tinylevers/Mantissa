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
  /// The list it is kept in, if any. A problem in a list is saved, and is never dropped to make room either.
  var listID: HistoryList.ID?

  /// The problem as the parser reads it, which is also how two entries are told to be the same.
  var text: String { MathEditor(lines: lines).text }

  /// A function that is only drawn has no answer to keep.
  var isGraphOnly: Bool { exact.isEmpty && decimal == nil }
}

/// The history, kept in a small JSON file in the app's own storage. Nothing leaves the phone, except what the person exports.
@MainActor @Observable
final class HistoryStore {
  private(set) var entries: [HistoryEntry] = []
  private(set) var lists: [HistoryList] = []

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

  /// Remembers a solved problem, newest first. The same problem typed again moves to the top instead of repeating, and keeps its
  /// star, its note and its list.
  func record(lines: [[MathNode]], exact: [MathNode], decimal: [MathNode]?, date: Date = Date()) {
    let text = MathEditor(lines: lines).text
    var entry = HistoryEntry(date: date, lines: lines, exact: exact, decimal: decimal)
    entry.kind = HistoryKind.of(text: text, isGraphOnly: entry.isGraphOnly)
    if let index = entries.firstIndex(where: { $0.text == text }) {
      entry.id = entries[index].id
      entry.isSaved = entries[index].isSaved
      entry.note = entries[index].note
      entry.listID = entries[index].listID
      entries.remove(at: index)
    }
    entries.insert(entry, at: 0)
    trim()
    changed()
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

  /// Removes everything except the saved problems, or those too when `keepingSaved` is false. A list that is left with
  /// nothing stays, empty.
  func clear(keepingSaved: Bool = true) {
    entries = keepingSaved ? entries.filter(\.isSaved) : []
    changed()
  }

  /// Drops the oldest problems that are neither saved nor in a list once there are more than `limit` of them.
  private func trim() {
    var unsaved = 0
    entries = entries.filter { entry in
      if entry.isSaved || entry.listID != nil { return true }
      unsaved += 1
      return unsaved <= limit
    }
  }

  // MARK: Notes and lists

  /// The longest note, in characters.
  static let noteLimit = 200
  /// The longest name of a list, in characters.
  static let listNameLimit = 60

  /// Sets the note of a problem to `note`, trimmed and cut to `noteLimit`; no text takes the note away.
  func setNote(_ note: String?, of id: HistoryEntry.ID) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    entries[index].note = Self.cleaned(note, limit: Self.noteLimit)
    changed()
  }

  /// Puts a problem in a list, which also saves it, or takes it out of its list with `nil` (it stays saved).
  func assign(_ id: HistoryEntry.ID, to listID: HistoryList.ID?) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    if let listID {
      guard lists.contains(where: { $0.id == listID }) else { return }
      entries[index].isSaved = true
    }
    entries[index].listID = listID
    changed()
  }

  /// Makes a list, or returns the one that already has this name (the case does not count). `nil` if the name is empty.
  @discardableResult
  func createList(named name: String) -> HistoryList? {
    guard let name = Self.cleaned(name, limit: Self.listNameLimit) else { return nil }
    if let existing = lists.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return existing }
    let list = HistoryList(name: name)
    lists.append(list)
    changed()
    return list
  }

  /// Renames a list; the same name as another list, or no name, changes nothing and gives `false`.
  @discardableResult
  func renameList(_ id: HistoryList.ID, to name: String) -> Bool {
    guard let index = lists.firstIndex(where: { $0.id == id }), let name = Self.cleaned(name, limit: Self.listNameLimit)
    else { return false }
    if lists.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return false }
    lists[index].name = name
    changed()
    return true
  }

  /// Removes a list. Its problems stay, saved, with no list.
  func deleteList(_ id: HistoryList.ID) {
    lists.removeAll { $0.id == id }
    for index in entries.indices where entries[index].listID == id { entries[index].listID = nil }
    changed()
  }

  func list(_ id: HistoryList.ID?) -> HistoryList? { id.flatMap { id in lists.first { $0.id == id } } }

  /// The count of problems in each list.
  func count(in list: HistoryList.ID) -> Int { entries.filter { $0.listID == list }.count }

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
      if let listID = filter.listID, entry.listID != listID { return false }
      if terms.isEmpty { return true }
      let fields = searchFields(of: entry)
      // Each word has to be found in a field; a word is never found across the end of one field and the start of the next.
      return terms.allSatisfy { term in fields.contains { $0.contains(term) } }
    }
  }

  /// What search looks in, each field on its own and normalised: the problem line by line, in two forms, the answers, the
  /// note and the name of the list.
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
    if let name = list(entry.listID)?.name { parts.append(name) }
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
      lists = file.lists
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

  /// Gives a problem that has no kind its kind, and takes a list that is gone out of the problems that named it.
  private func repair() {
    let ids = Set(lists.map(\.id))
    for index in entries.indices {
      if entries[index].kind == nil {
        entries[index].kind = HistoryKind.of(text: entries[index].text, isGraphOnly: entries[index].isGraphOnly)
      }
      if let listID = entries[index].listID, !ids.contains(listID) { entries[index].listID = nil }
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
    guard let data = try? HistoryFile(entries: entries, lists: lists).encoded() else { return }
    try? data.write(to: fileURL, options: .atomic)
  }

  // MARK: Backup

  /// The whole history, lists and notes included, as one file that `importBackup` reads.
  func exportBackup() throws -> Data { try HistoryFile(entries: entries, lists: lists).encoded(pretty: true) }

  /// Adds what is in a file made by `exportBackup` (or by version 1 of the app) to the history. A problem that is already there,
  /// by its text, stays as it is, with the later date, a star it has in either, and the note and the list of whichever has one
  /// (this history's first). A list is matched by its name, and made when there is none. Nothing is removed.
  @discardableResult
  func importBackup(_ data: Data) throws(HistoryImportError) -> HistoryImportResult {
    if data.count > HistoryFile.sizeLimit { throw .tooLarge }
    let incoming: HistoryFile
    switch HistoryFile.read(data) {
    case .current(let file): incoming = file
    case .legacy(let old): incoming = HistoryFile(entries: old, lists: [])
    case .newer: throw .newerVersion
    case .unreadable: throw .notAHistory
    }
    if incoming.entries.count > HistoryFile.entryLimit { throw .tooLarge }

    var result = HistoryImportResult()
    var listIDs: [HistoryList.ID: HistoryList.ID] = [:]
    for list in incoming.lists {
      guard let name = Self.cleaned(list.name, limit: Self.listNameLimit) else { continue }
      if let existing = lists.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
        listIDs[list.id] = existing.id
      } else {
        lists.append(HistoryList(name: name))
        listIDs[list.id] = lists[lists.count - 1].id
        result.listsAdded += 1
      }
    }

    var addedIDs: Set<HistoryEntry.ID> = []
    let known = Set(entries.map(\.id))
    for var entry in incoming.entries {
      entry.note = Self.cleaned(entry.note, limit: Self.noteLimit)
      entry.listID = entry.listID.flatMap { listIDs[$0] }
      if entry.listID != nil { entry.isSaved = true }
      let text = entry.text
      if let index = entries.firstIndex(where: { $0.text == text }) {
        entries[index].date = max(entries[index].date, entry.date)
        entries[index].isSaved = entries[index].isSaved || entry.isSaved
        entries[index].note = entries[index].note ?? entry.note
        entries[index].listID = entries[index].listID ?? entry.listID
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
