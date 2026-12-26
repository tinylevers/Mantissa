import MantissaCore
import XCTest

@testable import Mantissa

/// The history's kinds, notes, folders, search and filters, its file format and its backup.
@MainActor
final class HistoryOrganisationTests: XCTestCase {
  // MARK: Helpers

  /// What the editor makes of `text` when it is typed or pasted, which is what the history keeps.
  private func nodes(_ text: String) -> [MathNode] {
    var editor = MathEditor()
    XCTAssertTrue(editor.paste(text), text)
    return editor.lines[0]
  }

  private func lines(_ text: String) -> [[MathNode]] { [nodes(text)] }

  /// A file in a folder of its own, so that what the store sets aside beside it is found and removed with it.
  private func temporaryFile() -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("history-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent("history.json")
  }

  private func remove(_ file: URL) { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

  private func sibling(_ name: String, of file: URL) -> URL {
    file.deletingLastPathComponent().appendingPathComponent(name)
  }

  /// Records `problem` with its answer, `seconds` after the start of 1970 (so that the order is known).
  private func record(
    _ store: HistoryStore, _ problem: String, exact: String? = nil, decimal: String? = nil, at seconds: Double
  ) {
    store.record(
      lines: lines(problem), exact: exact.map(nodes) ?? [], decimal: decimal.map(nodes),
      date: Date(timeIntervalSince1970: seconds))
  }

  /// The text the history keeps for `problem` once the editor has read it: `x^2-4` becomes `x^(2)−4`.
  private func key(_ problem: String) -> String { MathEditor(lines: lines(problem)).text }

  private func entry(_ store: HistoryStore, _ problem: String) throws -> HistoryEntry {
    try XCTUnwrap(store.entries.first { $0.text == key(problem) }, problem)
  }

  /// The problems the tests write, so that a result can be compared with them as they were written.
  private static let written = [
    "2+3", "x^2-5x+6=0", "sin(30°)", "int(x^2,x)", "det([[1,2],[3,4]])", "mean(1,2,3,4)", "gcd(12,18)", "sin(x)",
  ]

  /// A history that has one problem of each kind, oldest first as the numbers say.
  private func sampleStore(file: URL? = nil) -> HistoryStore {
    let store = HistoryStore(fileURL: file)
    record(store, "2+3", exact: "5", at: 100)
    record(store, "x^2-5x+6=0", exact: "x=2, x=3", at: 200)
    record(store, "sin(30°)", exact: "1/2", decimal: "0.5", at: 300)
    record(store, "int(x^2,x)", exact: "x^3/3+C", at: 400)
    record(store, "det([[1,2],[3,4]])", exact: "-2", at: 500)
    record(store, "mean(1,2,3,4)", exact: "5/2", decimal: "2.5", at: 600)
    record(store, "gcd(12,18)", exact: "6", at: 700)
    record(store, "sin(x)", at: 800)  // only drawn
    return store
  }

  private func texts(_ store: HistoryStore, _ filter: HistoryFilter) -> [String] {
    store.entries(matching: filter).map { entry in Self.written.first { key($0) == entry.text } ?? entry.text }
  }

  // MARK: Kinds

  func testEveryProblemIsRecordedWithItsKind() throws {
    let store = sampleStore()
    var kinds: [String: HistoryKind?] = [:]
    for problem in Self.written { kinds[problem] = try entry(store, problem).kind }
    XCTAssertEqual(kinds["2+3"], .arithmetic)
    XCTAssertEqual(kinds["x^2-5x+6=0"], .algebra)
    XCTAssertEqual(kinds["sin(30°)"], .functions)
    XCTAssertEqual(kinds["int(x^2,x)"], .calculus)
    XCTAssertEqual(kinds["det([[1,2],[3,4]])"], .matrices)
    XCTAssertEqual(kinds["mean(1,2,3,4)"], .statistics)
    XCTAssertEqual(kinds["gcd(12,18)"], .numberTheory)
    XCTAssertEqual(kinds["sin(x)"], .graph)
  }

  func testEveryKindHasWordsInEnglishAndJapanese() {
    for kind in HistoryKind.allCases {
      Localizer.bundle = AppLanguage.english.bundle
      let english = kind.name
      Localizer.bundle = AppLanguage.japanese.bundle
      let japanese = kind.name
      XCTAssertNotEqual(english, japanese, kind.rawValue)
    }
    Localizer.bundle = AppLanguage.system.bundle
  }

  // MARK: The file

  func testAVersion1FileIsReadWithItsKindsAndTheOldBytesAreKeptBesideTheNewFile() throws {
    let file = temporaryFile()
    defer { remove(file) }
    // What 1.1.1 wrote: an array of problems that have no kind, note or list (the fields are left out when empty).
    var old = [
      HistoryEntry(
        date: Date(timeIntervalSince1970: 1_700_000_000), lines: lines("x^2-4=0"), exact: nodes("x=2, x=-2"),
        decimal: nil),
      HistoryEntry(
        date: Date(timeIntervalSince1970: 1_700_000_100), lines: lines("1/3"), exact: [], decimal: nodes("0.333")),
    ]
    old[1].isSaved = true
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let bytes = try encoder.encode(old)
    try bytes.write(to: file)
    let keys = try XCTUnwrap(try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]])
    XCTAssertEqual(
      Set(keys[0].keys), ["id", "date", "lines", "exact", "isSaved"], "version 1 has no kind, note or list")

    let store = HistoryStore(fileURL: file)
    XCTAssertEqual(store.entries.map(\.id), old.map(\.id))
    XCTAssertEqual(store.entries.map(\.isSaved), [false, true])
    XCTAssertEqual(store.entries.map(\.kind), [.algebra, .arithmetic])
    XCTAssertTrue(store.folders.isEmpty)
    // Nothing is written until something changes.
    XCTAssertEqual(try Data(contentsOf: file), bytes)
    XCTAssertFalse(FileManager.default.fileExists(atPath: sibling("history-v1.json", of: file).path))

    store.toggleSaved(store.entries[0].id)
    XCTAssertEqual(try Data(contentsOf: sibling("history-v1.json", of: file)), bytes)
    let file2 = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    XCTAssertEqual(file2["version"] as? Int, 2)

    // The copy is made once: a later write does not replace it.
    store.toggleSaved(store.entries[0].id)
    XCTAssertEqual(try Data(contentsOf: sibling("history-v1.json", of: file)), bytes)
  }

  func testKindsNotesAndFoldersAreKeptBetweenLaunches() throws {
    let file = temporaryFile()
    defer { remove(file) }
    let first = sampleStore(file: file)
    let list = try XCTUnwrap(first.createFolder(named: "Exam 1"))
    let target = try entry(first, "gcd(12,18)")
    first.assign(target.id, to: list.id)
    first.setNote("check the sign", of: target.id)

    let second = HistoryStore(fileURL: file)
    XCTAssertEqual(second.folders, first.folders)
    XCTAssertEqual(second.entries.map(\.kind), first.entries.map(\.kind))
    let again = try entry(second, "gcd(12,18)")
    XCTAssertEqual(again.folderID, list.id)
    XCTAssertEqual(again.note, "check the sign")
    XCTAssertFalse(again.isSaved, "a folder keeps a problem without a star")
  }

  func testAFileThatCannotBeReadIsSetAsideNeverWrittenOver() throws {
    let file = temporaryFile()
    defer { remove(file) }
    let junk = Data("{ this is not a history".utf8)
    try junk.write(to: file)
    let store = HistoryStore(fileURL: file)
    XCTAssertTrue(store.entries.isEmpty)
    XCTAssertEqual(try Data(contentsOf: sibling("history-unreadable.json", of: file)), junk)
    record(store, "1+1", exact: "2", at: 1)
    XCTAssertEqual(HistoryStore(fileURL: file).entries.map(\.text), ["1+1"])
    XCTAssertEqual(try Data(contentsOf: sibling("history-unreadable.json", of: file)), junk)
  }

  func testAFileFromANewerVersionIsSetAsideToo() throws {
    let file = temporaryFile()
    defer { remove(file) }
    let future = Data(#"{"version": 9, "entries": [], "lists": [], "somethingNew": true}"#.utf8)
    try future.write(to: file)
    XCTAssertTrue(HistoryStore(fileURL: file).entries.isEmpty)
    XCTAssertEqual(try Data(contentsOf: sibling("history-from-a-newer-version.json", of: file)), future)
  }

  func testAListThatIsGoneIsTakenOutOfTheProblemsThatNamedIt() throws {
    let file = temporaryFile()
    defer { remove(file) }
    var lonely = HistoryEntry(
      date: Date(timeIntervalSince1970: 5), lines: lines("1+1"), exact: nodes("2"), decimal: nil)
    lonely.folderID = UUID()
    lonely.kind = .arithmetic
    try HistoryFile(entries: [lonely], folders: []).encoded().write(to: file)
    XCTAssertNil(HistoryStore(fileURL: file).entries[0].folderID)
  }

  // MARK: Lists and notes

  func testListNamesAreCleanedAndNotRepeated() throws {
    let store = HistoryStore(fileURL: nil)
    XCTAssertNil(store.createFolder(named: "   "))
    let exam = try XCTUnwrap(store.createFolder(named: "  Exam 1 "))
    XCTAssertEqual(exam.name, "Exam 1")
    XCTAssertEqual(store.createFolder(named: "exam 1")?.id, exam.id, "the case does not make another list")
    XCTAssertEqual(store.folders.count, 1)
    let long = try XCTUnwrap(store.createFolder(named: String(repeating: "a", count: 100)))
    XCTAssertEqual(long.name.count, HistoryStore.folderNameLimit)
  }

  func testRenamingAList() throws {
    let store = HistoryStore(fileURL: nil)
    let first = try XCTUnwrap(store.createFolder(named: "Lab"))
    let second = try XCTUnwrap(store.createFolder(named: "Exam"))
    XCTAssertTrue(store.renameFolder(first.id, to: "Lab 3"))
    XCTAssertEqual(store.folder(first.id)?.name, "Lab 3")
    XCTAssertFalse(store.renameFolder(first.id, to: "EXAM"), "another list has this name")
    XCTAssertFalse(store.renameFolder(first.id, to: " "))
    XCTAssertFalse(store.renameFolder(UUID(), to: "Nobody"))
    XCTAssertEqual(store.folder(first.id)?.name, "Lab 3")
    XCTAssertEqual(store.folder(second.id)?.name, "Exam")
  }

  func testDeletingAFolderMovesItsProblemsToTempAndSavesThem() throws {
    let store = sampleStore()
    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    let target = try entry(store, "x^2-5x+6=0")
    XCTAssertFalse(target.isSaved)
    store.assign(target.id, to: list.id)
    XCTAssertFalse(try entry(store, "x^2-5x+6=0").isSaved, "a folder is not a star")
    XCTAssertEqual(store.count(in: list.id), 1)
    store.assign(target.id, to: UUID())  // a list that does not exist changes nothing
    XCTAssertEqual(try entry(store, "x^2-5x+6=0").folderID, list.id)

    store.deleteFolder(list.id)
    let kept = try entry(store, "x^2-5x+6=0")
    XCTAssertNil(kept.folderID)
    XCTAssertTrue(kept.isSaved, "it stays saved")
    XCTAssertTrue(store.folders.isEmpty)
  }

  func testTakingAProblemOutOfItsFolderSavesIt() throws {
    let store = sampleStore()
    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    let target = try entry(store, "2+3")
    store.assign(target.id, to: list.id)
    store.assign(target.id, to: nil)
    let after = try entry(store, "2+3")
    XCTAssertNil(after.folderID)
    XCTAssertTrue(after.isSaved)
  }

  func testNotesAreCleanedAndCut() throws {
    let store = sampleStore()
    let target = try entry(store, "2+3")
    store.setNote("  first line\nsecond line  ", of: target.id)
    XCTAssertEqual(try entry(store, "2+3").note, "first line second line")
    store.setNote(String(repeating: "n", count: 500), of: target.id)
    XCTAssertEqual(try entry(store, "2+3").note?.count, HistoryStore.noteLimit)
    store.setNote("   ", of: target.id)
    XCTAssertNil(try entry(store, "2+3").note)
    store.setNote("anything", of: UUID())  // no such problem: nothing happens
  }

  func testProblemsInAFolderSurviveTheLimitAndClearing() throws {
    let store = HistoryStore(fileURL: nil, limit: 2)
    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    record(store, "1+1", exact: "2", at: 1)
    store.assign(try entry(store, "1+1").id, to: list.id)
    for n in 2...6 { record(store, "\(n)+\(n)", exact: "\(2 * n)", at: Double(n)) }
    // Two unsaved problems fit, and the one in a list stays however old it is.
    XCTAssertEqual(store.entries.map(\.text), ["6+6", "5+5", "1+1"])
    store.clear()
    XCTAssertEqual(store.entries.map(\.text), ["1+1"])
    XCTAssertEqual(store.folders.count, 1, "the list stays")
  }

  func testRecordingAProblemAgainKeepsItsNoteListAndStar() throws {
    let store = HistoryStore(fileURL: nil)
    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    record(store, "3+3", exact: "6", at: 1)
    let id = try entry(store, "3+3").id
    store.assign(id, to: list.id)
    store.setNote("careful", of: id)
    record(store, "3+3", exact: "6", at: 99)
    XCTAssertEqual(store.entries.count, 1)
    let again = try entry(store, "3+3")
    XCTAssertEqual(again.id, id)
    XCTAssertEqual(again.folderID, list.id)
    XCTAssertEqual(again.note, "careful")
    XCTAssertFalse(again.isSaved)
    XCTAssertEqual(again.date, Date(timeIntervalSince1970: 99))
  }

  // MARK: Working in a folder

  private func record(_ store: HistoryStore, _ problem: String, into folder: HistoryFolder?, at seconds: Double) {
    store.record(
      lines: lines(problem), exact: [], decimal: nil, folder: folder?.id, date: Date(timeIntervalSince1970: seconds))
  }

  private func places(_ store: HistoryStore) -> [String] {
    store.entries.map { "\($0.text) \(store.folder($0.folderID)?.name ?? "temp")" }
  }

  func testWorkingInAFolderPutsProblemsThereAndMovesThemOutOfTemp() throws {
    let store = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    record(store, "1+1", into: nil, at: 1)
    record(store, "2+2", into: lab, at: 2)
    record(store, "1+1", into: lab, at: 3)
    XCTAssertEqual(places(store), ["1+1 Lab", "2+2 Lab"])
  }

  func testAProblemInAnotherFolderStaysThereAndTheCurrentOneGetsItsOwn() throws {
    let store = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    let exam = try XCTUnwrap(store.createFolder(named: "Exam"))
    record(store, "1+1", into: exam, at: 1)
    record(store, "1+1", into: lab, at: 2)
    XCTAssertEqual(places(store), ["1+1 Lab", "1+1 Exam"])
    XCTAssertNotEqual(store.entries[0].id, store.entries[1].id)
    record(store, "1+1", into: exam, at: 3)
    XCTAssertEqual(places(store), ["1+1 Exam", "1+1 Lab"])
  }

  func testWorkingInTempTakesNothingOutOfAFolder() throws {
    let store = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    record(store, "1+1", into: lab, at: 1)
    record(store, "3+3", into: nil, at: 2)
    record(store, "1+1", into: nil, at: 3)
    XCTAssertEqual(places(store), ["1+1 Lab", "3+3 temp"])
  }

  func testAFolderThatIsGoneCountsAsTemp() throws {
    let store = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    store.deleteFolder(lab.id)
    record(store, "1+1", into: lab, at: 1)
    XCTAssertEqual(places(store), ["1+1 temp"])
  }

  func testTheTempFilterShowsWhatIsInNoFolder() throws {
    let store = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    record(store, "1+1", into: lab, at: 1)
    record(store, "3+3", into: nil, at: 2)
    XCTAssertEqual(store.entries(matching: HistoryFilter(folder: .temp)).map(\.text), ["3+3"])
    XCTAssertEqual(store.entries(matching: HistoryFilter(folder: .folder(lab.id))).map(\.text), ["1+1"])
    XCTAssertTrue(HistoryFilter(folder: .temp).isActive)
  }

  func testAnImportKeepsTheSameProblemInTwoFoldersAsTwo() throws {
    let source = HistoryStore(fileURL: nil)
    let lab = try XCTUnwrap(source.createFolder(named: "Lab"))
    let exam = try XCTUnwrap(source.createFolder(named: "Exam"))
    record(source, "1+1", into: lab, at: 1)
    record(source, "1+1", into: exam, at: 2)
    let target = HistoryStore(fileURL: nil)
    try target.importBackup(try source.exportBackup())
    XCTAssertEqual(places(target), ["1+1 Exam", "1+1 Lab"])
    try target.importBackup(try source.exportBackup())
    XCTAssertEqual(target.entries.count, 2)
  }

  func testNoFolderCanBeCalledTemp() throws {
    let store = sampleStore()
    XCTAssertNil(store.createFolder(named: " Temp "))
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    XCTAssertFalse(store.renameFolder(lab.id, to: "TEMP"))
    XCTAssertEqual(store.folders.map(\.name), ["Lab"])
    XCTAssertTrue(HistoryStore.isTempName("temp"))
    XCTAssertFalse(HistoryStore.isTempName("temp 2"))
  }

  func testTheFileStillCallsFoldersLists() throws {
    let store = sampleStore()
    let lab = try XCTUnwrap(store.createFolder(named: "Lab"))
    store.assign(try entry(store, "2+3").id, to: lab.id)
    let text = try XCTUnwrap(String(data: store.exportBackup(), encoding: .utf8))
    XCTAssertTrue(text.contains("\"lists\" : ["))
    XCTAssertTrue(text.contains("\"listID\" : \""))
    XCTAssertFalse(text.contains("folder"), "an older version reads the same keys")
  }

  // MARK: Searching and filtering

  func testAnEmptyFilterShowsEverythingNewestFirst() {
    let store = sampleStore()
    XCTAssertFalse(HistoryFilter().isActive)
    XCTAssertEqual(texts(store, HistoryFilter()).first, "sin(x)")
    XCTAssertEqual(texts(store, HistoryFilter()).count, 8)
    XCTAssertFalse(HistoryFilter(text: "  ").isActive)
  }

  func testSearchFindsTheProblemTheAnswersAndTheNote() throws {
    let store = sampleStore()
    // The problem.
    XCTAssertEqual(texts(store, HistoryFilter(text: "gcd")), ["gcd(12,18)"])
    // An exact answer, and a decimal one: the decimal is only in the entries that have one.
    XCTAssertEqual(texts(store, HistoryFilter(text: "x^3")), ["int(x^2,x)"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "0.5")), ["sin(30°)"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "2.5")), ["mean(1,2,3,4)"])
    // The note.
    store.setNote("check the sign", of: try entry(store, "2+3").id)
    XCTAssertEqual(texts(store, HistoryFilter(text: "SIGN")), ["2+3"])
  }

  func testSearchWordsMustAllBeFoundAndSpacesDoNotMatter() {
    let store = sampleStore()
    XCTAssertEqual(texts(store, HistoryFilter(text: "int x^2")), ["int(x^2,x)"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "x ^ 2 - 5")), ["x^2-5x+6=0"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "int mean")), [])
    XCTAssertEqual(texts(store, HistoryFilter(text: "ＧＣＤ")), [], "full-width letters are other characters")
  }

  func testSearchReadsTheSignsOfTheAnswersAsTheKeysWriteThem() {
    XCTAssertEqual(HistorySearch.normalized("x − 2 ÷ 3 × 4"), "x-2/3*4")
    XCTAssertEqual(HistorySearch.normalized("x^(2)"), "x^2", "a typed power and a searched one meet")
    XCTAssertEqual(HistorySearch.normalized("x²"), "x^2")
    XCTAssertEqual(HistorySearch.terms(of: "  a   B  "), ["a", "b"])
    XCTAssertEqual(HistorySearch.terms(of: "   "), [])
  }

  /// A regression test of 1.2.0: the history kept `x*x−5=0` for what is shown as `xx − 5 = 0`, and searched only that.
  func testSearchFindsLettersInARowAsTheyAreShownAndAsTheParserWritesThem() {
    let store = HistoryStore(fileURL: nil)
    record(store, "xx-5=0", exact: "x=-2, x=2", at: 100)
    record(store, "2+3", exact: "5", at: 200)
    let problem = key("xx-5=0")
    XCTAssertTrue(problem.contains("*"), "the parser's text has a sign between the letters: \(problem)")
    func found(_ text: String) -> [String] { store.entries(matching: HistoryFilter(text: text)).map(\.text) }
    XCTAssertEqual(found("xx"), [problem], "what is on the screen")
    XCTAssertEqual(found("XX-5"), [problem], "with the sign, without case")
    XCTAssertEqual(found("x*x"), [problem], "what the parser reads")
    XCTAssertEqual(found("xx - 5 = 0"), [problem], "all of it, with spaces")
    XCTAssertEqual(found("x x"), [problem], "two words")
    XCTAssertEqual(found("xxx"), [])
  }

  /// A regression test of 1.2.0: the problem, the answer, the note and the list were joined and the spaces taken out, so a
  /// word could be found across the end of one and the start of the next (`int(x^2,x)` and `x^3/3+C` made `…,xx^3…`).
  func testSearchDoesNotFindAWordAcrossTwoFields() throws {
    let store = sampleStore()
    XCTAssertEqual(texts(store, HistoryFilter(text: "xx")), [], "the end of the integral and the start of its answer")
    XCTAssertEqual(texts(store, HistoryFilter(text: ",xx")), [])
    XCTAssertEqual(texts(store, HistoryFilter(text: "x^2,x")), ["int(x^2,x)"], "inside one field it is found")
    XCTAssertEqual(texts(store, HistoryFilter(text: "x^3/3")), ["int(x^2,x)"])

    // The problem and its answer (`2+3` and `5`), the answer and the note, the note and the list.
    let id = try entry(store, "2+3").id
    store.setNote("7", of: id)
    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    store.assign(id, to: list.id)
    XCTAssertEqual(texts(store, HistoryFilter(text: "35")), [], "problem and answer")
    XCTAssertEqual(texts(store, HistoryFilter(text: "57")), [], "answer and note")
    XCTAssertEqual(texts(store, HistoryFilter(text: "7exam")), [], "note and list")
    // Each of them is found on its own, and words may be in different fields: all must be found, not in the same one.
    for word in ["2+3", "5", "7", "exam"] {
      XCTAssertEqual(texts(store, HistoryFilter(text: word)).contains("2+3"), true, word)
    }
    XCTAssertEqual(texts(store, HistoryFilter(text: "2+3 exam 7")), ["2+3"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "2+3 gcd")), [])

    // The lines of a system of equations are fields of their own too (`x+y=3` and `x−y=1` do not make `3x`).
    store.record(
      lines: [nodes("x+y=3"), nodes("x-y=1")], exact: nodes("x=2, y=1"), decimal: nil,
      date: Date(timeIntervalSince1970: 900))
    XCTAssertEqual(store.entries(matching: HistoryFilter(text: "3x")).count, 0)
    XCTAssertEqual(store.entries(matching: HistoryFilter(text: "x-y=1")).count, 1)
  }

  func testKindSavedAndFolderNarrowTheHistoryAndCombine() throws {
    let store = sampleStore()
    XCTAssertEqual(texts(store, HistoryFilter(kind: .calculus)), ["int(x^2,x)"])
    XCTAssertEqual(texts(store, HistoryFilter(kind: .graph)), ["sin(x)"])
    XCTAssertEqual(texts(store, HistoryFilter(kind: .functions)), ["sin(30°)"])

    store.toggleSaved(try entry(store, "sin(30°)").id)
    XCTAssertEqual(texts(store, HistoryFilter(savedOnly: true)), ["sin(30°)"])
    // Combined: both must hold.
    XCTAssertEqual(texts(store, HistoryFilter(kind: .functions, savedOnly: true)), ["sin(30°)"])
    XCTAssertEqual(texts(store, HistoryFilter(kind: .calculus, savedOnly: true)), [])
    XCTAssertEqual(texts(store, HistoryFilter(text: "sin")), ["sin(x)", "sin(30°)"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "sin", kind: .functions)), ["sin(30°)"])

    let list = try XCTUnwrap(store.createFolder(named: "Exam 1"))
    store.assign(try entry(store, "x^2-5x+6=0").id, to: list.id)
    XCTAssertEqual(texts(store, HistoryFilter(folder: .folder(list.id))), ["x^2-5x+6=0"])
    XCTAssertEqual(texts(store, HistoryFilter(text: "exam")), ["x^2-5x+6=0"], "the name of the list is searched")
    XCTAssertEqual(texts(store, HistoryFilter(kind: .algebra, folder: .folder(list.id))), ["x^2-5x+6=0"])
    XCTAssertEqual(texts(store, HistoryFilter(kind: .calculus, folder: .folder(list.id))), [])
  }

  func testSearchSeesAChangeToTheNoteAtOnce() throws {
    let store = sampleStore()
    let id = try entry(store, "2+3").id
    XCTAssertEqual(texts(store, HistoryFilter(text: "wow")), [])
    store.setNote("wow", of: id)
    XCTAssertEqual(texts(store, HistoryFilter(text: "wow")), ["2+3"])
    store.setNote(nil, of: id)
    XCTAssertEqual(texts(store, HistoryFilter(text: "wow")), [])
  }

  // MARK: Sharing

  func testAProblemIsSharedAsALineOfText() throws {
    let store = sampleStore()
    XCTAssertEqual(try entry(store, "2+3").shareLine(), "2+3 → 5")
    XCTAssertEqual(
      try entry(store, "x^2-5x+6=0").shareLine(), key("x^2-5x+6=0") + " → " + nodes("x=2, x=3").plainText)
    store.setNote("check", of: try entry(store, "2+3").id)
    XCTAssertEqual(try entry(store, "2+3").shareLine(), "2+3 → 5 — check")
    Localizer.bundle = AppLanguage.english.bundle
    XCTAssertEqual(try entry(store, "sin(x)").shareLine(), key("sin(x)") + " (Graph)")
    Localizer.bundle = AppLanguage.system.bundle
  }

  func testSeveralProblemsAreSharedUnderATitle() {
    let store = sampleStore()
    let shown = store.entries(matching: HistoryFilter(kind: .arithmetic))
    XCTAssertEqual(store.shareText(of: shown, title: "Exam 1"), "Exam 1\n\n2+3 → 5")
    XCTAssertEqual(store.shareText(of: shown), "2+3 → 5")
  }

  // MARK: The backup

  func testABackupGoesIntoAnEmptyHistoryAsItWas() throws {
    let source = sampleStore()
    let list = try XCTUnwrap(source.createFolder(named: "Exam 1"))
    source.assign(try entry(source, "gcd(12,18)").id, to: list.id)
    source.setNote("careful", of: try entry(source, "gcd(12,18)").id)
    let data = try source.exportBackup()

    let target = HistoryStore(fileURL: nil)
    let result = try target.importBackup(data)
    XCTAssertEqual(result, HistoryImportResult(added: 8, alreadyThere: 0, foldersAdded: 1))
    XCTAssertEqual(target.entries.map(\.text), source.entries.map(\.text))
    XCTAssertEqual(target.entries.map(\.date), source.entries.map(\.date))
    XCTAssertEqual(target.folders.map(\.name), ["Exam 1"])
    let imported = try entry(target, "gcd(12,18)")
    XCTAssertEqual(imported.note, "careful")
    XCTAssertEqual(target.folder(imported.folderID)?.name, "Exam 1")
    XCTAssertFalse(imported.isSaved)
  }

  func testAnExportIsReadableJSONThatNamesItsVersion() throws {
    let text = try XCTUnwrap(String(data: sampleStore().exportBackup(), encoding: .utf8))
    XCTAssertTrue(text.contains("\"version\" : 2"))
    XCTAssertFalse(text.contains("/Users/"))
  }

  func testImportingMergesAndNeverRemoves() throws {
    let incoming = HistoryStore(fileURL: nil)
    record(incoming, "1+1", exact: "2", at: 500)  // also here, later than here
    record(incoming, "9+9", exact: "18", at: 50)  // only there
    let theirs = try XCTUnwrap(incoming.createFolder(named: "exam 1"))
    incoming.assign(try entry(incoming, "1+1").id, to: theirs.id)
    incoming.setNote("their note", of: try entry(incoming, "1+1").id)
    incoming.toggleSaved(try entry(incoming, "9+9").id)

    let store = HistoryStore(fileURL: nil)
    record(store, "1+1", exact: "2", at: 100)
    record(store, "4+4", exact: "8", at: 200)  // only here
    let mine = try XCTUnwrap(store.createFolder(named: "Exam 1"))  // the same name, in another case
    store.setNote("my note", of: try entry(store, "4+4").id)
    let hereBefore = try entry(store, "1+1")

    let result = try store.importBackup(try incoming.exportBackup())
    XCTAssertEqual(result, HistoryImportResult(added: 1, alreadyThere: 1, foldersAdded: 0))
    XCTAssertEqual(store.entries.map(\.text), ["1+1", "4+4", "9+9"], "newest first, nothing removed")
    XCTAssertEqual(store.folders.map(\.id), [mine.id], "a list is matched by its name")

    let merged = try entry(store, "1+1")
    XCTAssertEqual(merged.id, hereBefore.id, "the problem that was here keeps its identity")
    XCTAssertEqual(merged.date, Date(timeIntervalSince1970: 500), "the later date")
    XCTAssertEqual(merged.note, "their note", "this history had no note, so the incoming one is taken")
    XCTAssertEqual(merged.folderID, mine.id)
    XCTAssertFalse(merged.isSaved, "neither side had starred it")
    XCTAssertEqual(try entry(store, "4+4").note, "my note")
    XCTAssertTrue(try entry(store, "9+9").isSaved)

    // The same file again changes nothing that matters.
    let again = try store.importBackup(try incoming.exportBackup())
    XCTAssertEqual(again, HistoryImportResult(added: 0, alreadyThere: 2, foldersAdded: 0))
    XCTAssertEqual(store.entries.count, 3)
  }

  func testAnImportKeepsAnotherPersonsOwnNoteWhenBothHaveOne() throws {
    let incoming = HistoryStore(fileURL: nil)
    record(incoming, "1+1", exact: "2", at: 10)
    incoming.setNote("theirs", of: try entry(incoming, "1+1").id)
    let store = HistoryStore(fileURL: nil)
    record(store, "1+1", exact: "2", at: 10)
    store.setNote("mine", of: try entry(store, "1+1").id)
    try store.importBackup(try incoming.exportBackup())
    XCTAssertEqual(try entry(store, "1+1").note, "mine")
  }

  func testAnImportNewListsAreMadeAndCounted() throws {
    let incoming = HistoryStore(fileURL: nil)
    record(incoming, "1+1", exact: "2", at: 10)
    let lab = try XCTUnwrap(incoming.createFolder(named: "Lab"))
    incoming.assign(try entry(incoming, "1+1").id, to: lab.id)
    _ = incoming.createFolder(named: "Empty")
    let store = HistoryStore(fileURL: nil)
    let result = try store.importBackup(try incoming.exportBackup())
    XCTAssertEqual(result.foldersAdded, 2)
    XCTAssertEqual(Set(store.folders.map(\.name)), ["Lab", "Empty"])
  }

  func testAVersion1FileCanBeImported() throws {
    let old = [HistoryEntry(date: Date(timeIntervalSince1970: 7), lines: lines("2+2"), exact: nodes("4"), decimal: nil)]
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let store = HistoryStore(fileURL: nil)
    let result = try store.importBackup(try encoder.encode(old))
    XCTAssertEqual(result, HistoryImportResult(added: 1, alreadyThere: 0, foldersAdded: 0))
    XCTAssertEqual(store.entries[0].kind, .arithmetic)
  }

  func testWhatCannotBeImportedIsRefusedAndChangesNothing() throws {
    let store = sampleStore()
    let before = store.entries
    XCTAssertThrowsError(try store.importBackup(Data("not json".utf8))) {
      XCTAssertEqual($0 as? HistoryImportError, .notAHistory)
    }
    XCTAssertThrowsError(try store.importBackup(Data("[1, 2, 3]".utf8))) {
      XCTAssertEqual($0 as? HistoryImportError, .notAHistory)
    }
    XCTAssertThrowsError(try store.importBackup(Data(#"{"version": 9, "entries": [], "lists": []}"#.utf8))) {
      XCTAssertEqual($0 as? HistoryImportError, .newerVersion)
    }
    XCTAssertThrowsError(try store.importBackup(Data(count: HistoryFile.sizeLimit + 1))) {
      XCTAssertEqual($0 as? HistoryImportError, .tooLarge)
    }
    XCTAssertEqual(store.entries, before)
    XCTAssertTrue(store.folders.isEmpty)
  }

  func testAnImportDoesNotPushTheHistoryPastItsLimit() throws {
    let incoming = HistoryStore(fileURL: nil)
    for n in 1...5 { record(incoming, "\(n)+\(n)", exact: "\(2 * n)", at: Double(n)) }
    let store = HistoryStore(fileURL: nil, limit: 3)
    let result = try store.importBackup(try incoming.exportBackup())
    XCTAssertEqual(store.entries.map(\.text), ["5+5", "4+4", "3+3"], "the oldest unsaved problems go")
    XCTAssertEqual(result.added, 3, "only what is still there is counted")
  }
}
