//
//  EntitledPresent.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-03-22.
//

import SwiftUI
import AppUI
import BloomFoundation

/// Presents something that needs Bloom Plus. See `EntitledAction`.
@MainActor
func EntitledPresent<Content>(
  presentedSheet: Binding<AnyView?>,
  signInReason: SignInReason? = nil,
  content: @escaping () -> Content
) where Content: View {
  EntitledAction(presentedSheet: presentedSheet, signInReason: signInReason) {
    presentedSheet.wrappedValue = content().asAny
  }
}

/// Runs an action that needs Bloom Plus, showing the paywall first if they haven't subscribed.
///
/// - Parameter signInReason: Set when the action also needs an account: the user is then asked to
///   sign in, after subscribing if they do, and saying no drops the action. When `nil`, someone who
///   subscribes is still offered an account, as most of Bloom Plus needs one, but the action runs
///   whatever they answer.
@MainActor
func EntitledAction(
  presentedSheet: Binding<AnyView?>,
  focus: BloomPlusPaywall.Focus = .standard,
  signInReason: SignInReason? = nil,
  action: @escaping () -> Void
) {
  // Without a wait, so nothing changes for someone who has both.
  if EntitlementController.shared.hasBloomPro == true {
    if let signInReason {
      SignedInAction(presentedSheet: presentedSheet, reason: signInReason, action: action)
    } else {
      action()
    }
    return
  }

  Task {
    await AsyncEntitledAction(
      presentedSheet: presentedSheet,
      focus: focus,
      signInReason: signInReason,
      action: action
    )
  }
}

/// `EntitledAction` that returns once the action has finished, or the user has backed out.
@MainActor
func AsyncEntitledAction(
  presentedSheet: Binding<AnyView?>,
  focus: BloomPlusPaywall.Focus = .standard,
  signInReason: SignInReason? = nil,
  action: @escaping () async -> Void
) async {
  if EntitlementController.shared.hasBloomPro != true {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      // The paywall calls back for the X and for a purchase, so a purchase that lands as it closes
      // is a second call.
      var pendingContinuation: CheckedContinuation<Void, Never>? = continuation
      presentedSheet.wrappedValue = BloomPlusPaywall(focus: focus, onDismiss: {
        pendingContinuation?.resume()
        pendingContinuation = nil
      }).asAny
    }
    guard EntitlementController.shared.hasBloomPro == true else { return }

    await Delay(300)
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      presentedSheet.wrappedValue = WelcomeToBloomPlusView {
        continuation.resume()
      }.asAny
    }
    await Delay(300)

    let isSignedIn = await SignInIfNeeded(presentedSheet: presentedSheet, reason: signInReason ?? .subscription)
    guard isSignedIn || signInReason == nil else { return }
  } else if let signInReason {
    guard await SignInIfNeeded(presentedSheet: presentedSheet, reason: signInReason) else { return }
  }

  await action()
}
