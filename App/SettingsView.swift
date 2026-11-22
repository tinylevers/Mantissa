import MantissaCore
import SwiftUI

/// Angle unit, number of digits, the keyboard's mode, language, and what the app is.
struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  private let digitChoices = [6, 8, 10, 12, 15, 20, 30]

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      Form {
        Section {
          Picker("Angle unit", selection: $model.angleUnit) {
            Text("Radians").tag(AngleUnit.radians)
            Text("Degrees").tag(AngleUnit.degrees)
          }
          .pickerStyle(.segmented)
        } header: {
          Text("Angles")
        } footer: {
          Text(
            "The degree sign always means degrees: cos(30°) is the same in both. Without it, cos(30) follows this setting."
          )
        }

        Section("Decimals") {
          Picker("Significant digits", selection: $model.decimalDigits) {
            ForEach(digitChoices, id: \.self) { Text("\($0)").tag($0) }
          }
        }

        Section {
          Picker("Keyboard", selection: $model.keyboardMode) {
            ForEach(KeyboardMode.allCases) { Text($0.title).tag($0) }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        } header: {
          Text("Keyboard")
        } footer: {
          Text(
            "Which pages of keys the keyboard shows, as the modes of a calculator do. Every function can still be typed, and answers do not depend on the mode."
          )
        }

        Section("Language") {
          Picker("Language", selection: $model.language) {
            Text("System default").tag(AppLanguage.system)
            Text(verbatim: "English").tag(AppLanguage.english)
            Text(verbatim: "日本語").tag(AppLanguage.japanese)
          }
        }

        Section {
          LabeledContent("Version", value: Self.version)
          NavigationLink("License") { LicenseView() }
        } header: {
          Text("About")
        } footer: {
          Text(
            "Everything is worked out on this device. Nothing is sent anywhere, and there are no accounts, ads or tracking."
          )
        }
      }
      .navigationTitle(Localizer.string("Settings"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
      }
    }
  }

  private static var version: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "\(short) (\(build))"
  }
}

private struct LicenseView: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(verbatim: "Mantissa").font(.headline)
        Text(verbatim: "Copyright © 2026 Kosuke Satake")
        Text(
          "Mantissa is free software: you can redistribute it and change it under the terms of the GNU General Public License, version 3. It uses no third-party code: the number types, the algebra and the graphing are written for it."
        )
        Text(verbatim: Self.warranty).font(.footnote).foregroundStyle(.secondary)
        Link("Source code", destination: AppLinks.source).frame(minHeight: 44, alignment: .leading)
        Link("Full text of the license", destination: AppLinks.licenseText).frame(minHeight: 44, alignment: .leading)
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .navigationTitle(Localizer.string("License"))
    .navigationBarTitleDisplayMode(.inline)
  }

  /// The notice the licence itself asks a program to show.
  private static let warranty = """
    This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied \
    warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.
    """
}
