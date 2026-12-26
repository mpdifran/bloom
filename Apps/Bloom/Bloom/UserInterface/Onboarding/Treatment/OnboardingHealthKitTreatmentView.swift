//
//  OnboardingHealthKitTreatmentView.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-11-13.
//

import SwiftUI
import AppUI
import BloomUI
import CoreHealth
import BloomFoundation
import SFSafeSymbols
import TelemetryDeck
import AppFoundations

struct OnboardingHealthKitTreatmentView: View {
  let focus: PersonalizationFocus?
  var onContinue: () async -> Void

  @State private var healthPermissionTrigger = false
  @State private var isWaitingForPermissionSheet = false
  @State private var hasShownPermissionSheet = false
  @State private var didContinue = false
  @State private var presentedSheet: AnyView?
  @State private var error: Error?

  var body: some View {
    BloomScrollView(padding: .bottom) {
      ZStack {
        Image(.afternoonScenery)
          .resizable()
          .scaledToFit()
          .parallaxOverscroll()
          .zStackAlignment(.top)

        VStack(spacing: 20) {
          BudImage(.budHealthApp, dimension: 200)
          explanationSection
          summarySection
        }
        .padding(.horizontal)
        .padding(.top, 120)
      }
    }
    .removeScrollEdgeEffect(shouldHide: true)
    .ignoresSafeArea(.all, edges: .top)
    .sensoryFeedback(.impact, trigger: didContinue)
    .shelf {
      Text("If you agree to Bloom using your Health data this way, tap Continue. You can change what you share anytime in the Health app.")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .horizontallyCentered()
        .padding(.horizontal)

      AsyncButton {
        didContinue.toggle()
        if hasShownPermissionSheet {
          // The sheet failed, and has already said so. Don't trap the user here.
          await onContinue()
        } else {
          await recordOptIn()
          hasShownPermissionSheet = true
          isWaitingForPermissionSheet = true
          healthPermissionTrigger.toggle()
        }
      } label: {
        Group {
          if isWaitingForPermissionSheet {
            CircularSpinnerView()
              .foregroundStyle(.invertedText)
          } else {
            Text("Continue")
          }
        }
        .horizontallyCentered()
      }
      .buttonStyle(.primary)

      linksSection
    }
    .alert(error: $error)
    .sheet($presentedSheet)
    .onAppear {
      TelemetryDeck.signal("OB HealthKit")
    }
    .healthDataAccessRequest(
      store: HealthPermissionChecker.shared.healthStore,
      shareTypes: HealthPermissionChecker.shared.writeTypes(),
      readTypes: HealthPermissionChecker.shared.readTypes(),
      trigger: healthPermissionTrigger
    ) { result in
      Task { @MainActor in
        switch result {
        case .success:
          // Success only means the sheet was answered. Apple hides which types were allowed, so
          // don't check: waiting for "authorized" once left people stuck here.
          await onContinue()
        case .failure(let error):
          self.error = error
        }
        isWaitingForPermissionSheet = false
      }
    }
  }
}

private extension OnboardingHealthKitTreatmentView {

  var explanationSection: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Image(.healthAppIcon)
          .resizable()
          .frame(square: 40)
        Text("Your Data, Your Choice")
          .primaryOnboardingTextStyle()
        Spacer()
      }

      Text(explanationText)
        .secondaryOnboardingTextStyle()
        .multilineTextAlignment(.leading)
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  /// What "this way" refers to in the line above Continue, which is recorded as consent: keep every
  /// purpose, and that AI analysis leaves the device, on this screen rather than only in the details sheet.
  var summarySection: some View {
    VStack(alignment: .leading, spacing: 16) {
      summaryRow(
        symbol: .gaugeWithDotsNeedle33percent,
        text: "I’ll estimate your biological age from your heart, activity, sleep, and body data."
      )
      summaryRow(
        symbol: .chartLineUptrendXyaxis,
        text: "I’ll track your goals and trends, and save what you log, like weight, hydration, or meals."
      )
      summaryRow(
        symbol: .heartFill,
        text: "I analyze your Personal Data on your device by default."
      )
      summaryRow(
        symbol: .brainFill,
        text: "If you subscribe to Bloom Plus, I’ll securely send your data to our servers only when needed for AI analysis. Your data is never used to train AI models."
      )
    }
    .horizontalAlignment(.leading)
    .cardContainer()
  }

  func summaryRow(symbol: SFSymbol, text: LocalizedStringKey) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemSymbol: symbol)
        .foregroundStyle(.tint)
        .frame(width: 24)
      Text(text)
        .fontDesign(.rounded)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  var linksSection: some View {
    HStack {
      Link("Privacy Policy", destination: .privacyPolicy)
        .bold()
        .frame(height: 40)
        .horizontallyCentered()

      Button("Learn More") {
        presentedSheet = HealthDataPrivacyDetailsView().asAny
      }
      .bold()
      .frame(height: 40)
      .horizontallyCentered()
    }
    .font(.subheadline)
  }
}

private extension OnboardingHealthKitTreatmentView {

  var explanationText: String {
    switch focus {
    case .boostEnergyLevels:
      return String(
        localized: "Here's how I'll use your data to spot patterns that affect your daily energy and help you feel more energized.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    case .buildHealthyHabits:
      return String(
        localized: "Here's how I’ll use your data to help you build healthy habits and stay consistent over time.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    case .improveBodyComposition:
      return String(
        localized: "Here's how I’ll use your data to help you understand the signals that influence body composition.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    case .improveSleep:
      return String(
        localized: "Here's how I’ll use your data to help you understand what’s affecting your sleep.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    case .reduceStress:
      return String(
        localized: "Here's how I’ll use your data to help you understand what’s impacting your stress levels.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    case .understandHealthData:
      return String(
        localized: "Here's how I’ll help you make sense of your health data and show you what it all means.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    default:
      return String(
        localized: "Here's how I'll use your data to give you personalized insights about your sleep, activity, stress, and overall wellness.",
        comment: "Intro on the onboarding Health permission screen, tailored to the focus the user picked."
      )
    }
  }
}

private extension OnboardingHealthKitTreatmentView {

  func recordOptIn() async {
    await ConsentManager.shared.recordConsent(
      healthData: true,
      healthDataConsentScreenVersion: "OnboardingHealthKitView.v3"
    )
    ConsentManager.shared.markConsentAsChecked()
  }
}

#Preview {
  PreviewEnvironment {
    OnboardingHealthKitTreatmentView(focus: .improveSleep) { }
  }
}
