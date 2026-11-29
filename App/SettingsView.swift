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
          Text("Angles").foregroundStyle(Color.supporting)
        } footer: {
          Text(
            "The degree sign always means degrees: cos(30°) is the same in both. Without it, cos(30) follows this setting."
          )
          .foregroundStyle(Color.supporting)
        }

        Section {
          Picker("Significant digits", selection: $model.decimalDigits) {
            ForEach(digitChoices, id: \.self) { Text("\($0)").tag($0) }
          }
        } header: {
          Text("Decimals").foregroundStyle(Color.supporting)
        }

        Section {
          Picker("Keyboard", selection: $model.keyboardMode) {
            ForEach(KeyboardMode.allCases) { Text($0.title).tag($0) }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        } header: {
          Text("Keyboard").foregroundStyle(Color.supporting)
        } footer: {
          Text(
            "Which pages of keys the keyboard shows, as the modes of a calculator do. Every function can still be typed, and answers do not depend on the mode."
          )
          .foregroundStyle(Color.supporting)
        }

        Section {
          Picker("Language", selection: $model.language) {
            Text("System default").tag(AppLanguage.system)
            Text(verbatim: "English").tag(AppLanguage.english)
            Text(verbatim: "日本語").tag(AppLanguage.japanese)
          }
        } header: {
          Text("Language").foregroundStyle(Color.supporting)
        }

        Section {
          LabeledContent("Version", value: Self.version)
          NavigationLink("License") { LicenseView() }
          ExternalLinkRow(title: "Privacy Policy", destination: AppLinks.privacyPolicy)
          ExternalLinkRow(title: "Support", destination: AppLinks.support)
        } header: {
          Text("About").foregroundStyle(Color.supporting)
        } footer: {
          Text(
            "Everything is worked out on this device. Nothing is sent anywhere, and there are no accounts, ads or tracking."
          )
          .foregroundStyle(Color.supporting)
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

/// A row that opens a web page in the browser; the arrow says that it leaves the app.
private struct ExternalLinkRow: View {
  let title: LocalizedStringKey
  let destination: URL

  var body: some View {
    Link(destination: destination) {
      HStack {
        Text(title)
        Spacer()
        Image(systemName: "arrow.up.forward").font(.footnote.weight(.semibold)).foregroundStyle(Color.supporting)
          .accessibilityHidden(true)
      }
    }
  }
}

private struct LicenseView: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(verbatim: "Mantissa").font(.headline)
        Text(verbatim: "Copyright © 2026 Kosuke Satake")
        Text(
          "The copy of Mantissa from the App Store is licensed to you under Apple's standard Licensed Application End User License Agreement. The source code is free software under the GNU General Public License, version 3."
        )
        Text("Mantissa uses no third-party code: the number types, the algebra and the graphing are written for it.")
        Text(verbatim: Self.warranty).font(.footnote).foregroundStyle(Color.supporting)
        NavigationLink {
          LicenseTextView()
        } label: {
          HStack {
            Text("Full text of the license")
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.supporting)
          }
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
        Link("Source code", destination: AppLinks.source).frame(minHeight: 44, alignment: .leading)
        Link("License text on gnu.org", destination: AppLinks.licenseText).frame(minHeight: 44, alignment: .leading)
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
