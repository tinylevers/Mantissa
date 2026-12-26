import MantissaCore
import SwiftUI
import UniformTypeIdentifiers

/// How the history is grouped: by the day it was worked out, or by the kind of calculation.
enum HistoryGrouping: String, CaseIterable, Identifiable {
  case day, kind
  var id: String { rawValue }

  var title: LocalizedStringKey {
    switch self {
    case .day: return "Day"
    case .kind: return "Kind"
    }
  }
}

/// The history in a sheet: the same screen as `HistoryColumn`, with a navigation bar.
struct HistoryView: View {
  var body: some View { HistoryScreen(isColumn: false) }
}

/// The history as a column beside the calculator, when the window is wide enough: the same screen, with a header of its own
/// instead of a sheet's bars.
struct HistoryColumn: View {
  var body: some View { HistoryScreen(isColumn: true) }
}

/// What a problem is when the person asks to edit it.
private struct EditTarget: Identifiable {
  let id: HistoryEntry.ID
}

/// What to tell the person about a file that was exported or imported.
private struct FileMessage: Identifiable {
  let id = UUID()
  var title: String
  var text: String
}

private struct HistoryScreen: View {
  let isColumn: Bool

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.windowControlsInset) private var controlsInset
  @AppStorage("historyGrouping") private var groupingName = HistoryGrouping.day.rawValue
  @State private var filter = HistoryFilter()
  @State private var editing: EditTarget?
  @State private var showsFolders = false
  @State private var confirmsClearing = false
  @State private var showsExporter = false
  @State private var backup = HistoryBackupDocument(data: Data())
  @State private var showsImporter = false
  @State private var message: FileMessage?

  private var grouping: HistoryGrouping { HistoryGrouping(rawValue: groupingName) ?? .day }
  private var store: HistoryStore { model.history }
  private var visible: [HistoryEntry] { store.entries(matching: filter) }

  var body: some View {
    Group {
      if isColumn { column } else { sheet }
    }
    .onAppear { showCurrentFolder() }
    .onChange(of: model.currentFolderID) { showCurrentFolder() }
    .onChange(of: store.folders) {
      if let id = filter.folder.folderID, store.folder(id) == nil { filter.folder = .all }
    }
    .sheet(item: $editing) { target in HistoryEntryEditor(entryID: target.id) }
    .sheet(isPresented: $showsFolders) { FoldersView() }
    .confirmationDialog("Clear the history?", isPresented: $confirmsClearing, titleVisibility: .visible) {
      Button("Clear history", role: .destructive) { store.clear() }
    } message: {
      Text("Saved problems and folders are kept.")
    }
    .fileExporter(
      isPresented: $showsExporter, document: backup, contentType: .json, defaultFilename: "Mantissa history"
    ) { result in
      if case .failure = result {
        message = FileMessage(title: Localizer.string("Could not save the file"), text: "")
      }
    }
    .background {
      // A view of its own: a view that has two file panels presents only one of them.
      Color.clear.fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { result in
        message = Self.importFile(result, into: store)
      }
    }
    .alert(
      message?.title ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } }),
      presenting: message
    ) { _ in
      Button("OK") {}
    } message: { message in
      Text(message.text)
    }
  }

  // MARK: The two shells

  /// The history opens on the folder that is being worked in; temp shows everything.
  private func showCurrentFolder() {
    filter.folder = model.currentFolderID.map(FolderFilter.folder) ?? .all
  }

  private var sheet: some View {
    NavigationStack {
      content
        .navigationTitle(Localizer.string("History"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) { menu }
          ToolbarItem(placement: .topBarTrailing) {
            Button("Done") { dismiss() }
          }
          ToolbarItem(placement: .bottomBar) {
            Button("Clear history", role: .destructive) { confirmsClearing = true }
              .disabled(store.entries.isEmpty)
          }
        }
    }
  }

  private var column: some View {
    VStack(spacing: 0) {
      HStack {
        Text("History").font(.headline)
        Spacer()
        menu
        Button {
          confirmsClearing = true
        } label: {
          Image(systemName: "trash").frame(width: 32, height: 32)
        }
        .accessibilityLabel("Clear history")
        .disabled(store.entries.isEmpty)
      }
      .buttonStyle(.plain)
      .padding(.leading, 16 + controlsInset)
      .padding(.trailing, 16)
      .frame(height: 48)
      content
    }
    .background(Color(.systemGroupedBackground))
  }

  // MARK: The menu

  /// Grouping, the folders, sharing, and the backup file.
  private var menu: some View {
    Menu {
      // A submenu that says what it is and what is chosen: the two words alone did not say what they were for.
      Picker("Group by", selection: $groupingName) {
        ForEach(HistoryGrouping.allCases) { Text($0.title).tag($0.rawValue) }
      }
      .pickerStyle(.menu)
      Button("Folders…", systemImage: "folder") { showsFolders = true }
      ShareLink(item: shareText, subject: Text("Mantissa history")) {
        Label("Share these problems", systemImage: "square.and.arrow.up")
      }
      .disabled(visible.isEmpty)
      Divider()
      Button("Export…", systemImage: "arrow.up.doc") { exportBackup() }
        .disabled(store.entries.isEmpty)
      Button("Import…", systemImage: "arrow.down.doc") { showsImporter = true }
    } label: {
      Image(systemName: "ellipsis.circle")
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel("More")
  }

  /// The problems that are shown, as text, under the name of the folder when the history is narrowed to one.
  private var shareText: String {
    let title = store.folder(filter.folder.folderID)?.name ?? Localizer.string("Mantissa history")
    return store.shareText(of: visible, title: title)
  }

  private func exportBackup() {
    guard let data = try? store.exportBackup() else {
      message = FileMessage(title: Localizer.string("Could not save the file"), text: "")
      return
    }
    backup = HistoryBackupDocument(data: data)
    showsExporter = true
  }

  /// Reads the file the person chose and adds it to the history, and says what came of it.
  private static func importFile(_ result: Result<URL, Error>, into store: HistoryStore) -> FileMessage {
    let failure = { (text: String) in FileMessage(title: Localizer.string("Could not import the file"), text: text) }
    guard case .success(let url) = result else { return failure("") }
    let opened = url.startAccessingSecurityScopedResource()
    defer { if opened { url.stopAccessingSecurityScopedResource() } }
    // At most one byte over the limit is read, which is enough to know that the file is too large.
    guard let handle = try? FileHandle(forReadingFrom: url),
      let data = try? handle.read(upToCount: HistoryFile.sizeLimit + 1)
    else { return failure(Localizer.string("The file could not be read.")) }
    try? handle.close()
    do {
      let result = try store.importBackup(data)
      return FileMessage(
        title: Localizer.string("Imported"),
        text: String(
          format: Localizer.string("%1$lld problems added, %2$lld were already in the history."),
          Int(result.added), Int(result.alreadyThere)))
    } catch {
      switch error {
      case .notAHistory: return failure(Localizer.string("This is not a history that Mantissa made."))
      case .newerVersion: return failure(Localizer.string("This file was made by a newer version of Mantissa."))
      case .tooLarge: return failure(Localizer.string("This file is too large."))
      }
    }
  }

  // MARK: The content

  private var content: some View {
    VStack(spacing: 0) {
      HistoryFilterBar(filter: $filter, shown: visible.count)
      rows
    }
  }

  @ViewBuilder private var rows: some View {
    let entries = visible
    if entries.isEmpty {
      emptyState
    } else {
      HistoryRows(entries: entries, grouping: grouping, edit: { editing = EditTarget(id: $0) })
    }
  }

  @ViewBuilder private var emptyState: some View {
    if store.entries.isEmpty {
      ContentUnavailableView(
        "No history yet", systemImage: "clock", description: Text("Problems you work out show up here."))
    } else if case .folder = filter.folder, filter == HistoryFilter(folder: filter.folder) {
      ContentUnavailableView(
        "Nothing in this folder yet", systemImage: "folder",
        description: Text("Problems you work out while this folder is chosen are kept here."))
    } else if filter == HistoryFilter(savedOnly: true) {
      ContentUnavailableView(
        "Nothing saved yet", systemImage: "star", description: Text("Tap the star on a problem to keep it here."))
    } else {
      ContentUnavailableView {
        Label("No matches", systemImage: "magnifyingglass")
      } description: {
        Text("Loosen the search or one of the filters.")
      } actions: {
        Button("Clear filters") { filter = HistoryFilter() }
      }
    }
  }
}

// MARK: The filters

/// The search field, the chips that narrow the history, and how many problems are left.
private struct HistoryFilterBar: View {
  @Environment(AppModel.self) private var model
  @Binding var filter: HistoryFilter
  let shown: Int

  private var store: HistoryStore { model.history }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      searchField
        .padding(.horizontal, 16)
        .padding(.top, 8)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          savedChip
          kindChip
          folderChip
        }
        .padding(.horizontal, 16)
      }
      if filter.isActive {
        Text("\(shown) of \(store.entries.count) problems")
          .font(.footnote)
          .foregroundStyle(Color.supporting)
          .padding(.horizontal, 16)
          .padding(.bottom, 6)
      }
    }
  }

  private var searchField: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass").foregroundStyle(Color.supporting).accessibilityHidden(true)
      // The system's placeholder is 1.7:1 on this grey: the supporting colour makes it legible.
      TextField("Search", text: $filter.text, prompt: Text("Search").foregroundStyle(Color.supporting))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.search)
        .accessibilityLabel("Search the history")
      if !filter.text.isEmpty {
        Button {
          filter.text = ""
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(Color.supporting)
            .padding(9)
            .contentShape(Rectangle())
        }
        .padding(-9)
        .accessibilityLabel("Clear the search")
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
  }

  private var savedChip: some View {
    Button {
      filter.savedOnly.toggle()
    } label: {
      FilterChip(isOn: filter.savedOnly) {
        Image(systemName: filter.savedOnly ? "star.fill" : "star")
        Text("Saved")
      }
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(filter.savedOnly ? .isSelected : [])
    .accessibilityLabel("Show saved problems only")
  }

  private var kindChip: some View {
    Menu {
      Picker("Kind", selection: $filter.kind) {
        Text("All kinds").tag(HistoryKind?.none)
        ForEach(HistoryKind.allCases) { kind in
          Label {
            Text(verbatim: "\(kind.name)  \(store.entries.filter { $0.kind == kind }.count)")
          } icon: {
            Image(systemName: kind.systemImage)
          }
          .tag(HistoryKind?.some(kind))
        }
      }
    } label: {
      FilterChip(isOn: filter.kind != nil) {
        if let kind = filter.kind {
          Image(systemName: kind.systemImage)
          Text(kind.title)
        } else {
          Text("All kinds")
        }
        Image(systemName: "chevron.down").font(.caption2)
      }
    }
    .accessibilityLabel("Kind")
    .accessibilityValue(filter.kind.map { Text($0.title) } ?? Text("All kinds"))
  }

  /// What the folder filter is set to, in words.
  private var folderFilterName: Text {
    switch filter.folder {
    case .all: return Text("All folders")
    case .temp: return Text("temp")
    case .folder(let id): return Text(verbatim: store.folder(id)?.name ?? "")
    }
  }

  private var folderChip: some View {
    Menu {
      Picker("Folder", selection: $filter.folder) {
        Text("All folders").tag(FolderFilter.all)
        Text("temp").tag(FolderFilter.temp)
        ForEach(store.folders) { folder in
          Text(verbatim: "\(folder.name)  \(store.count(in: folder.id))").tag(FolderFilter.folder(folder.id))
        }
      }
    } label: {
      FilterChip(isOn: filter.folder != .all) {
        Image(systemName: "folder")
        folderFilterName
        Image(systemName: "chevron.down").font(.caption2)
      }
    }
    .accessibilityLabel("Folder")
    .accessibilityValue(folderFilterName)
  }
}

/// A capsule that shows whether a filter is on, with a 44 pt target that does not make the bar taller.
private struct FilterChip<Content: View>: View {
  let isOn: Bool
  @ViewBuilder let content: Content

  var body: some View {
    HStack(spacing: 4) { content }
      .font(.footnote.weight(.semibold))
      .lineLimit(1)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(
        isOn ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08), in: Capsule()
      )
      .foregroundStyle(isOn ? Color.accentText : Color.primary.opacity(0.8))
      .padding(.vertical, 8)
      .contentShape(Rectangle())
  }
}

// MARK: The rows

/// The problems, grouped by day or by kind.
private struct HistoryRows: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let entries: [HistoryEntry]
  let grouping: HistoryGrouping
  let edit: (HistoryEntry.ID) -> Void

  /// The entries split by calendar day, newest day first.
  private var days: [(day: Date, entries: [HistoryEntry])] {
    let calendar = Calendar.current
    let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
    return grouped.keys.sorted(by: >).map { ($0, grouped[$0]!) }
  }

  /// The entries split by kind, in the order the kinds are listed in, each newest first.
  private var kinds: [(kind: HistoryKind, entries: [HistoryEntry])] {
    HistoryKind.allCases.compactMap { kind in
      let ofKind = entries.filter { $0.kind == kind }
      return ofKind.isEmpty ? nil : (kind, ofKind)
    }
  }

  var body: some View {
    List {
      switch grouping {
      case .day:
        ForEach(days, id: \.day) { day, entries in
          Section {
            ForEach(entries) { row($0) }
          } header: {
            Text(Self.title(for: day)).foregroundStyle(Color.supporting)
          }
        }
      case .kind:
        ForEach(kinds, id: \.kind) { kind, entries in
          Section {
            ForEach(entries) { row($0) }
          } header: {
            Label(kind.title, systemImage: kind.systemImage).foregroundStyle(Color.supporting)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
  }

  private func row(_ entry: HistoryEntry) -> some View {
    Button {
      model.open(entry)
      dismiss()
    } label: {
      HistoryRow(entry: entry)
    }
    .buttonStyle(.plain)
    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
      Button(role: .destructive) {
        model.history.delete([entry.id])
      } label: {
        Label("Delete", systemImage: "trash")
      }
      Button {
        edit(entry.id)
      } label: {
        Label("Edit", systemImage: "square.and.pencil")
      }
      .tint(.indigo)
    }
    .swipeActions(edge: .leading) {
      Button {
        model.history.toggleSaved(entry.id)
      } label: {
        Label(entry.isSaved ? "Unsave" : "Save", systemImage: entry.isSaved ? "star.slash" : "star")
      }
      .tint(.accentColor)
    }
    .contextMenu {
      Button("Edit", systemImage: "square.and.pencil") { edit(entry.id) }
      Button(
        entry.isSaved ? "Unsave" : "Save", systemImage: entry.isSaved ? "star.slash" : "star"
      ) { model.history.toggleSaved(entry.id) }
      ShareLink(item: entry.shareLine()) { Label("Share", systemImage: "square.and.arrow.up") }
      Button("Delete", systemImage: "trash", role: .destructive) { model.history.delete([entry.id]) }
    }
    .accessibilityAction(named: Text("Edit")) { edit(entry.id) }
  }

  private static func title(for day: Date) -> LocalizedStringKey {
    let calendar = Calendar.current
    if calendar.isDateInToday(day) { return "Today" }
    if calendar.isDateInYesterday(day) { return "Yesterday" }
    return LocalizedStringKey(day.formatted(date: .abbreviated, time: .omitted))
  }
}

private struct HistoryRow: View {
  @Environment(AppModel.self) private var model
  let entry: HistoryEntry

  var body: some View {
    let folderName = model.history.folder(entry.folderID)?.name
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(entry.lines.enumerated()), id: \.offset) { _, line in
          ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: line, size: 20) }
        }
        if entry.exact.isEmpty, let decimal = entry.decimal {
          // What was typed was already exact (√2, 1/3), so only its value was added.
          HStack(spacing: 6) {
            Text("≈").scaledFont(size: 17).foregroundStyle(Color.supporting)
            ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: decimal, size: 22) }
          }
          .foregroundStyle(Color.accentText)
        } else if entry.exact.isEmpty {
          Label("Graph", systemImage: "chart.xyaxis.line").font(.footnote).foregroundStyle(Color.accentText)
        } else {
          HStack(spacing: 6) {
            Text("=").scaledFont(size: 17).foregroundStyle(Color.supporting)
            ScrollView(.horizontal, showsIndicators: false) {
              MathLine(nodes: SolutionsDisplay.joiningWords(entry.exact), size: 22)
            }
          }
          .foregroundStyle(Color.accentText)
        }
        if let note = entry.note {
          Text(verbatim: note).font(.footnote).foregroundStyle(Color.supporting).lineLimit(3)
        }
        if let folderName {
          Label(title: { Text(verbatim: folderName) }, icon: { Image(systemName: "folder") })
            .font(.footnote)
            .foregroundStyle(Color.supporting)
            .lineLimit(1)
        }
      }
      // What was typed, what it came to, the note and the folder are read as one sentence; the star is its own control beside it.
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(SpokenMath.text(of: entry, folderName: folderName))
      Spacer(minLength: 0)
      Button {
        model.history.toggleSaved(entry.id)
      } label: {
        Image(systemName: entry.isSaved ? "star.fill" : "star")
          .foregroundStyle(entry.isSaved ? Color.accentColor : Color.secondary)
          // The star is drawn in a 32 pt square; its target is 6 pt wider on every side (44 pt), and the same 6 pt is taken off
          // again so that nothing moves.
          .frame(width: 32, height: 32)
          .padding(6)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .padding(-6)
      .accessibilityLabel(entry.isSaved ? "Unsave" : "Save")
    }
    .contentShape(Rectangle())
    .padding(.vertical, 4)
  }
}

// MARK: Editing one problem

/// A problem on its own: its note, its folder, whether it is saved, sharing it, and deleting it.
private struct HistoryEntryEditor: View {
  let entryID: HistoryEntry.ID
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var note = ""
  @State private var loaded = false
  @State private var newFolderName = ""
  @State private var asksForFolder = false
  @State private var confirmsDeleting = false

  private var store: HistoryStore { model.history }
  private var entry: HistoryEntry? { store.entries.first { $0.id == entryID } }

  var body: some View {
    NavigationStack {
      Group {
        if let entry { form(for: entry) } else { ContentUnavailableView("This problem is gone", systemImage: "trash") }
      }
      .navigationTitle(Localizer.string("Problem"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { finish() } }
      }
    }
    .onAppear {
      if !loaded {
        note = entry?.note ?? ""
        loaded = true
      }
    }
    .onDisappear { commitNote() }
  }

  private func form(for entry: HistoryEntry) -> some View {
    Form {
      Section {
        ForEach(Array(entry.lines.enumerated()), id: \.offset) { _, line in
          ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: line, size: 20) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SpokenMath.text(of: entry, folderName: nil))
      }

      Section {
        TextField("Note", text: $note, axis: .vertical)
          .lineLimit(1...3)
          .onSubmit { commitNote() }
          .onChange(of: note) { _, text in
            if text.count > HistoryStore.noteLimit { note = String(text.prefix(HistoryStore.noteLimit)) }
          }
      } header: {
        Text("Note").foregroundStyle(Color.supporting)
      }

      Section {
        Picker("Folder", selection: Binding(get: { entry.folderID }, set: { store.assign(entryID, to: $0) })) {
          Text("temp").tag(HistoryFolder.ID?.none)
          ForEach(store.folders) { Text(verbatim: $0.name).tag(HistoryFolder.ID?.some($0.id)) }
        }
        Button("New folder…", systemImage: "folder.badge.plus") {
          newFolderName = ""
          asksForFolder = true
        }
        Toggle("Saved", isOn: Binding(get: { entry.isSaved }, set: { _ in store.toggleSaved(entryID) }))
      } header: {
        Text("Keep").foregroundStyle(Color.supporting)
      } footer: {
        Text("A problem in a folder is kept, like a saved one.").foregroundStyle(Color.supporting)
      }

      Section {
        ShareLink(item: entry.shareLine()) { Label("Share", systemImage: "square.and.arrow.up") }
        Button("Delete", systemImage: "trash", role: .destructive) { confirmsDeleting = true }
      }
    }
    .alert("New folder", isPresented: $asksForFolder) {
      TextField("Name", text: $newFolderName)
      Button("Create") {
        if let folder = store.createFolder(named: newFolderName) {
          store.assign(entryID, to: folder.id)
        } else if HistoryStore.isTempName(newFolderName) {
          store.assign(entryID, to: nil)
        }
      }
      Button("Cancel", role: .cancel) {}
    }
    .confirmationDialog("Delete this problem?", isPresented: $confirmsDeleting, titleVisibility: .visible) {
      Button("Delete", role: .destructive) {
        store.delete([entryID])
        dismiss()
      }
    }
  }

  private func commitNote() {
    guard loaded, entry != nil else { return }
    let cleaned = HistoryStore.cleaned(note, limit: HistoryStore.noteLimit)
    if cleaned != entry?.note { store.setNote(cleaned, of: entryID) }
  }

  private func finish() {
    commitNote()
    dismiss()
  }
}

// MARK: The folders

/// The folders: making, renaming and removing them.
struct FoldersView: View {
  /// What the text field of the alert is for.
  private enum Dialog: Equatable {
    case newFolder
    case rename(HistoryFolder.ID)
  }

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var dialog: Dialog?
  @State private var deleting: HistoryFolder?

  private var store: HistoryStore { model.history }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          ForEach(store.folders) { folder in
            Button {
              name = folder.name
              dialog = .rename(folder.id)
            } label: {
              HStack {
                Label(title: { Text(verbatim: folder.name) }, icon: { Image(systemName: "folder") })
                Spacer()
                Text(verbatim: "\(store.count(in: folder.id))").foregroundStyle(Color.supporting)
              }
              .frame(minHeight: 44)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
              Button(role: .destructive) {
                deleting = folder
              } label: {
                Label("Delete folder", systemImage: "trash")
              }
            }
          }
          Button("New folder…", systemImage: "folder.badge.plus") {
            name = ""
            dialog = .newFolder
          }
        } footer: {
          Text(
            "Choose where to save with the folder button above the formula. Removing a folder moves its problems to temp and saves them."
          )
          .foregroundStyle(Color.supporting)
        }
      }
      .navigationTitle(Localizer.string("Folders"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
      }
      .alert(
        dialog == .newFolder ? "New folder" : "Rename folder",
        isPresented: Binding(get: { dialog != nil }, set: { if !$0 { dialog = nil } })
      ) {
        TextField("Name", text: $name)
        Button(dialog == .newFolder ? "Create" : "Rename") { commit() }
        Button("Cancel", role: .cancel) {}
      }
      .confirmationDialog(
        "Delete this folder?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        titleVisibility: .visible
      ) {
        Button("Delete folder", role: .destructive) { if let deleting { store.deleteFolder(deleting.id) } }
      } message: {
        Text("Its problems stay, saved, in temp.")
      }
    }
  }

  private func commit() {
    switch dialog {
    case .newFolder: store.createFolder(named: name)
    case .rename(let id): store.renameFolder(id, to: name)
    case nil: break
    }
  }
}

// MARK: The backup file

/// The history as the file that is exported and imported.
struct HistoryBackupDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  var data: Data

  init(data: Data) { self.data = data }

  init(configuration: ReadConfiguration) throws {
    data = configuration.file.regularFileContents ?? Data()
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
