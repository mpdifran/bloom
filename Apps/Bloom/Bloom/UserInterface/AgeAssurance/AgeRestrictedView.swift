//
//  AgeRestrictedView.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomUI

/// Shown instead of the app when Apple reports that the person is under 18.
struct AgeRestrictedView: View {
  let onCheckAgain: () async -> Void

  var body: some View {
    VStack(spacing: 20) {
      Spacer()

      BudImage(.budThinking, dimension: 160)

      Text("Bloom is for adults")
        .primaryOnboardingTextStyle()

      Text("Your Apple Account says you’re under 18, so you can’t use Bloom yet. If that’s wrong, update your age range in Settings and check again.")
        .secondaryOnboardingTextStyle()
        .foregroundStyle(.secondary)

      Spacer()

      AsyncButton {
        await onCheckAgain()
      } label: {
        Text("Try Again")
          .horizontallyCentered()
      }
      .buttonStyle(.primary)

      Link("Questions? Email Us!", destination: .emailBloom(subject: "Age Questions"))
        .font(.subheadline)
        .bold()
        .frame(height: 40)
    }
    .multilineTextAlignment(.center)
    .padding()
    .horizontallyCentered()
    .groupedBackground()
  }
}

#Preview {
  PreviewEnvironment {
    AgeRestrictedView { }
  }
}
