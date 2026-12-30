//
//  BioAgeFactorMathView.swift
//  Bloom
//

import SwiftUI
import BloomFoundation
import CoreHealth

/// How the factor's years come about: what the reading suggests, times how much the factor counts for.
struct BioAgeFactorMathView: View {
  let viewModel: BioAgeFactorViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("How It Adds Up")
        .font(.title3)
        .bold()
        .fontDesign(.rounded)

      if let contribution = viewModel.contribution {
        HStack(alignment: .firstTextBaseline) {
          part(contribution.ageDelta.signedYearsText(), label: "Your reading suggests")
          symbol("×")
          part(weight, label: "This factor counts for")
          symbol("=")
          part(
            contribution.weightedDelta.signedYearsText(decimals: 2),
            label: "On your biological age",
            color: viewModel.effect?.color ?? .primary
          )
        }

        Text("Your biological age moves toward the total of all your factors a little each day, so a change here takes several days to show in full.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Text("With recent data, this factor would count for \(weight) of your biological age.")
          .font(.subheadline)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
  }
}

private extension BioAgeFactorMathView {

  var weight: String {
    viewModel.metric.weight.formatted(.percent.precision(.fractionLength(0)))
  }

  func symbol(_ symbol: String) -> some View {
    Text(verbatim: symbol)
      .font(.headline)
      .foregroundStyle(.secondary)
  }

  func part(_ value: String, label: LocalizedStringKey, color: Color = .primary) -> some View {
    VStack(spacing: 4) {
      Text(value)
        .font(.headline)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      Text(label)
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeFactorMathView(viewModel: .preview(.vo2Max))
      BioAgeFactorMathView(viewModel: .preview(.smoking))
    }
  }
}
