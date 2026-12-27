import XCTest
import SwiftUI
import CoreNetwork
@testable import Bloom

/// What the app does while nobody is signed in.
@MainActor
final class OptionalSignInTests: XCTestCase {

  override func setUp() async throws {
    try XCTSkipIf(AuthTokenManager.shared.isAuthenticated, "Needs a signed-out simulator")
    ConsentManager.shared.clearPendingConsent()
  }

  override func tearDown() async throws {
    ConsentManager.shared.clearPendingConsent()
  }

  func testRequestsThatNeedAnAccountAreRefusedBeforeTheyAreSent() async {
    do {
      try await UserController.shared.updatePushNotificationToken("test")
      XCTFail("Expected SignInRequiredError")
    } catch {
      XCTAssertTrue(error is SignInRequiredError, "\(error)")
      XCTAssertEqual(error.localizedDescription, "Sign in to Bloom on your iPhone to use this.")
    }
  }

  /// The button on the screen after subscribing waits for this, so throwing would trap a new subscriber.
  func testConsentGivenAfterSubscribingIsKeptForLater() async throws {
    try await ConsentManager.shared.recordGranularConsent(externalHealthDataScreenVersion: "Test.v1")

    XCTAssertTrue(UserDefaults.standard.bool(forKey: "pendingGranularConsent"))
    XCTAssertEqual(UserDefaults.standard.string(forKey: "pendingExternalHealthDataScreenVersion"), "Test.v1")
  }

  func testSignedInActionAsksFirstAndHoldsTheAction() async {
    var sheet: AnyView?
    var didRun = false

    SignedInAction(presentedSheet: Binding(get: { sheet }, set: { sheet = $0 }), reason: .foodSearch) { didRun = true }
    try? await Task.sleep(for: .milliseconds(100))

    XCTAssertNotNil(sheet)
    XCTAssertFalse(didRun)
  }
}
