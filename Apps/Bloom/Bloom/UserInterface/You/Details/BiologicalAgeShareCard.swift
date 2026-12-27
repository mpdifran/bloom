//
//  BiologicalAgeShareCard.swift
//  Bloom
//

import SwiftUI
import BloomFoundation
import BloomUI

/// The picture someone shares of their biological age: the meter, and how it stands against their
/// actual age. Laid out like `CelebrationCardView`, which is shared for a milestone.
struct BiologicalAgeShareCard: View {
  let biologicalAge: Double
  let actualAge: Double
  var date: Date = .now

  var body: some View {
    VStack(spacing: 0) {
      cardContent
        .background {
          Rectangle()
            .fill(.background)
        }

      ShareCardWatermark()
    }
    .background(.black)
  }
}

private extension BiologicalAgeShareCard {

  var comparison: BiologicalAgeComparison {
    BiologicalAgeComparison(biologicalAge: biologicalAge, actualAge: actualAge)
  }

  var cardContent: some View {
    VStack(spacing: 0) {
      // Bud celebrates only when there is something to celebrate.
      if comparison.isYounger {
        Image(.budCelebrationAge)
          .resizable()
          .scaledToFill()
          .frame(maxWidth: .infinity)
          .frame(height: 200)
          .clipped()
      }

      VStack(spacing: 16) {
        HStack(spacing: 6) {
          Image(systemName: "laurel.leading")
          Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
          Image(systemName: "laurel.trailing")
        }
        .font(.subheadline)
        .fontWeight(.bold)
        .fontDesign(.rounded)
        .foregroundStyle(.secondary)

        Text("My Biological Age")
          .font(.title)
          .bold()
          .fontDesign(.rounded)
          .multilineTextAlignment(.center)

        BloomUI.BiologicalAgeMeter(
          chronologicalAge: actualAge,
          biologicalAge: biologicalAge
        )
        .frame(height: 200)

        summary
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(24)
      // Without Bud's picture nothing else is as wide as the card.
      .frame(maxWidth: .infinity)
    }
  }

  @ViewBuilder
  var summary: some View {
    switch comparison {
    case .younger(let years):
      Text("\(years.format(using: .oneDecimalPlace)) years younger than my actual age")
    case .older(let years):
      Text("\(years.format(using: .oneDecimalPlace)) years older than my actual age")
    case .same:
      Text("The same as my actual age")
    }
  }
}

// MARK: - Sharing

extension BiologicalAgeShareCard {

  /// The words that go with the picture.
  var shareMessage: String {
    switch comparison {
    case .younger(let years):
      String(
        localized: "My biological age is \(years.format(using: .oneDecimalPlace)) years younger than my actual age!",
        comment: "Message shared with a picture of the user's biological age. The placeholder is a number of years, like 4.8"
      )
    case .older, .same:
      String(
        localized: "My biological age is \(biologicalAge.format(using: .oneDecimalPlace)).",
        comment: "Message shared with a picture of the user's biological age. The placeholder is an age, like 35.2"
      )
    }
  }

  /// The card as a picture, in a file the share sheet can hand on.
  @MainActor
  func renderedFile() -> URL? {
    let renderer = ImageRenderer(content: frame(width: 390))
    renderer.scale = 3

    guard let jpegData = renderer.uiImage?.jpegData(compressionQuality: 0.9) else { return nil }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Bloom Biological Age.jpg")
    do {
      try jpegData.write(to: url)
      return url
    } catch {
      return nil
    }
  }
}

// MARK: - Preview

#Preview("Younger") {
  PreviewEnvironment {
    BiologicalAgeShareCard(biologicalAge: 35.2, actualAge: 40)
  }
}

#Preview("Older") {
  PreviewEnvironment {
    BiologicalAgeShareCard(biologicalAge: 43.1, actualAge: 40)
  }
}
