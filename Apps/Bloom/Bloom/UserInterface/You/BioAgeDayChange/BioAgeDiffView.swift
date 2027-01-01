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
  private let lineWidth: CGFloat = 4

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
          BioAgeStepIcon(symbol: step.symbol, tint: step.tint)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel(step.factor.map { Text($0.metric.displayName) } ?? Text("Everything Else"))
            .accessibilityValue(BioAgeDayChange.signedDaysText(step.days))
        }

        age(change.todayComponents, title: Text("Today"), alignment: .trailing)
      }
    }
    .accessibilityElement(children: .contain)
  }
}

private extension BioAgeDiffView {

  var chart: some View {
    GeometryReader { geometry in
      let plot = BioAgeDiffPlot(steps: change.steps.map(\.days), size: geometry.size, endWidth: ageWidth)
      let width = geometry.size.width

      ZStack {
        // Yesterday's age all the way across, to see where today's came out.
        Path { path in
          path.move(to: CGPoint(x: 0, y: plot.y(0)))
          path.addLine(to: CGPoint(x: width, y: plot.y(0)))
        }
        .stroke(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

        ForEach(0...plot.bars.count, id: \.self) { index in
          line(
            from: index > 0 ? plot.bars[index - 1] : nil,
            to: index < plot.bars.count ? plot.bars[index] : nil,
            colors: lineColors(at: index),
            y: index > 0 ? plot.bars[index - 1].endY : plot.y(0),
            width: width
          )
        }

        ForEach(Array(zip(change.steps, plot.bars)), id: \.0.id) { step, bar in
          // Half a line longer at both ends, to be flush with the lines that meet it.
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(step.tint)
            .frame(width: bar.width, height: bar.height + lineWidth)
            .position(x: bar.midX, y: (bar.startY + bar.endY) / 2)

          Text(step.days, format: .number.sign(strategy: .always(includingZero: false)))
            .font(.caption)
            .fontWeight(.bold)
            .fontDesign(.rounded)
            .monospacedDigit()
            .fixedSize()
            .position(x: bar.midX, y: bar.endY + (step.days < 0 ? 12 : -12))
        }
      }
    }
  }

  /// The colors of the bars on either side of a line. The first and the last line have one bar.
  func lineColors(at index: Int) -> [Color] {
    let tints = change.steps.map(\.tint)
    guard let first = tints.first, let last = tints.last else { return [Color.bioAgeChange(days: change.days)] }
    return [index > 0 ? tints[index - 1] : first, index < tints.count ? tints[index] : last]
  }

  /// Runs on behind the bars it joins, to fill in their round corners, and changes color only between them.
  func line(
    from left: BioAgeDiffPlot.Bar?,
    to right: BioAgeDiffPlot.Bar?,
    colors: [Color],
    y: CGFloat,
    width: CGFloat
  ) -> some View {
    let start = left?.midX ?? 0
    let end = right?.midX ?? width
    let length = max(1, end - start)

    return Capsule()
      .fill(
        LinearGradient(
          colors: colors,
          startPoint: UnitPoint(x: (left?.width ?? 0) / 2 / length, y: 0.5),
          endPoint: UnitPoint(x: 1 - (right?.width ?? 0) / 2 / length, y: 0.5)
        )
      )
      .frame(width: length, height: lineWidth)
      .position(x: start + length / 2, y: y)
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
    .accessibilityElement(children: .combine)
    .lineLimit(1)
    .minimumScaleFactor(0.7)
    // To shrink only for want of width.
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: ageWidth, alignment: Alignment(horizontal: alignment, vertical: .top))
  }
}

/// A factor's icon, in the color of what it did.
struct BioAgeStepIcon: View {
  let symbol: SFSymbol
  let tint: Color

  var body: some View {
    Image(systemSymbol: symbol)
      .font(.footnote)
      .fontWeight(.semibold)
      .foregroundStyle(tint)
      .frame(width: 30, height: 30)
      .background(tint.opacity(0.15), in: .circle)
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
    let labelRoom: CGFloat = 22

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

  /// One bar on the chart.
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
