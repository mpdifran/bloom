//
//  SignInPromptCell.swift
//  Bloom
//
//  Created by Claude on 2026-12-26.
//

import SwiftUI
import AppUI
import BloomUI

/// Stands in for content that needs an account, such as Bud's insights, while nobody is signed in.
struct SignInPromptCell: View {
  let reason: SignInReason
  /// Called after the user signs in from the cell.
  var onSignIn: () -> Void = { }

  @State private var presentedSheet: AnyView?

  var body: some View {
    VStack(spacing: 16) {
      Text(reason.explanation)
        .font(.headline)
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      Button {
        SignedInAction(presentedSheet: $presentedSheet, reason: reason, action: onSignIn)
      } label: {
        Text("Sign In")
          .horizontallyCentered()
      }
      .buttonStyle(.tertiary)
    }
    .horizontallyCentered()
    .cardContainer()
    .sheet($presentedSheet)
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      SignInPromptCell(reason: .insights)
      SignInPromptCell(reason: .foodSearch)
    }
  }
}
