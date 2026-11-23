import XCTest

@testable import Mantissa

/// What the app's Info.plist declares, which the store, the system and other apps rely on.
@MainActor
final class InfoPlistTests: XCTestCase {
  private var info: [String: Any] { Bundle(for: AppModel.self).infoDictionary ?? [:] }

  func testTheBundleIdentifierIsTheOneThePermissionsAndSettingsAreKeyedBy() {
    XCTAssertEqual(info["CFBundleIdentifier"] as? String, "dev.kosuke.mantissa")
  }

  func testTheAppDeclaresThatItUsesNoEncryptionOfItsOwn() {
    XCTAssertEqual(info["ITSAppUsesNonExemptEncryption"] as? Bool, false)
  }

  func testTheCopyrightLineNamesTheHolderAndTheLicence() throws {
    let line = try XCTUnwrap(info["NSHumanReadableCopyright"] as? String)
    XCTAssertTrue(line.contains("Kosuke Satake"))
    XCTAssertTrue(line.contains("GPL-3.0"))
    XCTAssertFalse(line.contains("MIT"))
  }

  func testAnotherAppCanOpenMantissaByItsURLScheme() throws {
    let types = try XCTUnwrap(info["CFBundleURLTypes"] as? [[String: Any]])
    let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    XCTAssertEqual(schemes, ["dev.kosuke.mantissa"])
  }
}
