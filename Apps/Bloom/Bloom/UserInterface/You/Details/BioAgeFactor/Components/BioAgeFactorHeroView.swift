//
//  BioAgeFactorHeroView.swift
//  Bloom
//

import SwiftUI
import BloomFoundation
import CoreHealth

/// What the factor is doing to the biological age right now, and the reading behind it.
struct BioAgeFactorHeroView: View {
  let viewModel: BioAgeFactorViewModel

  private var summary: LocalizedStringKey {
    switch viewModel.effect {
    case .younger: "Taking years off your biological age"
    case .older: "Adding years to your biological age"
    case .neutral: "Barely moving your biological age right now"
    case nil: "There's no recent data for this factor, so it isn't part of your biological age."
    }
  }

  var body: some View {
    VStack(spacing: 6) {
      if let contribution = viewModel.contribution, let effect = viewModel.effect {
        Text(contribution.weightedDelta.signedYearsText())
          .font(.system(size: 48, weight: .heavy, design: .rounded))
          .foregroundStyle(effect.color)
          .minimumScaleFactor(0.5)
          .lineLimit(1)
      }

      Text(summary)
        .font(.headline)
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)

      if let contribution = viewModel.contribution {
        if let rank = viewModel.rank, let count = viewModel.result.metricContributions?.count, viewModel.effect != .neutral {
          Text("No. \(rank) of \(count) factors by effect")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }

        Divider()
          .padding(.vertical, 8)

        Text(viewModel.metric.readingText(contribution.rawValue))
          .font(.title2)
          .bold()
          .fontDesign(.rounded)

        Text(viewModel.metric.readingSource)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }
    }
    .frame(maxWidth: .infinity)
    .cardContainer()
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeFactorHeroView(viewModel: .preview(.vo2Max))
      BioAgeFactorHeroView(viewModel: .preview(.restingHeartRate))
      BioAgeFactorHeroView(viewModel: .preview(.alcohol))
    }
  }
}
