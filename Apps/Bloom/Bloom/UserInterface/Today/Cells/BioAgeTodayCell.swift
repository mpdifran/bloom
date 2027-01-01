//
//  BioAgeTodayCell.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreHealth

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

      ForEach(change.steps) { step in
        row(step)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
  }
}

private extension BioAgeTodayCell {

  func row(_ step: BioAgeDayChange.Step) -> some View {
    HStack(spacing: 10) {
      BioAgeStepIcon(step: step)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Group {
          if let factor = step.factor {
            Text(factor.metric.displayName)
          } else {
            Text("Everything Else")
          }
        }
        .bold()
        .fontDesign(.rounded)

        Group {
          if let factor = step.factor {
            Text(factor.comment)
          } else {
            Text("Your age moves gradually, so earlier days still count")
          }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 0)

      Text(BioAgeDayChange.signedDaysText(step.days))
        .font(.headline)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .foregroundStyle(step.tint)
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
      BioAgeTodayCell(change: .previewBalanced)
      BioAgeTodayCell(change: .previewUnchanged)
    }
  }
}
