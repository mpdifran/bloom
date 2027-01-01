//
//  BioAgeDayChange+Report.swift
//  Bloom
//

import Foundation
import BloomFoundation
import CoreHealth
import CoreNetwork

extension BioAgeDayChange {

  /// The change as Bud's daily report is told it, so that what Bud says and what the card shows agree.
  ///
  /// Everything here is for the model, not the screen, so none of it is localized.
  /// - parameter isShared: Whether the user lets Bud see a factor.
  /// - returns: `nil` when no shared factor moved the age.
  func report(isShared: (BiologicalAgeMetric) -> Bool) -> HealthVitalData.BioAgeDailyDiff? {
    let changes = factors
      .filter { isShared($0.metric) }
      .map { factor in
        HealthVitalData.MetricChange(
          metric: factor.metric.rawValue,
          category: factor.metric.category.rawValue,
          previousValue: Self.reportValue(factor.before),
          currentValue: Self.reportValue(factor.after),
          previousWeightedDelta: Self.reportYears(factor.before),
          currentWeightedDelta: Self.reportYears(factor.after),
          improvement: Self.reportDays(factor.days),
          reason: factor.cause.reportReason
        )
      }
    guard changes.isNotEmpty else { return nil }

    return HealthVitalData.BioAgeDailyDiff(
      previousBioAge: (yesterdayAge * 100).rounded() / 100,
      currentBioAge: (todayAge * 100).rounded() / 100,
      overallChange: Self.reportDays(days),
      changedMetrics: changes
    )
  }
}

private extension BioAgeDayChange.Cause {

  var reportReason: String {
    switch self {
    case .yesterday: "yesterday or last night"
    case .olderDay: "an older day no longer counts, not something from yesterday"
    case .startedCounting: "counts again now that there is new data"
    case .stoppedCounting: "no longer counts, as there is no recent data"
    }
  }
}

private extension BioAgeDayChange {

  static func reportDays(_ days: Int) -> String {
    let sign = days > 0 ? "+" : ""
    return "\(sign)\(days) \(abs(days) == 1 ? "day" : "days")"
  }

  static func reportYears(_ contribution: MetricContribution?) -> String {
    guard let contribution else { return "not counted" }
    let sign = contribution.weightedDelta >= 0 ? "+" : ""
    return "\(sign)\(String(format: "%.2f", contribution.weightedDelta)) years"
  }

  static func reportValue(_ contribution: MetricContribution?) -> String {
    guard let contribution else { return "no data" }
    let oneDecimal = NumberFormatter.oneDecimalPlace.string(for: contribution.rawValue) ?? ""
    let whole = NumberFormatter.noDecimalPlaces.string(for: contribution.rawValue) ?? ""

    switch contribution.metric {
    case .vo2Max:
      return "\(oneDecimal) ml/kg/min"
    case .restingHeartRate, .heartRateRecovery, .heartRateReserve, .sleepHeartRate:
      return "\(oneDecimal) bpm"
    case .hrvTrend, .bodyFatPercentage:
      return "\(oneDecimal)%"
    case .zoneMinutes, .bedtimeConsistency:
      return "\(whole) min"
    case .activityLevel:
      return "\(oneDecimal)x"
    case .walkingSpeed, .stairClimbSpeed:
      return "\(oneDecimal) m/s"
    case .sleepScore:
      return "\(whole)/100"
    case .sleepDurationVariability:
      return "\(oneDecimal) hrs"
    case .sleepRespiratoryRate:
      return "\(oneDecimal) breaths/min"
    case .bloodPressure:
      return "\(whole) mmHg"
    case .smoking:
      return "\(oneDecimal) years since quit"
    case .alcohol:
      return "\(whole) drinks/week"
    @unknown default:
      return oneDecimal
    }
  }
}
