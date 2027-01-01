//
//  BioAgeTodayCell.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomUI

/// How the biological age changed since yesterday, and under it Bud on what the person did that changed it.
///
/// It comes with Bud's daily report, as the sleep summary does.
struct BioAgeTodayCell: View {
  /// Worked out again after a launch, so it can come a moment after a report that was saved.
  let change: BioAgeDayChange?
  /// From Bud's daily report. When Bud had nothing to say, the card says what moved the age the most.
  let summary: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let change {
        BioAgeDiffView(change: change)
          .overlay(alignment: .topTrailing) {
            DisclosureIndicator()
              .padding(.top, 8)
          }
      }

      if let text = summary ?? change?.mainComment {
        if change != nil {
          Divider()
        }
        commentary(Text(text))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
    .animation(.default, value: summary)
    .animation(.default, value: change?.todayAge)
  }
}

private extension BioAgeTodayCell {

  func commentary(_ text: Text) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Biological Age")
        .font(.headline)
        .bold()
        .fontDesign(.rounded)

      text
        .font(.body)
        .fontDesign(.rounded)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeTodayCell(
        change: .previewYounger,
        summary: "Your workout and a great night's sleep did most of the work. Going to bed later than usual held you back a little."
      )
      BioAgeTodayCell(change: .previewOlder, summary: nil)
      BioAgeTodayCell(change: nil, summary: "Your workout and a great night's sleep did most of the work.")
      BioAgeTodayCell(change: .previewUnchanged, summary: nil)
    }
  }
}
