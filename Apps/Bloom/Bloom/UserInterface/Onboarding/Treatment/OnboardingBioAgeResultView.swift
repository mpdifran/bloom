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

  var body: some View {
    BloomScrollView(padding: .bottom) {
      switch phase {
      case .calculating:
        calculatingSection
          .padding(.horizontal)
          .padding(.top, 56)
      case .calculated(let result):
        VStack(spacing: 20) {
          resultSection(result)
        }
        .padding(.horizontal)
        .padding(.top, 56)
      case .notEnoughData:
        notEnoughDataSection
      }
    }
    .removeScrollEdgeEffect(shouldHide: phase.isNotEnoughData)
    // Its scenery runs up behind the status bar.
    .ignoresSafeArea(.all, edges: phase.isNotEnoughData ? .top : [])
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
  }

  func calculate() async {
    let calculator = BiologicalAgeCalculator.shared

    async let minimumWait: Void = Delay(1500)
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
}

private extension OnboardingBioAgeResultView {

  var calculatingSection: some View {
    VStack(spacing: 20) {
      BudImage(.budThinking, dimension: 200)
      ProgressView()
        .controlSize(.large)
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
      Text("Your Biological Age")
        .secondaryOnboardingTextStyle()
        .foregroundStyle(.secondary)

      BiologicalAgeMeter(
        chronologicalAge: result.actualAge,
        biologicalAge: shownBioAge
      )
      .frame(square: 240)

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
    ZStack {
      Image(.eveningScenery)
        .resizable()
        .scaledToFit()
        .parallaxOverscroll()
        .zStackAlignment(.top)

      VStack(spacing: 20) {
        BudImage(.budSmoothie, dimension: 200)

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
      .padding(.horizontal)
      .padding(.top, 120)
    }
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
