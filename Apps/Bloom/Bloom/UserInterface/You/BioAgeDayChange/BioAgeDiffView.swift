//
//  BioAgeDiffView.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreHealth
import SFSafeSymbols

/// The biological age going from yesterday's to today's, one step for each thing that moved it: down and green for
/// days taken off, up and pink for days added.
struct BioAgeDiffView: View {
  let change: BioAgeDayChange

  @ScaledMetric(relativeTo: .headline) private var ageWidth: CGFloat = 70
  private let dotSize: CGFloat = 12

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(change.headline)
        .font(.title2)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .foregroundStyle(Color.bioAgeChange(days: change.days))

      chart
        .frame(height: change.steps.isEmpty ? 24 : 128)
        .accessibilityHidden(true)

      HStack(alignment: .top, spacing: 0) {
        age(change.yesterdayComponents, title: Text("Yesterday"), alignment: .leading)
          .foregroundStyle(.secondary)

        if change.steps.isEmpty {
          Spacer(minLength: 0)
        }

        ForEach(change.steps) { step in
          BioAgeStepIcon(step: step)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        }

        age(change.todayComponents, title: Text("Today"), alignment: .trailing)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

private extension BioAgeDiffView {

  var chart: some View {
    GeometryReader { geometry in
      let plot = BioAgeDiffPlot(steps: change.steps.map(\.days), size: geometry.size, endWidth: ageWidth)
      let start = CGPoint(x: dotSize / 2, y: plot.y(0))
      let end = CGPoint(x: geometry.size.width - dotSize / 2, y: plot.y(change.days))

      ZStack {
        // Yesterday's age all the way across, to see where today's came out.
        Path { path in
          path.move(to: start)
          path.addLine(to: CGPoint(x: geometry.size.width, y: start.y))
        }
        .stroke(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

        Path { path in
          path.move(to: start)
          for bar in plot.bars {
            path.addLine(to: CGPoint(x: bar.midX, y: bar.startY))
            path.move(to: CGPoint(x: bar.midX, y: bar.endY))
          }
          path.addLine(to: end)
        }
        .stroke(.secondary, lineWidth: 1.5)

        ForEach(Array(zip(change.steps, plot.bars)), id: \.0.id) { step, bar in
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(step.tint)
            .frame(width: bar.width, height: bar.height)
            .position(x: bar.midX, y: (bar.startY + bar.endY) / 2)

          Text(step.days, format: .number.sign(strategy: .always(includingZero: false)))
            .font(.caption)
            .fontWeight(.bold)
            .fontDesign(.rounded)
            .monospacedDigit()
            .fixedSize()
            .position(x: bar.midX, y: bar.endY + (step.days < 0 ? 10 : -10))
        }

        Circle()
          .fill(.background)
          .overlay { Circle().strokeBorder(.secondary, lineWidth: 2.5) }
          .frame(width: dotSize, height: dotSize)
          .position(start)

        Circle()
          .fill(Color.bioAgeChange(days: change.days))
          .frame(width: dotSize, height: dotSize)
          .position(end)
      }
    }
  }

  func age(_ components: DateComponents, title: Text, alignment: HorizontalAlignment) -> some View {
    VStack(alignment: alignment, spacing: 0) {
      title
        .font(.caption)
        .foregroundStyle(.secondary)
      Text(BioAgeDayChange.ageText(components))
        .font(.subheadline)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .monospacedDigit()
    }
    .lineLimit(1)
    .minimumScaleFactor(0.7)
    .frame(width: ageWidth, alignment: Alignment(horizontal: alignment, vertical: .top))
  }
}

/// What a step stands for. The same icon is under its bar and beside its comment.
struct BioAgeStepIcon: View {
  let step: BioAgeDayChange.Step

  var body: some View {
    Image(systemSymbol: step.symbol)
      .font(.footnote)
      .fontWeight(.semibold)
      .foregroundStyle(step.tint)
      .frame(width: 30, height: 30)
      .background(step.tint.opacity(0.15), in: .circle)
  }
}

/// Where the bars go. Each starts at the level the one before it ended on. Older is up.
struct BioAgeDiffPlot {
  struct Bar: Equatable {
    let midX: CGFloat
    let width: CGFloat
    let startY: CGFloat
    let endY: CGFloat

    /// A day is hard to see beside a month.
    var height: CGFloat { max(3, abs(endY - startY)) }
  }

  let bars: [Bar]
  private let middle: Double
  private let pointsPerDay: CGFloat
  private let height: CGFloat

  /// - parameter endWidth: The room on either side for the two ages.
  init(steps: [Int], size: CGSize, endWidth: CGFloat) {
    let levels = steps.reduce(into: [0]) { $0.append($0.last! + $1) }
    let low = Double(levels.min() ?? 0)
    let high = Double(levels.max() ?? 0)
    // A couple of days shouldn't fill the chart as two months do.
    let span = max(high - low, 10)
    let labelRoom: CGFloat = 20

    let middle = (low + high) / 2
    let pointsPerDay = max(0, size.height - labelRoom * 2) / span
    func y(_ level: Int) -> CGFloat { size.height / 2 - (Double(level) - middle) * pointsPerDay }

    let columnWidth = max(0, size.width - endWidth * 2) / CGFloat(max(1, steps.count))
    self.bars = steps.indices.map { index in
      Bar(
        midX: endWidth + columnWidth * (CGFloat(index) + 0.5),
        width: min(24, columnWidth * 0.6),
        startY: y(levels[index]),
        endY: y(levels[index + 1])
      )
    }
    self.middle = middle
    self.pointsPerDay = pointsPerDay
    self.height = size.height
  }

  /// How high up an age is that many days older than yesterday's.
  func y(_ days: Int) -> CGFloat {
    height / 2 - (Double(days) - middle) * pointsPerDay
  }
}

extension BioAgeDayChange {

  /// One line on the card and one bar on its chart.
  struct Step: Identifiable {
    /// `nil` for everything that isn't one of the main factors.
    let factor: Factor?
    let days: Int

    var id: String { factor?.metric.rawValue ?? "remaining" }
    var symbol: SFSymbol { factor?.metric.symbol ?? .ellipsis }
    var tint: Color { factor == nil ? .mutedBlue : Color.bioAgeChange(days: days) }
  }

  /// From yesterday's age to today's: they add up to `days`.
  var steps: [Step] {
    let main = mainFactors.map { Step(factor: $0, days: $0.days) }
    return remainingDays == 0 ? main : main + [Step(factor: nil, days: remainingDays)]
  }
}

extension BiologicalAgeMetric {

  var symbol: SFSymbol {
    switch self {
    case .vo2Max: .lungsFill
    case .restingHeartRate: .heartFill
    case .heartRateRecovery: .arrowDownHeartFill
    case .heartRateReserve: .boltHeartFill
    case .hrvTrend: .waveformPathEcg
    case .bloodPressure: .dropFill
    case .bodyFatPercentage: .figure
    case .zoneMinutes: .figureRun
    case .activityLevel: .flameFill
    case .walkingSpeed: .figureWalk
    case .stairClimbSpeed: .figureStairs
    case .sleepScore: .moonZzzFill
    case .sleepDurationVariability: .hourglass
    case .bedtimeConsistency: .bedDoubleFill
    case .sleepHeartRate: .moonFill
    case .sleepRespiratoryRate: .wind
    case .smoking: .smokeFill
    case .alcohol: .wineglassFill
    @unknown default: .heartFill
    }
  }
}

extension Color {

  /// Green for days taken off the biological age, pink for days added.
  static func bioAgeChange(days: Int) -> Color {
    if days < 0 { return .mutedGreen }
    return days > 0 ? .mutedPink : .mutedBlue
  }
}

#Preview {
  PreviewEnvironment {
    BloomScrollView {
      BioAgeDiffView(change: .previewYounger)
        .cardContainer()
      BioAgeDiffView(change: .previewOlder)
        .cardContainer()
      BioAgeDiffView(change: .previewBalanced)
        .cardContainer()
      BioAgeDiffView(change: .previewUnchanged)
        .cardContainer()
    }
  }
}
