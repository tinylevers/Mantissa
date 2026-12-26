import SwiftUI

@main
struct MantissaApp: App {
  @State private var model = AppModel()
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      CalculatorScreen()
        .environment(model)
        .environment(\.locale, model.language.locale ?? Locale.current)
        // What was just worked out is written at once when the app is left, which may be the last it runs.
        .onChange(of: scenePhase) { if $1 != .active { model.flushRecording() } }
    }
    .commands {
      // Undo and Redo take back changes to the formula. While a text field has the keyboard they are the field's own.
      CommandGroup(replacing: .undoRedo) {
        Button("Undo") { model.undo() }.keyboardShortcut("z").disabled(model.textInputIsActive || !model.canUndo)
        Button("Redo") { model.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
          .disabled(model.textInputIsActive || !model.canRedo)
      }
      // Copy takes the answer and Paste puts a formula in, as the menus on the screen do; they stand in for the ones of a text
      // field, which the calculator does not have.
      CommandGroup(replacing: .pasteboard) {
        Button("Copy") { model.copyAnswerOrInput() }.keyboardShortcut("c")
        Button("Paste") { model.paste() }.keyboardShortcut("v")
      }
      CommandGroup(replacing: .appSettings) {
        Button("Settings") { model.showsSettings = true }.keyboardShortcut(",")
      }
      CommandGroup(before: .toolbar) {
        Button("History") { model.showsHistory.toggle() }.keyboardShortcut("y")
      }
    }
  }
}
