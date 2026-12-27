//
//  SignInIfNeeded.swift
//  Bloom
//
//  Created by Claude on 2026-12-26.
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreNetwork

/// Asks the user to sign in if they haven't, and returns once the sheet has gone. Returns whether
/// they are signed in: `false` means they closed it.
@MainActor
func SignInIfNeeded(presentedSheet: Binding<AnyView?>, reason: SignInReason) async -> Bool {
  guard !AuthTokenManager.shared.isAuthenticated else { return true }

  return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
    let presentation = SignInPresentation { isSignedIn in
      continuation.resume(returning: isSignedIn)
    }
    presentedSheet.wrappedValue = SignInView(reason: reason, presentation: presentation).asAny
  }
}

/// Knows when the sign-in sheet has really gone. A sheet presented as a full screen cover closes, as
/// it is after the paywall, can disappear and come straight back. Taking that for the user closing
/// it would drop what they were doing with the sheet still up.
@MainActor
final class SignInPresentation {
  private var onDismiss: ((Bool) -> Void)?
  private var isVisible = false
  private var hasAppeared = false

  /// - Parameter onDismiss: Called once, when the sheet has gone and another can be presented, with
  ///   whether the user is signed in.
  init(onDismiss: @escaping (Bool) -> Void) {
    self.onDismiss = onDismiss
  }

  /// - Parameter onFirstAppear: Called the first time only, so coming back isn't counted as a view.
  func didAppear(onFirstAppear: () -> Void) {
    isVisible = true
    guard !hasAppeared else { return }

    hasAppeared = true
    onFirstAppear()
  }

  func didDisappear() {
    isVisible = false

    Task {
      await Delay(400)
      guard !isVisible else { return }

      onDismiss?(AuthTokenManager.shared.isAuthenticated)
      onDismiss = nil
    }
  }
}

/// Runs an action that needs an account, asking the user to sign in first if they haven't. Closing
/// the sheet drops the action. For something that also needs Bloom Plus, use `EntitledAction`.
@MainActor
func SignedInAction(
  presentedSheet: Binding<AnyView?>,
  reason: SignInReason,
  action: @escaping () -> Void
) {
  guard !AuthTokenManager.shared.isAuthenticated else {
    action()
    return
  }

  Task {
    if await SignInIfNeeded(presentedSheet: presentedSheet, reason: reason) {
      action()
    }
  }
}
