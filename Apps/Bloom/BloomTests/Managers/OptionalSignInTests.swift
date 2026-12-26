import XCTest
import SwiftUI
import BloomModel
import CoreNetwork
@testable import Bloom

/// What the app does while nobody is signed in.
@MainActor
final class OptionalSignInTests: XCTestCase {

  private var savedToken: AuthToken?
  private var savedIdentifier: UserIdentifier?

  override func setUp() async throws {
    savedToken = AuthTokenManager.shared.authToken
    savedIdentifier = AuthTokenManager.shared.authenticatedUserIdentifier
    AuthTokenManager.shared.clearAuthentication()
    ConsentManager.shared.clearPendingConsent()
  }

  override func tearDown() async throws {
    ConsentManager.shared.clearPendingConsent()
    if let savedToken, let savedIdentifier {
      AuthTokenManager.shared.setAuthentication(token: savedToken, userIdentifier: savedIdentifier)
    } else {
      AuthTokenManager.shared.clearAuthentication()
    }
  }

  func testRequestsThatNeedAnAccountAreRefusedBeforeTheyAreSent() async {
    do {
      _ = try await NetworkRequester.shared.getConsent()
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

  func testSignedInActionRunsAtOnceWithAnAccount() {
    AuthTokenManager.shared.setAuthentication(token: AuthToken("test"), userIdentifier: UserIdentifier("test"))
    var sheet: AnyView?
    var didRun = false

    SignedInAction(presentedSheet: Binding(get: { sheet }, set: { sheet = $0 }), reason: .foodSearch) { didRun = true }

    XCTAssertNil(sheet)
    XCTAssertTrue(didRun)
  }
}
