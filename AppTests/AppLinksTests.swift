import XCTest

@testable import Mantissa

/// The web addresses the app can show: where they are, and that they are secure addresses.
final class AppLinksTests: XCTestCase {
  func testThePrivacyPolicyAndSupportAreOnTheAppsWebsite() {
    XCTAssertEqual(AppLinks.privacyPolicy.absoluteString, "https://tinylevers.pages.dev/mantissa/privacy/")
    XCTAssertEqual(AppLinks.support.absoluteString, "https://tinylevers.pages.dev/mantissa/support/")
  }

  func testTheSourceIsInTheAppsOrganisation() {
    XCTAssertEqual(AppLinks.source.absoluteString, "https://github.com/tinylevers/Mantissa")
  }

  func testEveryAddressIsSecure() {
    for url in [AppLinks.source, AppLinks.licenseText, AppLinks.privacyPolicy, AppLinks.support] {
      XCTAssertEqual(url.scheme, "https", url.absoluteString)
    }
  }
}
