//
//  View+AgeAssurance.swift
//  Bloom
//

import SwiftUI
import DeclaredAgeRange

extension View {

  /// Replaces the view with `AgeRestrictedView` for anyone Apple reports as under 18.
  func requiresAdultAgeRange() -> some View {
    modifier(AgeAssuranceModifier())
  }
}

/// Asks Apple for the person's age range at each launch, for new and existing users alike, but only
/// where the law requires it. California also forbids asking when it isn't required, and elsewhere
/// asking would show a permission sheet for nothing: onboarding already needs a birth year.
private struct AgeAssuranceModifier: ViewModifier {
  @Environment(\.requestAgeRange) private var requestAgeRange

  @State private var signal = AgeSignal.unknown

  func body(content: Content) -> some View {
    Group {
      if signal == .minor {
        AgeRestrictedView {
          await checkAge()
        }
      } else {
        content
      }
    }
    .task {
      await checkAge()
    }
  }

  private func checkAge() async {
    // Apple's regional rules all start on later versions than this.
    guard #available(iOS 26.2, *) else { return }

    do {
      guard try await AgeRangeService.shared.isEligibleForAgeFeatures else {
        signal = .unknown
        return
      }

      let response = try await requestAgeRange(ageGates: AgeSignal.minimumAge)
      if case .sharing(let range) = response {
        signal = AgeSignal(lowerBound: range.lowerBound, upperBound: range.upperBound)
      } else {
        signal = .unknown
      }
    } catch {
      // No answer, for example when offline. Keep the last one, so a failed re-check doesn't let a minor in.
    }
  }
}
