//
//  SignInRequiredError.swift
//  CoreNetwork
//
//  Created by Claude on 2026-12-26.
//

import Foundation

/// Thrown instead of sending a request that needs an account while nobody is signed in, so nothing
/// leaves the device. The app gives it its user-facing message.
public struct SignInRequiredError: Error {
  public init() { }

  static func check() async throws {
    guard await AuthTokenManager.shared.isAuthenticated else { throw SignInRequiredError() }
  }
}
