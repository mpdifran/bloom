//
//  BioAgeTodayCell.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomUI

/// How the biological age changed since yesterday, and Bud on what the person did that changed it.
struct BioAgeTodayCell: View {
  let change: BioAgeDayChange
  /// From Bud's daily report. Without one, the card says what moved the age the most.
  let summary: String?
  var isLoading = false

  /// Nothing while Bud's is on its way, rather than one text and then another.
  private var text: String? {
    summary ?? (isLoading ? nil : change.mainComment)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      BioAgeDiffView(change: change)
        .overlay(alignment: .topTrailing) {
          DisclosureIndicator()
            .padding(.top, 8)
        }

      if let text {
        Text(text)
          .font(.body)
          .fontDesign(.rounded)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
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
      BioAgeTodayCell(change: .previewBalanced, summary: nil, isLoading: true)
      BioAgeTodayCell(change: .previewUnchanged, summary: nil)
    }
  }
}
