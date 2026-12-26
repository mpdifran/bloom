//
//  OnboardingRootViewTreatment.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-11-19.
//

import SwiftUI
import CoreHealth

extension OnboardingRootViewTreatment {
  /// The raw value is stored, so someone who updates partway through onboarding resumes where they
  /// were, and a new step takes a new number whatever its place. 2 was the separate privacy screen,
  /// now part of `healthKit`, and 8 was signing in, which now waits until a feature needs it: don't
  /// reuse them.
  enum Step: Int, CaseIterable {
    case warmOpening = 0
    case personalization = 1
    case healthKit = 3
    case personalDetails = 4
    case goalSetup = 5
    case notifications = 6
    case otherPermissions = 7
    case finish = 9
    case bioAgeIntro = 10
    case bioAgeResult = 11

    init(storedValue: Int) {
      switch storedValue {
      case 2: self = .healthKit
      case 8: self = .finish
      default: self = Step(rawValue: storedValue) ?? .warmOpening
      }
    }

    var stepNumber: Int? {
      switch self {
      case .warmOpening: return 1
      case .personalization: return 2
      case .bioAgeIntro, .healthKit: return 3
      case .personalDetails: return 4
      case .bioAgeResult: return 5
      case .goalSetup: return 6
      case .notifications, .otherPermissions: return 7
      case .finish: return nil
      }
    }

    static let stepCount = 7
  }
}

struct OnboardingRootViewTreatment: View {
  let onComplete: () -> Void

  @AppStorage("OnboardingRootViewTreatment.currentStep") private var currentStepRawValue = Step.warmOpening.rawValue
  @AppStorage("OnboardingRootViewTreatment.wasYesInWarmingStep") private var wasYesInWarmingStep = false
  @AppStorage("OnboardingRootViewTreatment.personalizationFocus") private var personalizationFocusRawValue: String?

  @ObservedObject private var healthManager = HealthManager.shared

  @Environment(\.dismiss) private var dismiss

  var step: Step {
    Step(storedValue: currentStepRawValue)
  }

  var body: some View {
    Group {
      switch step {
      case .warmOpening:
        OnboardingWarmOpeningView { (wasYes) in
          wasYesInWarmingStep = wasYes
          setStep(.personalization)
        }
      case .personalization:
        OnboardingPersonalizationView(isYes: wasYesInWarmingStep) { (focus) in
          self.personalizationFocusRawValue = focus?.rawValue
          setStep(.bioAgeIntro)
        }
      case .bioAgeIntro:
        OnboardingBioAgeIntroView {
          setStep(.healthKit)
        }
      case .healthKit:
        OnboardingHealthKitTreatmentView(focus: PersonalizationFocus(rawValue: personalizationFocusRawValue ?? "")) {
          await healthManager.syncPersonalDataFromHealthKit()
          setStep(.personalDetails)
        }
      case .personalDetails:
        OnboardingUserDetailsView {
          setStep(.bioAgeResult)
        }
      case .bioAgeResult:
        OnboardingBioAgeResultView {
          setStep(.goalSetup)
        }
      case .goalSetup:
        OnboardingGoalSetupView {
          setStep(.notifications)
        }
      case .notifications:
        OnboardingNotificationPermissionView {
          setStep(.otherPermissions)
        }
      case .otherPermissions:
        OnboardingCalendarWeatherView {
          setStep(.finish)
        }
      case .finish:
        OnboardingFinishView {
          clearSavedState()
          onComplete()
        }
      }
    }
    .presentationCompactAdaptation(.fullScreenCover)
    .overlay {
      if let stepNumber = step.stepNumber {
        ContrastingPillLabel("Step \(stepNumber) of \(Step.stepCount)")
          .contentTransition(.numericText())
          .zStackAlignment(.top)
      }
    }
    .animation(.default, value: step)
  }
}

private extension OnboardingRootViewTreatment {

  func setStep(_ step: Step) {
    withAnimation {
      self.currentStepRawValue = step.rawValue
    }
  }

  func clearSavedState() {
    currentStepRawValue = Step.warmOpening.rawValue
    wasYesInWarmingStep = false
    personalizationFocusRawValue = nil
  }
}

#Preview {
  PreviewEnvironment {
    OnboardingRootViewTreatment() { }
  }
}
