//
//  BioAgeFactorHistoryView.swift
//  Bloom
//

import SwiftUI
import Charts
import BloomFoundation
import CoreHealth

/// The factor on its own over time: the years it added or took off, or the reading behind them.
struct BioAgeFactorHistoryView: View {
  let viewModel: BioAgeFactorViewModel
  @Binding var period: StatTimePeriod

  @State private var content: Content = .effect
  @State private var selectedDate: Date?

  private static let periods: [StatTimePeriod] = [.oneMonth, .threeMonths, .sixMonths, .oneYear]

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VitalDetailChartTitleView(title: "History", valueLabel: headerLabel, value: headerValue)

      if viewModel.metric.hasReadingChart {
        Picker("Chart Content", selection: $content) {
          Text("Effect on Age").tag(Content.effect)
          Text("Your Reading").tag(Content.reading)
        }
        .pickerStyle(.segmented)
      }

      Group {
        if viewModel.readings.count >= 2 {
          chart
            .opacity(viewModel.isLoading ? 0.4 : 1)
        } else if viewModel.isLoading {
          ProgressView()
        } else {
          Text("There isn't enough data in this period to show a history.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
      }
      .frame(maxWidth: .infinity)
      .frame(height: 220)

      Picker("Time Period", selection: $period) {
        ForEach(Self.periods) { period in
          Text(period.rawValue).tag(period)
        }
      }
      .pickerStyle(.segmented)

      Text("Worked out from your Health data with today's scoring, so past days can differ from what you saw then.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .cardContainer()
    .sensoryFeedback(.selection, trigger: selected)
  }
}

private extension BioAgeFactorHistoryView {

  enum Content {
    case effect
    case reading
  }

  func value(of reading: BioAgeFactorReading) -> Double {
    content == .effect ? reading.years : reading.rawValue
  }

  // MARK: Header

  var selected: BioAgeFactorReading? {
    guard let selectedDate else { return nil }
    return viewModel.readings.min {
      abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
    }
  }

  var headerLabel: String {
    if let selected {
      return selected.date.formatted(.dateTime.month(.abbreviated).day())
    }
    return content == .effect
      ? String(localized: "CHANGE", comment: "Chart header label for how much a value changed over the period shown")
      : String(localized: "NOW", comment: "Chart header label for the latest value")
  }

  var headerValue: String {
    if let selected {
      return content == .effect
        ? selected.years.signedYearsText(decimals: 2)
        : viewModel.metric.readingText(selected.rawValue)
    }
    switch content {
    case .effect:
      return viewModel.change?.signedYearsText(decimals: 2) ?? ""
    case .reading:
      return viewModel.contribution.map { viewModel.metric.readingText($0.rawValue) } ?? ""
    }
  }

  // MARK: Chart

  var chart: some View {
    let domain = yDomain

    return Chart {
      zones(in: domain)

      ForEach(viewModel.chartPoints(for: period)) { point in
        LineMark(
          x: .value("Date", point.reading.date),
          y: .value("Value", value(of: point.reading)),
          series: .value("Segment", point.segment)
        )
        .interpolationMethod(.monotone)
        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        .foregroundStyle(Color.primary)

        // A line needs two points.
        if point.isAlone {
          PointMark(
            x: .value("Date", point.reading.date),
            y: .value("Value", value(of: point.reading))
          )
          .symbolSize(30)
          .foregroundStyle(Color.primary)
        }
      }

      if let reading = selected ?? viewModel.readings.last {
        if selected != nil {
          RuleMark(x: .value("Date", reading.date))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(.secondary)
        }

        PointMark(
          x: .value("Date", reading.date),
          y: .value("Value", value(of: reading))
        )
        .symbolSize(160)
        .foregroundStyle(Color(.systemBackground))

        PointMark(
          x: .value("Date", reading.date),
          y: .value("Value", value(of: reading))
        )
        .symbolSize(80)
        .foregroundStyle(BioAgeFactorEffect(years: reading.years).color)
      }
    }
    .chartXScale(domain: xDomain)
    .chartYScale(domain: domain)
    .chartXSelection(value: $selectedDate)
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 4)) { _ in
        AxisGridLine()
        AxisValueLabel(format: xAxisFormat)
      }
    }
    .chartYAxis {
      AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
        AxisGridLine()
        AxisValueLabel {
          if let number = value.as(Double.self) {
            Text(yAxisLabel(number))
          }
        }
      }
    }
  }

  /// The side of the chart where the factor makes the user older, and the side where it makes them younger.
  @ChartContentBuilder
  func zones(in domain: ClosedRange<Double>) -> some ChartContent {
    if let neutral = neutralValue {
      let split = min(domain.upperBound, max(domain.lowerBound, neutral))

      RectangleMark(yStart: .value("Start", domain.lowerBound), yEnd: .value("End", split))
        .foregroundStyle((isHigherYounger ? Color.mutedPink : .mutedGreen).opacity(0.15))
      RectangleMark(yStart: .value("Start", split), yEnd: .value("End", domain.upperBound))
        .foregroundStyle((isHigherYounger ? Color.mutedGreen : .mutedPink).opacity(0.15))

      if domain.contains(neutral) {
        RuleMark(y: .value("Neutral", neutral))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
          .foregroundStyle(.secondary)
      }
    }
  }

  /// Where the chart goes from older to younger. `nil` for a reading that isn't scored on a scale.
  var neutralValue: Double? {
    content == .effect ? 0 : viewModel.scale?.breakEvenValue
  }

  var canTakeYearsOff: Bool {
    (viewModel.possibleYears?.lowerBound ?? -1) < 0
  }

  var isHigherYounger: Bool {
    content == .reading && viewModel.scale?.isHigherBetter == true
  }

  var xDomain: ClosedRange<Date> {
    let end = viewModel.readings.last?.date ?? .now
    let start = BioAgeFactorHistory.dates(for: period, now: end).first ?? end
    // Room for the last point's circle.
    return start...end.addingTimeInterval(end.timeIntervalSince(start) * 0.03)
  }

  var yDomain: ClosedRange<Double> {
    let values = viewModel.readings.map(value(of:))
    guard var lowest = values.min(), var highest = values.max() else { return 0...1 }

    if content == .effect {
      // The neutral line always shows, and a tenth of a year never looks like a cliff.
      lowest = min(lowest, -0.1)
      highest = max(highest, 0.1)
    }
    let padding = highest > lowest ? (highest - lowest) * 0.15 : max(abs(highest) * 0.1, 0.1)
    // A factor that can only add years has no younger side to show.
    let lowerBound = canTakeYearsOff || content == .reading ? lowest - padding : 0
    return lowerBound...(highest + padding)
  }

  var xAxisFormat: Date.FormatStyle {
    period == .oneYear || period == .sixMonths
      ? .dateTime.month(.abbreviated)
      : .dateTime.month(.abbreviated).day()
  }

  func yAxisLabel(_ value: Double) -> String {
    switch content {
    case .effect:
      value.formatted(.number.precision(.fractionLength(0...2)).sign(strategy: .always(includingZero: false)))
    case .reading:
      viewModel.metric.readingNumber(value)
    }
  }
}

#Preview {
  @Previewable @State var period = StatTimePeriod.threeMonths

  PreviewEnvironment {
    BloomScrollView {
      BioAgeFactorHistoryView(viewModel: .preview(.vo2Max), period: $period)
      BioAgeFactorHistoryView(viewModel: .preview(.restingHeartRate), period: $period)
    }
  }
}
