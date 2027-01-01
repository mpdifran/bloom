//
//  BioAgeTodayCell.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomUI
import SFSafeSymbols

/// How the biological age changed since yesterday, and under it Bud on what the person did that changed it.
struct BioAgeTodayCell: View {
  let change: BioAgeDayChange
  /// From Bud's daily report. Without one, the card says what moved the age the most.
  let summary: String?
  var isLoading = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      BioAgeDiffView(change: change)
        .overlay(alignment: .topTrailing) {
          DisclosureIndicator()
            .padding(.top, 8)
        }

      if let summary {
        Divider()
        insight(Text(summary))
      } else if isLoading {
        Divider()
        insight(Text("Thinking...").foregroundStyle(.secondary))
          .shimmer()
      } else if let comment = change.mainComment {
        // Not from Bud, so not under Bud's name.
        Divider()
        commentary(Text(comment))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
    .animation(.default, value: summary)
    .animation(.default, value: isLoading)
  }
}

private extension BioAgeTodayCell {

  /// Headed as Bud's insights on the monitors are.
  func insight(_ text: Text) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Bud's Insight")
          .font(.headline)
          .bold()
          .fontDesign(.rounded)

        Spacer(minLength: 0)

        Image(systemSymbol: .sparkles)
          .font(.headline)
          .foregroundStyle(
            LinearGradient(
              colors: [.monitorLow, .monitorHigh],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
          .accessibilityHidden(true)
      }

      commentary(text)
    }
  }

  func commentary(_ text: Text) -> some View {
    text
      .font(.body)
      .fontDesign(.rounded)
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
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
