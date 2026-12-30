//
//  BioAgeFactorScaleView.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreHealth

/// Where the user is between the most years the factor can add and the most it can take off, with the readings that
/// would put them at either end.
struct BioAgeFactorScaleView: View {
  let viewModel: BioAgeFactorViewModel

  private let markerSize: CGFloat = 26
  private let barHeight: CGFloat = 14

  var body: some View {
    if let possibleYears = viewModel.possibleYears, possibleYears.lowerBound < possibleYears.upperBound {
      VStack(alignment: .leading, spacing: 12) {
        Text("Where You Are")
          .font(.title3)
          .bold()
          .fontDesign(.rounded)

        VStack(spacing: 6) {
          HStack {
            Text("Older")
            Spacer()
            Text("Younger")
          }
          .font(.caption)
          .foregroundStyle(.secondary)

          bar(possibleYears)

          HStack(alignment: .top) {
            endLabel(years: possibleYears.upperBound, alignment: .leading)
            Spacer()
            endLabel(years: possibleYears.lowerBound, alignment: .trailing)
          }
        }
        .accessibilityElement(children: .combine)

        if let breakEven = viewModel.scale?.breakEvenValue {
          HStack(spacing: 6) {
            Capsule()
              .fill(.secondary)
              .frame(width: 3, height: 14)
            Text("No effect on your age: \(viewModel.metric.readingText(breakEven))")
          }
          .font(.subheadline)
          .foregroundStyle(.secondary)
        }

        if let years = viewModel.contribution?.weightedDelta {
          let room = years - possibleYears.lowerBound
          Group {
            if room >= 0.05 {
              Text("There's room to take up to \(room.format(using: .oneDecimalPlace)) more years off with this factor.")
            } else {
              Text("You're getting all the benefit this factor can give.")
            }
          }
          .font(.subheadline)
          .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardContainer()
    }
  }
}

private extension BioAgeFactorScaleView {

  func bar(_ possibleYears: ClosedRange<Double>) -> some View {
    GeometryReader { geometry in
      let width = geometry.size.width
      let neutral = Self.position(of: 0, in: possibleYears)

      ZStack(alignment: .leading) {
        // The colours meet in grey at the user's own age.
        Capsule()
          .fill(
            LinearGradient(
              stops: [
                .init(color: neutral > 0 ? .mutedPink : .gray.opacity(0.3), location: 0),
                .init(color: .gray.opacity(0.3), location: neutral),
                .init(color: neutral < 1 ? .mutedGreen : .gray.opacity(0.3), location: 1),
              ],
              startPoint: .leading,
              endPoint: .trailing
            )
          )
          .frame(height: barHeight)

        if neutral > 0, neutral < 1 {
          Capsule()
            .fill(.secondary)
            .frame(width: 3, height: markerSize)
            .offset(x: neutral * (width - markerSize) + (markerSize - 3) / 2)
        }

        if let years = viewModel.contribution?.weightedDelta, let effect = viewModel.effect {
          Circle()
            .fill(effect.color)
            .stroke(Color(.systemBackground), lineWidth: 4)
            .frame(square: markerSize)
            .offset(x: Self.position(of: years, in: possibleYears) * (width - markerSize))
        }
      }
      .frame(height: markerSize)
    }
    .environment(\.layoutDirection, .leftToRight)
    .frame(height: markerSize)
  }

  func endLabel(years: Double, alignment: HorizontalAlignment) -> some View {
    VStack(alignment: alignment, spacing: 2) {
      if let reading = viewModel.scale?.value(forAgeDelta: years / viewModel.metric.weight) {
        Text(viewModel.metric.readingText(reading))
          .font(.subheadline)
          .bold()
          .fontDesign(.rounded)
      }
      Text(years.signedYearsText())
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }
}

extension BioAgeFactorScaleView {

  /// How far along the bar a number of years is, from the oldest (0) to the youngest (1).
  static func position(of years: Double, in possibleYears: ClosedRange<Double>) -> Double {
    let length = possibleYears.upperBound - possibleYears.lowerBound
    guard length > 0 else { return 0 }
    return min(1, max(0, (possibleYears.upperBound - years) / length))
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeFactorScaleView(viewModel: .preview(.vo2Max))
      BioAgeFactorScaleView(viewModel: .preview(.restingHeartRate))
      BioAgeFactorScaleView(viewModel: .preview(.bloodPressure))
    }
  }
}
