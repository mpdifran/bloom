import XCTest
@testable import Bloom

@MainActor
final class PushNotificationTokenManagerTests: XCTestCase {
    
    override func setUp() {
        super.setUp()
        // Clear any existing tokens from UserDefaults
        UserDefaults.standard.removeObject(forKey: "com.bloom.apns.deviceToken")
        UserDefaults.standard.removeObject(forKey: "com.bloom.apns.lastRegistration")
    }
    
    private func clearManagerState() {
        // Clear the manager's in-memory state
        PushNotificationTokenManager.shared.clearToken()
    }
    
    /// The backend keeps the token on the account. Storing it with nobody signed in would count it as
    /// registered, and it would never be sent once they did sign in.
    func testTokenIsNotStoredWhileSignedOut() async throws {
        try XCTSkipIf(UserController.shared.isAuthenticated, "Needs a signed-out simulator")
        clearManagerState()

        let manager = PushNotificationTokenManager.shared
        await manager.handleNewToken(Data([0x01, 0x02, 0x03, 0x04]))

        XCTAssertNil(manager.currentToken)
        XCTAssertFalse(manager.isRegistering)
    }

    func testTokenRefreshInterval() async {
        clearManagerState()
        
        let manager = PushNotificationTokenManager.shared
        let testTokenData = Data([0x01, 0x02, 0x03, 0x04])
        
        // Store initial token
        await manager.handleNewToken(testTokenData)
        
        // Set last registration to recent time
        UserDefaults.standard.set(Date(), forKey: "com.bloom.apns.lastRegistration")
        
        // Token should not need refresh immediately
        await manager.refreshTokenIfNeeded()
        
        // Verify no additional registration attempts were made
        XCTAssertFalse(manager.isRegistering)
    }
    
    func testAuthenticationStateHandling() async {
        clearManagerState()
        
        let manager = PushNotificationTokenManager.shared
        
        // Test logout clears token
        await manager.handleAuthenticationStateChange(isAuthenticated: false)
        XCTAssertNil(manager.currentToken)
        
        // Test login triggers refresh
        await manager.handleAuthenticationStateChange(isAuthenticated: true)
        // In a real scenario, this would trigger token refresh
    }
}