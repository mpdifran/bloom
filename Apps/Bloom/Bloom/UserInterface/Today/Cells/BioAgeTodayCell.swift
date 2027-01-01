//
//  BioAgeTodayCell.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreHealth
import SFSafeSymbols

/// How the biological age changed since yesterday, and what the person did that changed it.
struct BioAgeTodayCell: View {
  let change: BioAgeDayChange

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      BioAgeDiffView(change: change)

      Divider()

      if change.mainFactors.isEmpty {
        Text("Nothing from yesterday moved it by a day or more.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      ForEach(change.mainFactors) { factor in
        row(
          symbol: factor.days < 0 ? .arrowDownCircleFill : .arrowUpCircleFill,
          title: Text(factor.metric.displayName),
          comment: Text(factor.comment),
          days: factor.days,
          tint: Color.bioAgeChange(days: factor.days)
        )
      }

      if change.remainingDays != 0 {
        row(
          symbol: .ellipsisCircleFill,
          title: Text("Everything Else"),
          comment: Text("Your age moves gradually, so earlier days still count"),
          days: change.remainingDays,
          tint: .mutedBlue
        )
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
  }
}

private extension BioAgeTodayCell {

  func row(symbol: SFSymbol, title: Text, comment: Text, days: Int, tint: Color) -> some View {
    HStack(spacing: 10) {
      Image(systemSymbol: symbol)
        .font(.title2)
        .foregroundStyle(tint, tint.tertiary)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        title
          .bold()
          .fontDesign(.rounded)
        comment
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 0)

      Text(BioAgeDayChange.signedDaysText(days))
        .font(.headline)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .foregroundStyle(tint)
        .fixedSize()
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeTodayCell(change: .previewYounger)
      BioAgeTodayCell(change: .previewOlder)
      BioAgeTodayCell(change: .previewUnchanged)
    }
  }
}
