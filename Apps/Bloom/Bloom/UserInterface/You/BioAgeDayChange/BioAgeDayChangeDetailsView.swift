//
//  BioAgeDayChangeDetailsView.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import BloomUI
import CoreHealth
import SFSafeSymbols

/// Every factor of the biological age, and what yesterday did to it.
struct BioAgeDayChangeDetailsView: View {
  let change: BioAgeDayChange

  @State private var viewModel = BiologicalAgeViewModel.shared
  @State private var presentedNavigationDestination: AnyView?

  var body: some View {
    BloomScrollView {
      BioAgeDiffView(change: change)
        .cardContainer()

      section("Positive Factors", factors: change.factors.filter { $0.days < 0 })
      section("Areas for Improvement", factors: change.factors.filter { $0.days > 0 })

      if change.earlierDays != 0 {
        SectionTitleView("Everything Else")
          .padding(.horizontal)
        cell(
          symbol: .clockArrowCirclepath,
          title: Text("Earlier Days"),
          comment: Text("Your age moves gradually, so earlier days still count"),
          days: change.earlierDays,
          tint: .mutedBlue
        )
      }

      if change.steady.isNotEmpty {
        SectionTitleView("No Effect")
          .padding(.horizontal)
        ForEach(change.steady) { contribution in
          factorButton(contribution.metric) {
            cell(
              symbol: contribution.metric.symbol,
              title: Text(contribution.metric.displayName),
              comment: Text(contribution.metric.readingText(contribution.rawValue)),
              days: 0,
              tint: .mutedBlue,
              showsDisclosureIndicator: true
            )
          }
        }
      }

      moreButton

      MedicalDisclaimerFooterView()
    }
    .groupedBackground()
    .navigationTitle("Since Yesterday")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination($presentedNavigationDestination)
  }
}

private extension BioAgeDayChangeDetailsView {

  @ViewBuilder
  func section(_ title: LocalizedStringKey, factors: [BioAgeDayChange.Factor]) -> some View {
    if factors.isNotEmpty {
      SectionTitleView(title)
        .padding(.horizontal)

      ForEach(factors) { factor in
        factorButton(factor.metric) {
          cell(
            symbol: factor.metric.symbol,
            title: Text(factor.metric.displayName),
            comment: Text(factor.comment),
            days: factor.days,
            tint: Color.bioAgeChange(days: factor.days),
            showsDisclosureIndicator: true
          )
        }
      }
    }
  }

  func factorButton(_ metric: BiologicalAgeMetric, @ViewBuilder label: () -> some View) -> some View {
    Button {
      guard let result = viewModel.biologicalAgeResult else { return }
      presentedNavigationDestination = BioAgeFactorDetailsView(metric: metric, result: result).asAny
    } label: {
      label()
    }
    .buttonStyle(.plain)
  }

  /// To the age itself and its history.
  var moreButton: some View {
    Button {
      presentedNavigationDestination = BiologicalAgeDetailsView().asAny
    } label: {
      HStack {
        Text("Biological Age")
          .bold()
          .fontDesign(.rounded)
        Spacer(minLength: 0)
        DisclosureIndicator()
      }
      .cardContainer()
    }
    .buttonStyle(.plain)
    .padding(.top)
  }

  func cell(
    symbol: SFSymbol,
    title: Text,
    comment: Text,
    days: Int,
    tint: Color,
    showsDisclosureIndicator: Bool = false
  ) -> some View {
    HStack(spacing: 10) {
      BioAgeStepIcon(symbol: symbol, tint: tint)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        title
          .bold()
          .fontDesign(.rounded)
        comment
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 0)

      Text(BioAgeDayChange.signedDaysText(days))
        .font(.headline)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .foregroundStyle(tint)
        .fixedSize()

      if showsDisclosureIndicator {
        DisclosureIndicator()
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .cardContainer()
  }
}

#Preview {
  PreviewEnvironment {
    NavigationStack {
      BioAgeDayChangeDetailsView(change: .previewYounger)
    }
  }
}
