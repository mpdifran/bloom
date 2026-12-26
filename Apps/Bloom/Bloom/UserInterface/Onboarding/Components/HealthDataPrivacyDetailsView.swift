//
//  HealthDataPrivacyDetailsView.swift
//  Bloom
//

import SwiftUI
import BloomUI
import TelemetryDeck

/// The full account of what Bloom does with health data, opened from the onboarding Health screen.
struct HealthDataPrivacyDetailsView: View {
  var body: some View {
    BloomScrollView(padding: .vertical) {
      VStack(alignment: .leading) {
        Text("Let's talk privacy.")
          .primaryOnboardingTextStyle()
          .padding(.top)

        PrivacyDetailCard(
          symbol: .heartFill,
          title: "On-Device",
          detail: "I analyze your Personal Data on your device by default."
        )
        PrivacyDetailCard(
          symbol: .brainFill,
          title: "AI Analysis",
          detail: "If you subscribe to Bloom Plus, I’ll securely send your data to our servers only when needed for AI analysis. Your data is never used to train AI models."
        )
        PrivacyDetailCard(
          symbol: .personFill,
          title: "No Personal Details",
          detail: "Your data never includes personal details like your name or email, just what's needed for analysis."
        )
        PrivacyDetailCard(
          symbol: .handRaisedFill,
          title: "Data Retention",
          detail: "We only keep your data for as long as needed to create your insights, then it’s cleared automatically."
        )
        PrivacyDetailCard(
          symbol: .squareAndArrowDownOnSquareFill,
          title: "Writing Data",
          detail: "Bloom can help record things like weight, hydration, or what you eat."
        )

        Link("Questions? Email Us!", destination: .emailBloom(subject: "Privacy Questions"))
          .font(.subheadline)
          .bold()
          .frame(height: 40)
          .horizontallyCentered()
      }
      .padding(.horizontal)
    }
    .groupedBackground()
    .presentationDragIndicator(.visible)
    .onAppear {
      TelemetryDeck.signal("OB HealthKit Learn More")
    }
  }
}

#Preview {
  PreviewSheetPresent {
    HealthDataPrivacyDetailsView()
  }
}
