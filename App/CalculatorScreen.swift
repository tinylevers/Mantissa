import MantissaCore
import SwiftUI

/// The calculator: what you type, what it comes to, and the keyboard.
struct CalculatorScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var showsFullGraph = false
  @State private var asksForFolder = false
  @State private var newFolderName = ""
  @State private var managesFolders = false
  /// The whole window; `window` below is what is left for the calculator itself once the history column has taken its share.
  @State private var fullWindow = WindowMetrics.firstGuess
  /// The room the window controls of an iPad window take at its top-left corner; they lie over the content.
  @State private var controlsInset: CGFloat = 0

  private let historyColumnWidth: CGFloat = 300
  /// At the accessibility text sizes a column of earlier problems would be too narrow to read, and the workspace scrolls as it does
  /// on the iPhone, so that nothing is left behind the keyboard.
  private var usesLargeText: Bool { textSize >= .accessibility1 }
  private var showsHistoryColumn: Bool { fullWindow.showsHistoryColumn && !usesLargeText }
  private var window: WindowMetrics {
    showsHistoryColumn
      ? WindowMetrics(size: CGSize(width: fullWindow.width - historyColumnWidth - 1, height: fullWindow.height))
      : fullWindow
  }

  var body: some View {
    @Bindable var model = model
    HStack(spacing: 0) {
      if showsHistoryColumn {
        HistoryColumn().frame(width: historyColumnWidth)
        Divider()
      }
      calculator
    }
    .background(Color(.systemBackground))
    .takesHardwareKeyboardInput()
    .onGeometryChange(for: CGSize.self) {
      $0.size
    } action: {
      fullWindow = WindowMetrics(size: $0)
      controlsInset = Self.windowControlsInset()
    }
    .environment(\.window, window)
    .environment(\.windowControlsInset, controlsInset)
    .task { Self.setMinimumWindowSize() }
    // The history column replaces the history button, so what that button opened is closed.
    .onChange(of: showsHistoryColumn) { _, shown in if shown { model.showsHistory = false } }
    .onChange(of: model.showsHistory) { _, shown in if shown && showsHistoryColumn { model.showsHistory = false } }
    .fullScreenCover(isPresented: $showsFullGraph) {
      if let graph = model.graph {
        GraphCard(
          graph: graph, height: nil,
          expand: ("arrow.down.right.and.arrow.up.left", "Close the large graph", { showsFullGraph = false })
        )
        .padding(12)
        .background(Color(.systemBackground))
      }
    }
    // On the iPhone, and in a narrow window, History and Settings are sheets; with more room they are popovers from their buttons.
    .sheet(isPresented: presented(\.showsHistory, inCompactWindow: true)) { HistoryView() }
    .sheet(isPresented: presented(\.showsSettings, inCompactWindow: true)) { SettingsView() }
    .sheet(isPresented: $managesFolders) { FoldersView() }
    .alert("Couldn't paste", isPresented: Binding(get: { model.pasteFailed }, set: { model.pasteFailed = $0 })) {
    } message: {
      Text("The text on the clipboard isn't a formula. Write a matrix as [[1,2],[3,4]].")
    }
    .alert("New folder", isPresented: $asksForFolder) {
      TextField("Name", text: $newFolderName)
      Button("Create") {
        if let folder = model.history.createFolder(named: newFolderName) {
          model.currentFolderID = folder.id
        } else if HistoryStore.isTempName(newFolderName) {
          model.currentFolderID = nil
        }
      }
      Button("Cancel", role: .cancel) {}
    }
  }

  /// The top bar, the workspace and the keyboard.
  private var calculator: some View {
    VStack(spacing: 0) {
      topBar
      if window.kind == .compact || usesLargeText {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            InputView()
            Divider().padding(.vertical, 10)
            ResultView(outcome: model.outcome)
            if let graph = model.graph {
              GraphCard(
                graph: graph,
                expand: ("arrow.up.left.and.arrow.down.right", "Show the graph larger", { showsFullGraph = true })
              )
              .padding(.top, 16)
            }
          }
          .padding(.horizontal, 20)
          .padding(.top, 14)
          .padding(.bottom, 24)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      } else {
        Workspace(showsFullGraph: $showsFullGraph)
      }
      KeyboardView()
    }
  }

  /// Whether something that is a sheet in a compact window and a popover in a larger one is showing as the one asked for.
  private func presented(_ flag: ReferenceWritableKeyPath<AppModel, Bool>, inCompactWindow: Bool) -> Binding<Bool> {
    Binding(
      get: { model[keyPath: flag] && (window.kind == .compact) == inCompactWindow },
      set: { model[keyPath: flag] = $0 })
  }

  /// The window controls (the three dots) of an iPad window lie over its top-left corner whenever the window is not the size of the
  /// screen, and what is there has to keep clear of them. A Mac window has a title bar of its own, an iPhone has none, and iPadOS
  /// before 26 has no window controls (a Split View there is not a window with them).
  private static func windowControlsInset() -> CGFloat {
    guard #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .pad, !ProcessInfo.processInfo.isiOSAppOnMac
    else { return 0 }
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      return scene.coordinateSpace.bounds.size == scene.screen.bounds.size ? 0 : 64
    }
    return 0
  }

  /// A window cannot be made too small to use: a Stage Manager window on the iPad, a window on the Mac.
  private static func setMinimumWindowSize() {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      scene.sizeRestrictions?.minimumSize = CGSize(width: 320, height: 480)
    }
    #if DEBUG
      // `-MantissaOrientation landscape` (or `portrait`) turns an iPad to that orientation, for checking a screen without the
      // Simulator's menu.
      let arguments = ProcessInfo.processInfo.arguments
      if let index = arguments.firstIndex(of: "-MantissaOrientation"), index + 1 < arguments.count {
        let mask: UIInterfaceOrientationMask = arguments[index + 1] == "landscape" ? .landscapeRight : .portrait
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
          scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
        }
      }
    #endif
  }

  /// The keyboard's mode, always shown, with a menu to change it.
  private var modeChip: some View {
    Menu {
      Picker(
        "Keyboard",
        selection: Binding(get: { model.keyboardMode }, set: { model.keyboardMode = $0 })
      ) {
        ForEach(KeyboardMode.allCases) { Text($0.title).tag($0) }
      }
    } label: {
      Text(model.keyboardMode.chip)
        .scaledFont(size: 13, weight: .semibold)
        // At the largest text sizes the name shrinks to fit the bar instead of being cut ("STAN…").
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.1), in: Capsule())
        .foregroundStyle(Color.primary.opacity(0.75))
        // The chip is 26 pt tall; the target is 44 pt, and the row is that tall already.
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel("Keyboard mode")
    .accessibilityValue(Text(model.keyboardMode.title))
  }

  /// Where what is worked out is kept: temp, or a folder. Tinted while it is a folder, so that it is seen.
  private var folderChip: some View {
    let folder = model.history.folder(model.currentFolderID)
    let name = folder.map { Text(verbatim: $0.name) } ?? Text("temp")
    return Menu {
      // The heading says what choosing one does. A picker in a menu drops the heading of its section, so these are toggles.
      Section("Save into") {
        folderChoice(nil, Text("temp"), icon: "clock")
        ForEach(model.history.folders) { folder in
          folderChoice(folder.id, Text(verbatim: folder.name), icon: "folder")
        }
      }
      Button("New folder…", systemImage: "folder.badge.plus") {
        newFolderName = ""
        asksForFolder = true
      }
      Button("Manage folders…", systemImage: "folder.badge.gearshape") { managesFolders = true }
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "folder").scaledFont(size: 12, weight: .semibold)
        name.scaledFont(size: 13, weight: .semibold).lineLimit(1).truncationMode(.tail)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(
        folder == nil ? Color.primary.opacity(0.1) : Color.accentColor.opacity(0.14), in: Capsule()
      )
      .foregroundStyle(folder == nil ? Color.primary.opacity(0.75) : Color.accentText)
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .accessibilityLabel("Save into")
    .accessibilityValue(name)
  }

  /// One choice of the folder menu, ticked when it is the one being saved into.
  private func folderChoice(_ id: HistoryFolder.ID?, _ name: Text, icon: String) -> some View {
    Toggle(isOn: Binding(get: { model.currentFolderID == id }, set: { _ in model.currentFolderID = id })) {
      Label(title: { name }, icon: { Image(systemName: icon) })
    }
  }

  /// Whether the bar is too narrow for the folder beside the rest: larger text on a narrow window.
  private var barHasTwoRows: Bool { window.kind == .compact && textSize >= .xxLarge }

  /// The angle unit (tap to switch), the keyboard's mode (a menu), the folder (a menu), History and Settings. With larger
  /// text the folder has a row of its own, so that no name is cut to a letter and no icon drawn over another.
  private var topBar: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        angleChip.layoutPriority(1)
        modeChip.layoutPriority(1)
        if !barHasTwoRows { folderChip }
        Spacer(minLength: 0)
        barButtons.layoutPriority(1)
      }
      if barHasTwoRows { folderChip }
    }
    .padding(.leading, showsHistoryColumn ? 20 : 20 + controlsInset)
    .padding(.trailing, 9.3)
    .frame(minHeight: 48)
  }

  private var angleChip: some View {
    Button {
      model.angleUnit = model.angleUnit == .radians ? .degrees : .radians
    } label: {
      Text(model.angleUnit == .radians ? "RAD" : "DEG")
        .scaledFont(size: 13, weight: .semibold)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.14), in: Capsule())
        .foregroundStyle(Color.accentText)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Angle unit")
  }

  /// History and Settings. Each icon has a 44 pt target; the icons are drawn where they were (their centres 44 pt apart, the
  /// last 31.3 pt from the edge).
  private var barButtons: some View {
    HStack(spacing: -0.4) {
      if !showsHistoryColumn {
        Button {
          model.showsHistory = true
        } label: {
          Image(systemName: "clock").scaledFont(size: 18).foregroundStyle(.primary)
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("History")
        .popover(isPresented: presented(\.showsHistory, inCompactWindow: false), arrowEdge: .top) {
          HistoryView()
            // At the accessibility text sizes the history needs more height to show a row or two.
            .frame(minWidth: 380, idealWidth: 420, minHeight: 480, idealHeight: usesLargeText ? 900 : 620)
            .presentationCompactAdaptation(.sheet)
        }
      }
      Button {
        model.showsSettings = true
      } label: {
        Image(systemName: "gearshape").scaledFont(size: 18).foregroundStyle(.primary)
          .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Settings")
      .popover(isPresented: presented(\.showsSettings, inCompactWindow: false), arrowEdge: .top) {
        SettingsView()
          .frame(minWidth: 380, idealWidth: 420, minHeight: 480, idealHeight: 600)
          .presentationCompactAdaptation(.sheet)
      }
    }
  }
}

/// The workspace of a window with room. The formula goes across the top. In a regular window the answer is under it and the graph
/// takes what is left; in a wide one the answer and the graph are side by side. The graph is never behind the keyboard, and
/// without one the answer has the room.
private struct Workspace: View {
  @Environment(AppModel.self) private var model
  @Environment(\.window) private var window
  @Environment(\.dynamicTypeSize) private var textSize
  @Binding var showsFullGraph: Bool

  private let margin: CGFloat = 28
  private let gap: CGFloat = 20

  /// Side by side only when each of the two has room to be read; at a very large text size the answer needs the width.
  private var isSideBySide: Bool { window.kind == .wide && textSize < .accessibility1 }

  var body: some View {
    GeometryReader { room in
      VStack(alignment: .leading, spacing: 0) {
        InputView()
        Divider().padding(.vertical, 10)
        if let graph = model.graph {
          if isSideBySide {
            HStack(alignment: .top, spacing: gap) {
              ScrollView { answer }
                .frame(width: min(max((room.size.width - 2 * margin) * 0.42, 380), 560))
              GraphCard(graph: graph, height: nil)
            }
            .frame(maxHeight: .infinity)
          } else {
            VStack(spacing: 14) {
              // The answer as tall as it is, up to a share of the height, and then it scrolls.
              AnswerBox(maxHeight: room.size.height * 0.45) { answer }
              GraphCard(graph: graph, height: nil).frame(minHeight: 220)
            }
            .frame(maxHeight: .infinity)
          }
        } else {
          ScrollView { answer.frame(maxWidth: 720, alignment: .leading) }
        }
      }
      .padding(.horizontal, margin)
      .padding(.top, 14)
      .padding(.bottom, 16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private var answer: some View {
    ResultView(outcome: model.outcome).frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// The answer, as tall as it is and no taller than `maxHeight`, scrolling when it is more. (`ViewThatFits` would pick the answer
/// that fits but then be as tall as the room it was offered, leaving a gap round it.)
private struct AnswerBox<Content: View>: View {
  let maxHeight: CGFloat
  @ViewBuilder var content: Content
  @State private var naturalHeight: CGFloat = 0

  var body: some View {
    ScrollView {
      content.onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: {
        naturalHeight = $0
      }
    }
    .scrollBounceBehavior(.basedOnSize)
    .frame(height: min(naturalHeight, maxHeight))
  }
}

private struct InputView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.window) private var window

  private var size: CGFloat { 30 * window.contentScale }
  @State private var spots: [CaretSpot] = []

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      formula
      if let hint = model.editor.argumentHint { ArgumentHintLine(hint: hint) }
    }
  }

  private var formula: some View {
    let editor = model.editor
    return HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 10) {
        ForEach(Array(editor.lines.enumerated()), id: \.offset) { index, line in
          // Short formulas sit at the left; a long one scrolls sideways, starts scrolled to its end and follows the cursor.
          ViewThatFits(in: .horizontal) {
            MathLine(
              nodes: line, size: size, cursor: cursorState(in: editor, line: index), address: LineAddress(line: index)
            )
            .frame(minHeight: size * 1.4)
            .frame(maxWidth: .infinity, alignment: .leading)
            ScrollViewReader { proxy in
              ScrollView(.horizontal, showsIndicators: false) {
                MathLine(
                  nodes: line, size: size, cursor: cursorState(in: editor, line: index),
                  address: LineAddress(line: index)
                )
                .frame(minHeight: size * 1.4)
              }
              .defaultScrollAnchor(.trailing)
              // The cursor can be moved (with the arrows or a tap) out of what is showing: the line follows it.
              .onChange(of: editor.cursor) { proxy.scrollTo(caretAnchorID) }
            }
          }
          .overlay(alignment: .leading) {
            if editor.isEmpty && index == 0 {
              Text("Enter an expression or an equation…").scaledFont(size: 24 * window.contentScale)
                .foregroundStyle(Color.supporting)
                // At the largest text sizes it shrinks to two lines inside the row instead of running out of it.
                .lineLimit(2).minimumScaleFactor(0.5)
                .allowsHitTesting(false)
            }
          }
        }
      }
      .coordinateSpace(name: formulaSpace)
      .onPreferenceChange(CaretSpotsKey.self) { spots = $0 }
      // A tap puts the cursor in the nearest place between two parts of the formula.
      .gesture(
        SpatialTapGesture(coordinateSpace: .named(formulaSpace)).onEnded { tap in
          guard let nearest = spots.min(by: { distance($0.point, tap.location) < distance($1.point, tap.location) })
          else { return }
          model.moveCursor(to: nearest.cursor)
        })
      if !editor.isEmpty {
        Button {
          model.clearAll()
        } label: {
          // A solid disc with the page's own colour for the cross: 6:1 or more, where the faded disc was 2:1.
          Image(systemName: "xmark.circle.fill").scaledFont(size: 22)
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color(.systemBackground), Color.accentText)
            // The disc is drawn where it was; its target is 9 pt wider on every side (44 pt at the standard text size), and the
            // same 9 pt is taken off again so that nothing moves, whatever the text size.
            .padding(9)
            .contentShape(Rectangle())
        }
        .padding(-9)
        .accessibilityLabel("Clear")
      }
    }
    .contentShape(Rectangle())
    .contextMenu {
      if model.canPaste { Button("Paste", systemImage: "doc.on.clipboard") { model.paste() } }
      if !editor.isEmpty {
        Button("Copy", systemImage: "doc.on.doc") { model.copyInput() }
        Button("Copy as LaTeX", systemImage: "chevron.left.forwardslash.chevron.right") { model.copy(model.inputLaTeX) }
      }
    }
  }

  private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, (a.y - b.y) * 1.5) }

  private func cursorState(in editor: MathEditor, line: Int) -> CursorState? {
    guard editor.cursor.line == line else { return nil }
    return CursorState(path: editor.cursor.path[...], offset: editor.cursor.offset)
  }
}

/// The order of a function's arguments, with the one being typed picked out: `normalcdf(x, μ, σ)`.
private struct ArgumentHintLine: View {
  @Environment(\.window) private var window
  let hint: ArgumentHint

  var body: some View {
    Text(signature)
      .scaledFont(size: 14 * window.contentScale)
      .foregroundStyle(Color.supporting)
      .accessibilityLabel("Arguments")
      .accessibilityValue(Text(verbatim: String(signature.characters)))
  }

  private var signature: AttributedString {
    var text = AttributedString(hint.function + "(")
    for (index, parameter) in hint.parameters.enumerated() {
      if index > 0 { text += AttributedString(", ") }
      var name = AttributedString(Self.name(of: parameter))
      if index == hint.current {
        name.inlinePresentationIntent = .stronglyEmphasized
        name.foregroundColor = Color.accentText
      }
      text += name
    }
    return text + AttributedString(")")
  }

  private static func name(of parameter: ArgumentHint.Parameter) -> String {
    switch parameter {
    case .letter(let letter): return letter
    case .data: return Localizer.string("data")
    case .table: return Localizer.string("table")
    case .degree: return Localizer.string("degree")
    case .base: return Localizer.string("base")
    }
  }
}

private struct ResultView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.window) private var window
  let outcome: AppModel.Outcome

  /// 1 on the iPhone, larger in a window with room.
  private var k: CGFloat { window.contentScale }

  var body: some View {
    content.contextMenu {
      if let copyable = model.copyable {
        Button("Copy", systemImage: "doc.on.doc") { model.copy(copyable.exact) }
        if let decimal = copyable.decimal {
          Button("Copy decimal", systemImage: "doc.on.doc") { model.copy(decimal) }
        }
        Button("Copy as LaTeX", systemImage: "chevron.left.forwardslash.chevron.right") { model.copy(copyable.latex) }
        if copyable.canBeInput { Button("Use as input", systemImage: "arrow.up.left") { model.useAnswerAsInput() } }
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch outcome {
    case .empty:
      EmptyView()
    case .incomplete:
      warning("This isn't a complete problem yet.")
    case .failure(let failure):
      switch failure {
      case .divisionByZero: warning("Dividing by zero has no answer.")
      case .noRealAnswer: warning("This has no real answer.")
      case .sizesDoNotFit: warning("These sizes do not fit together.")
      case .noInverse: warning("This matrix has no inverse.")
      case .undefinedHere: warning("This is undefined.")
      case .tooLarge: warning("This is too large to work out.")
      case .notSupportedYet: warning("This isn't supported yet.")
      case .doesNotExist: warning("This does not exist: it diverges, or the two sides of a limit disagree.")
      case .needsMoreData: warning("This needs more values.")
      case .noMode: warning("Every value occurs equally often, so there is no mode.")
      case .noSpread: warning("The values do not vary, so this has no answer.")
      }
    case .solutions(let solutions):
      SolutionsView(solutions: solutions)
    case .answer(let answer):
      HStack(alignment: .top, spacing: 0) {
        VStack(alignment: .leading, spacing: 8) {
          if !answer.exact.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
              MathLine(nodes: answer.exact, size: 34 * k)
            }
          }
          if let decimal = answer.decimal {
            HStack(spacing: 6) {
              Text("≈").scaledFont(size: 22 * k).foregroundStyle(Color.supporting)
              ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: decimal, size: 24 * k) }
            }
          }
          if answer.hasNoRealValue { Text("This has no real value.").font(.footnote).foregroundStyle(Color.supporting) }
          ForEach(Array(answer.forms.enumerated()), id: \.offset) { _, form in
            VStack(alignment: .leading, spacing: 2) {
              Text(Self.title(of: form.kind)).font(.footnote).foregroundStyle(Color.supporting)
              ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: form.nodes, size: 26 * k) }
            }
            .padding(.top, 6)
          }
        }
      }
      .answerCard()
    }
  }

  private static func title(of kind: AppModel.Answer.Form.Kind) -> LocalizedStringKey {
    switch kind {
    case .expanded: return "Expanded form"
    case .factored: return "Factored form"
    case .simplified: return "Simplified form"
    case .combined: return "As one fraction"
    }
  }

  private func warning(_ message: LocalizedStringKey) -> some View {
    Label {
      Text(message).scaledFont(size: 14 * k).foregroundStyle(Color.supporting)
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.accentColor)
    }
  }
}

/// The answer to an equation: one line for each solution, or a sentence when there is none or every number works.
private struct SolutionsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.window) private var window
  let solutions: AppModel.Solutions

  private var k: CGFloat { window.contentScale }

  /// "Solve for  x  a  b": the letters of an equation, the one in use filled.
  private var choices: some View {
    HStack(spacing: 8) {
      Text("Solve for").scaledFont(size: 15).foregroundStyle(Color.supporting)
      ForEach(solutions.choices, id: \.self) { letter in
        let selected = letter == solutions.chosen
        Button {
          model.solve(for: letter)
        } label: {
          Text(letter)
            .scaledFont(size: 17, weight: .medium)
            .frame(minWidth: 36, minHeight: 32)
            .foregroundStyle(selected ? Color(.systemBackground) : Color.primary)
            .background(selected ? Color.primary : Color(.secondarySystemBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Solve for \(letter)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
  }

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      VStack(alignment: .leading, spacing: 14) {
        if solutions.choices.count >= 2 { choices }
        switch solutions.kind {
        case .values:
          ForEach(Array(solutions.lines.enumerated()), id: \.offset) { _, line in row(line) }
        case .none:
          Text("No solution").scaledFont(size: 28 * k)
        case .everything:
          Text(solutions.lines.isEmpty ? "Every number is a solution." : "Every number is a solution, except:")
            .scaledFont(size: 20 * k)
          ForEach(Array(solutions.lines.enumerated()), id: \.offset) { _, line in row(line) }
        case .report:
          if let heading = solutions.heading {
            ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: heading, size: 24 * k) }
              .foregroundStyle(Color.supporting)
          }
          // A report has many rows, so the values are set smaller than a single answer is.
          Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
            ForEach(Array(solutions.lines.enumerated()), id: \.offset) { _, line in
              GridRow {
                Text(line.caption ?? "").scaledFont(size: 16 * k).foregroundStyle(Self.captionColor)
                  .gridColumnAlignment(
                    .leading
                  )
                  .padding(.top, 4 * k)
                value(line, size: 26 * k, decimalSize: 18 * k)
              }
            }
          }
        case .truth(let value):
          Text(value ? "True" : "False").scaledFont(size: 28 * k)
        case .periodic(let integer):
          ForEach(Array(solutions.lines.enumerated()), id: \.offset) { _, line in row(line) }
          Text("\(integer) is any integer").scaledFont(size: 18 * k).foregroundStyle(Color.supporting)
        case .dependent(let free):
          ForEach(Array(solutions.lines.enumerated()), id: \.offset) { _, line in row(line) }
          Text("\(free.joined(separator: ", ")) can be any number")
            .scaledFont(size: 18 * k).foregroundStyle(Color.supporting)
        case .intervals:
          ForEach(Array(solutions.lines.enumerated()), id: \.offset) { index, line in
            if index > 0 { Text("or").scaledFont(size: 18 * k).foregroundStyle(Color.supporting) }
            row(line)
          }
          if let notation = solutions.notation {
            ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: notation, size: 24 * k) }
              .foregroundStyle(Color.supporting)
          }
        }
      }
    }
    .answerCard()
  }

  /// The colour of a row's caption: a little darker than the secondary colour, which on the answer card is just short of enough contrast.
  private static let captionColor = Color.primary.opacity(0.68)

  private func row(_ line: AppModel.Solutions.Line) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if let caption = line.caption { Text(caption).scaledFont(size: 17 * k).foregroundStyle(Self.captionColor) }
      value(line)
    }
  }

  /// The exact value of a line, with its decimal beneath it.
  private func value(_ line: AppModel.Solutions.Line, size: CGFloat? = nil, decimalSize: CGFloat? = nil) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: line.exact, size: size ?? 32 * k) }
      if let decimal = line.decimal {
        HStack(spacing: 6) {
          if !line.decimalIsLabelled { Text("≈").scaledFont(size: 20 * k).foregroundStyle(Color.supporting) }
          ScrollView(.horizontal, showsIndicators: false) { MathLine(nodes: decimal, size: decimalSize ?? 22 * k) }
        }
      }
    }
  }
}

extension View {
  /// What an answer sits on: a soft rounded card.
  fileprivate func answerCard() -> some View {
    padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
  }
}
