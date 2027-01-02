//
//  Purchases+Helpers.swift
//  Supplements
//
//  Created by Mark DiFranco on 2025-01-14.
//

import RevenueCat

private extension String {
  static let revenueCatPublicAPIKey = "appl_TarcsGdjyMRvzKeiDYYrxvhAZVo"

  #if targetEnvironment(simulator)
  /// Every simulator is this one RevenueCat customer.
  static let revenueCatSimulatorUserID = "simulator"
  #endif
}

extension Purchases {

  static func configure() {
    #if DEBUG
    Purchases.logLevel = .error
    #endif

    #if targetEnvironment(simulator)
    // Reading the user's own ID also gives it to TelemetryDeck.
    _ = UserID.value

    // A fresh simulator makes a new user ID, and RevenueCat counts each one it sees as a new
    // customer. Test runs start the whole app, so they showed up in the New Customers chart.
    let appUserID = String.revenueCatSimulatorUserID
    #else
    let appUserID = UserID.value
    #endif

    Purchases.configure(withAPIKey: .revenueCatPublicAPIKey, appUserID: appUserID)
  }
}
