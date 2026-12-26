//
//  OnboardingBioAgeResultView.swift
//  Bloom
//
//  Created by Claude on 2026-12-26.
//

import SwiftUI
import AppUI
import BloomUI
import CoreHealth
import BloomFoundation
import TelemetryDeck

/// Shows the biological age promised by `OnboardingBioAgeIntroView`. Comes after the birth year,
/// which the calculation needs. Apple doesn't say whether Health access was given, so no result
/// covers both "didn't share" and "has no data yet".
struct OnboardingBioAgeResultView: View {
  let onContinue: () -> Void

  @State private var phase = Phase.calculating
  @State private var shownBioAge: Double?
  @State private var isTakingLong = false
  @State private var didContinue = false
  /// Where the meter is while there's no age yet, in years either side of the middle.
  @State private var bounceOffset = 0.0

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    BloomScrollView {
      VStack(spacing: 20) {
        // One meter for both, so it settles from bouncing about onto the age.
        if phase.isNotEnoughData {
          BudImage(.budThinking, dimension: 200)
        } else {
          meterSection
        }

        switch phase {
        case .calculating:
          calculatingSection
        case .calculated(let result):
          resultSection(result)
        case .notEnoughData:
          notEnoughDataSection
        }
      }
      .padding(.top, 40)
    }
    .animation(.default, value: phase.name)
    .sensoryFeedback(.success, trigger: shownBioAge)
    .sensoryFeedback(.impact, trigger: didContinue)
    // Nobody waits on a slow Health query to get through onboarding.
    .shelf(isVisible: !phase.isCalculating || isTakingLong) {
      Button {
        didContinue.toggle()
        onContinue()
      } label: {
        Text("Continue")
          .horizontallyCentered()
      }
      .buttonStyle(.primary)
    }
    .task {
      await calculate()
    }
    .task {
      await bounceMeter()
    }
    .task {
      await Delay(8000)
      isTakingLong = true
    }
    .onAppear {
      TelemetryDeck.signal("OB Bio Age Result")
    }
  }
}

private extension OnboardingBioAgeResultView {

  enum Phase {
    case calculating
    case calculated(BiologicalAgeResult)
    case notEnoughData

    /// Sent to analytics: never the age itself.
    var name: String {
      switch self {
      case .calculating: "calculating"
      case .calculated: "calculated"
      case .notEnoughData: "notEnoughData"
      }
    }

    var isCalculating: Bool {
      if case .calculating = self { return true }
      return false
    }

    var isNotEnoughData: Bool {
      if case .notEnoughData = self { return true }
      return false
    }

    var result: BiologicalAgeResult? {
      if case .calculated(let result) = self { return result }
      return nil
    }
  }

  func calculate() async {
    let calculator = BiologicalAgeCalculator.shared

    // Long enough to see the meter bounce.
    async let minimumWait: Void = Delay(2500)
    // Refreshing does nothing until the stored result has been loaded.
    await calculator.loadLatestResult()
    // Forced, as an earlier result may predate the birth year or the Health data just shared.
    await calculator.refreshBiologicalAge(forceRecalculate: true)
    let result = await calculator.biologicalAge
    await minimumWait

    guard !Task.isCancelled else { return }

    if let result {
      phase = .calculated(result)
    } else {
      phase = .notEnoughData
    }
    TelemetryDeck.signal("OB Bio Age Outcome", parameters: ["outcome": phase.name])

    // A moment later, so the meter is on screen to animate to it.
    await Delay(300)
    shownBioAge = result?.biologicalAge
  }

  func bounceMeter() async {
    guard !reduceMotion else { return }

    var side = -1.0
    while phase.isCalculating, !Task.isCancelled {
      bounceOffset = side * .random(in: 2...9)
      side *= -1
      await Delay(550)
    }
  }
}

private extension OnboardingBioAgeResultView {

  var meterSection: some View {
    VStack(spacing: 8) {
      Text("Your Biological Age")
        .secondaryOnboardingTextStyle()
        .foregroundStyle(.secondary)

      BiologicalAgeMeter(
        chronologicalAge: phase.result?.actualAge ?? 0,
        biologicalAge: phase.isCalculating ? bounceOffset : shownBioAge,
        centerContentKind: phase.isCalculating ? .thinking : .bioAge
      )
      .frame(square: 240)
      .accessibilityHidden(phase.isCalculating)
    }
    .horizontallyCentered()
    .transition(.opacity)
  }

  var calculatingSection: some View {
    VStack(spacing: 20) {
      if reduceMotion {
        ProgressView()
          .controlSize(.large)
      }
      Text("Working out your biological age...")
        .secondaryOnboardingTextStyle()
        .multilineTextAlignment(.center)
    }
    .horizontallyCentered()
    .transition(.opacity)
  }

  @ViewBuilder
  func resultSection(_ result: BiologicalAgeResult) -> some View {
    VStack(spacing: 8) {
      Text(title(for: result))
        .primaryOnboardingTextStyle()
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      if result.confidence != .high {
        Text("This is an early estimate from the data I have so far. It gets more accurate as more comes in.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .horizontallyCentered()

    factorsSection(
      "Positive Factors",
      contributions: contributions(in: result) { $0 < -0.1 },
      isPositive: true
    )
    factorsSection(
      "Areas for Improvement",
      contributions: contributions(in: result) { $0 > 0.1 },
      isPositive: false
    )

    MedicalDisclaimerFooterView()
  }

  @ViewBuilder
  func factorsSection(
    _ title: LocalizedStringKey,
    contributions: [MetricContribution],
    isPositive: Bool
  ) -> some View {
    if contributions.isNotEmpty {
      VStack(alignment: .leading) {
        Text(title)
          .font(.headline)
          .fontDesign(.rounded)
          .padding(.horizontal)

        ForEach(contributions) { contribution in
          MetricContributionCell(contribution: contribution, isPositive: isPositive)
        }
      }
      .horizontalAlignment(.leading)
    }
  }

  var notEnoughDataSection: some View {
    VStack(spacing: 20) {
      Text("Your biological age is on its way")
        .primaryOnboardingTextStyle()

      Text("I don’t have enough health data to estimate it yet. As your sleep, workouts, and heart data come in, I’ll show it in the app.")
        .secondaryOnboardingTextStyle()

      Text("You can change what you share with Bloom at any time in the Health app.")
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    .horizontallyCentered()
    .transition(.opacity)
  }

  /// The two biggest factors that pass `isIncluded`, the biggest first.
  func contributions(
    in result: BiologicalAgeResult,
    where isIncluded: (Double) -> Bool
  ) -> [MetricContribution] {
    let sorted = (result.metricContributions ?? [])
      .filter { isIncluded($0.weightedDelta) }
      .sorted { abs($0.weightedDelta) > abs($1.weightedDelta) }
    return Array(sorted.prefix(2))
  }

  func title(for result: BiologicalAgeResult) -> String {
    // Rounded as the meter shows it, so the words match the number.
    let difference = (result.ageDelta * 10).rounded() / 10
    if difference < 0 {
      return String(
        localized: "Younger than your actual age. Nice work!",
        comment: "Onboarding, under the user's biological age when it is lower than their actual age."
      )
    }
    if difference > 0 {
      return String(
        localized: "Let’s work on bringing that down",
        comment: "Onboarding, under the user's biological age when it is higher than their actual age."
      )
    }
    return String(
      localized: "Right in step with your actual age",
      comment: "Onboarding, under the user's biological age when it equals their actual age."
    )
  }
}

#Preview {
  PreviewEnvironment {
    OnboardingBioAgeResultView { }
  }
}
