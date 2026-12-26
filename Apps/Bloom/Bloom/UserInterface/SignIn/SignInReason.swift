//
//  SignInReason.swift
//  Bloom
//
//  Created by Claude on 2026-12-26.
//

import Foundation
import CoreNetwork

/// What someone was doing when Bloom asked them to sign in. The raw value goes to analytics.
enum SignInReason: String, CaseIterable {
  case chat
  case insights
  case foodSearch
  case barcodeScan
  case aiFoodLogging
  case foodUpload
  case foodReport
  case workoutPlan
  case subscription
  case settings

  var explanation: String {
    switch self {
    case .chat:
      String(localized: "Bud needs an account to chat with you.", comment: "Why Bloom is asking the user to sign in.")
    case .insights:
      String(localized: "Bud needs an account to write your insights.", comment: "Why Bloom is asking the user to sign in.")
    case .foodSearch:
      String(localized: "You need an account to search Bloom’s food database.", comment: "Why Bloom is asking the user to sign in.")
    case .barcodeScan:
      String(localized: "You need an account to look up barcodes.", comment: "Why Bloom is asking the user to sign in.")
    case .aiFoodLogging:
      String(localized: "Bud needs an account to log food for you.", comment: "Why Bloom is asking the user to sign in.")
    case .foodUpload:
      String(localized: "You need an account to add to Bloom’s food database.", comment: "Why Bloom is asking the user to sign in.")
    case .foodReport:
      String(localized: "You need an account to report a food.", comment: "Why Bloom is asking the user to sign in.")
    case .workoutPlan:
      String(localized: "Bud needs an account to create your workout plan.", comment: "Why Bloom is asking the user to sign in.")
    case .subscription:
      String(localized: "One last step to use chat, insights, and AI food logging.", comment: "Why Bloom is asking the user to sign in, right after they subscribed to Bloom Plus.")
    case .settings:
      String(localized: "With an account, you can search foods, scan barcodes, and use Bud’s AI features.", comment: "Why the user might want to sign in, shown when they choose Sign In in Settings.")
    }
  }
}

extension SignInRequiredError: @retroactive LocalizedError {
  public var errorDescription: String? {
    String(
      localized: "Sign in to Bloom on your iPhone to use this.",
      comment: "Error shown on iPhone or Apple Watch when a feature needs an account and nobody is signed in."
    )
  }
}
