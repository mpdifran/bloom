//
//  OnboardingBioAgeIntroView.swift
//  Bloom
//
//  Created by Claude on 2026-12-26.
//

import SwiftUI
import AppUI
import BloomUI
import BloomFoundation
import SFSafeSymbols
import TelemetryDeck

/// Says what the user gets for sharing their health data, before `OnboardingHealthKitTreatmentView`
/// asks for it.
struct OnboardingBioAgeIntroView: View {
  let onContinue: () -> Void

  @State private var exampleBioAge: Double?
  @State private var didContinue = false

  private let exampleAge = 40.0

  var body: some View {
    BloomScrollView(padding: .bottom) {
      ZStack {
        Image(.morningScenery)
          .resizable()
          .scaledToFit()
          .parallaxOverscroll()
          .zStackAlignment(.top)

        VStack(spacing: 20) {
          BudImage(.budCoach, dimension: 160)
          titleSection
          exampleSection
          dataSection
        }
        .padding(.horizontal)
        .padding(.top, 100)
      }
    }
    .removeScrollEdgeEffect(shouldHide: true)
    .ignoresSafeArea(.all, edges: .top)
    .sensoryFeedback(.impact, trigger: didContinue)
    .shelf {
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
      await Delay(400)
      exampleBioAge = exampleAge - 4
    }
    .onAppear {
      TelemetryDeck.signal("OB Bio Age Intro")
    }
  }
}

private extension OnboardingBioAgeIntroView {

  var titleSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("How old is your body, really?")
        .primaryOnboardingTextStyle()

      Text("Your biological age can be higher or lower than your actual age. I’ll estimate yours from your health data, and show you what can bring it down.")
        .secondaryOnboardingTextStyle()
    }
    .multilineTextAlignment(.leading)
    .fixedSize(horizontal: false, vertical: true)
    .horizontalAlignment(.leading)
  }

  var exampleSection: some View {
    VStack {
      BiologicalAgeMeter(
        chronologicalAge: exampleAge,
        biologicalAge: exampleBioAge
      )
      .frame(square: 150)

      Text("Example")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .horizontallyCentered()
    .cardContainer()
    .accessibilityElement(children: .combine)
  }

  var dataSection: some View {
    VStack(alignment: .leading, spacing: 16) {
      dataRow(
        symbol: .heartFill,
        color: .mutedPink,
        text: "Heart: resting heart rate, cardio fitness, and recovery"
      )
      dataRow(
        symbol: .figureRun,
        color: .mutedGreen,
        text: "Activity: workouts, movement, and walking speed"
      )
      dataRow(
        symbol: .moonZzzFill,
        color: .mutedIndigo,
        text: "Sleep: quality, length, and consistency"
      )
    }
    .horizontalAlignment(.leading)
    .cardContainer()
  }

  func dataRow(symbol: SFSymbol, color: Color, text: LocalizedStringKey) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemSymbol: symbol)
        .foregroundStyle(color)
        .frame(width: 24)
      Text(text)
        .fontDesign(.rounded)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

#Preview {
  PreviewEnvironment {
    OnboardingBioAgeIntroView { }
  }
}
