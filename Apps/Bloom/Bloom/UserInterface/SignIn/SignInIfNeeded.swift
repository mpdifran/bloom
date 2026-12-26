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

  let isSignedIn = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
    presentedSheet.wrappedValue = SignInView(reason: reason) { isSignedIn in
      continuation.resume(returning: isSignedIn)
    }.asAny
  }
  // Whatever comes next may present from the same binding.
  await Delay(300)
  return isSignedIn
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
