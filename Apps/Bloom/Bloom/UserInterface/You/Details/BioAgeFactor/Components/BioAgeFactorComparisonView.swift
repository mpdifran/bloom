//
//  BioAgeFactorComparisonView.swift
//  Bloom
//

import SwiftUI
import BloomFoundation
import CoreHealth

/// Every factor's years side by side, with this one picked out.
struct BioAgeFactorComparisonView: View {
  let viewModel: BioAgeFactorViewModel

  private let barHeight: CGFloat = 12

  /// The one that takes the most off first.
  private var contributions: [MetricContribution] {
    (viewModel.result.metricContributions ?? []).sorted { $0.weightedDelta < $1.weightedDelta }
  }

  private var largest: Double {
    max(contributions.map { abs($0.weightedDelta) }.max() ?? 0, 0.1)
  }

  var body: some View {
    if viewModel.contribution != nil, contributions.count > 1 {
      VStack(alignment: .leading, spacing: 12) {
        Text("Next to Your Other Factors")
          .font(.title3)
          .bold()
          .fontDesign(.rounded)

        VStack(spacing: 8) {
          ForEach(contributions) { contribution in
            row(contribution, isCurrent: contribution.metric == viewModel.metric)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardContainer()
    }
  }
}

private extension BioAgeFactorComparisonView {

  func row(_ contribution: MetricContribution, isCurrent: Bool) -> some View {
    HStack(spacing: 8) {
      Text(contribution.metric.displayName)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: 130, alignment: .leading)

      bar(contribution)
        .opacity(isCurrent ? 1 : 0.35)

      Text(contribution.weightedDelta.formatted(
        .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))
      ))
      .monospacedDigit()
      .frame(width: 40, alignment: .trailing)
    }
    .font(.caption)
    .fontWeight(isCurrent ? .heavy : .regular)
    .foregroundStyle(isCurrent ? .primary : .secondary)
    .accessibilityElement(children: .combine)
  }

  /// Grows from the middle: left for younger, right for older, as in the numbers beside it.
  func bar(_ contribution: MetricContribution) -> some View {
    GeometryReader { geometry in
      let half = geometry.size.width / 2
      let length = max(3, half * abs(contribution.weightedDelta) / largest)

      ZStack(alignment: .leading) {
        Rectangle()
          .fill(.quaternary)
          .frame(width: 1)
          .offset(x: half)

        RoundedRectangle(cornerRadius: 4)
          .fill(BioAgeFactorEffect(years: contribution.weightedDelta).color)
          .frame(width: length, height: barHeight)
          .offset(x: contribution.weightedDelta < 0 ? half - length : half)
      }
      .frame(maxHeight: .infinity)
    }
    .frame(height: barHeight + 4)
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeFactorComparisonView(viewModel: .preview(.vo2Max))
    }
  }
}
