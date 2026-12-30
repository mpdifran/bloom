//
//  BiologicalAgeMetric+Reading.swift
//  Bloom
//

import SwiftUI
import BloomFoundation
import CoreHealth

/// How a factor's reading (`MetricContribution.rawValue`) is written for the user.
extension BiologicalAgeMetric {

  /// The reading with its unit.
  func readingText(_ rawValue: Double) -> String {
    let number = readingNumber(rawValue)

    switch self {
    case .restingHeartRate, .heartRateRecovery, .heartRateReserve, .sleepHeartRate:
      return String(localized: "\(number) bpm", comment: "Heart rate in beats per minute")
    case .sleepRespiratoryRate:
      return String(localized: "\(number) breaths/min", comment: "Respiratory rate in breaths per minute")
    case .zoneMinutes:
      return String(localized: "\(number) min", comment: "A number of minutes, abbreviated")
    case .sleepDurationVariability:
      return String(localized: "±\(number) hr", comment: "How much sleep duration varies from night to night, in hours, abbreviated")
    case .bedtimeConsistency:
      return String(localized: "±\(number) min", comment: "How much bedtime varies from night to night, in minutes, abbreviated")
    case .smoking:
      return HealthDefaults.shared.getSmokingStatus().displayName
    case .alcohol:
      return String(localized: "Drinks: \(number)", comment: "Alcoholic drinks had in the last 7 days. The placeholder is a number, which may have a decimal.")
    case .vo2Max:
      return "\(number) mL/kg/min"
    case .walkingSpeed, .stairClimbSpeed:
      return "\(number) m/s"
    case .bloodPressure:
      return "\(number) mmHg"
    case .hrvTrend, .bodyFatPercentage, .activityLevel, .sleepScore:
      return number
    @unknown default:
      return number
    }
  }

  /// The reading as short as a chart's axis needs it, with a sign only where that is part of the number.
  func readingNumber(_ rawValue: Double) -> String {
    switch self {
    case .hrvTrend:
      (rawValue / 100).formatted(.percent.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)))
    case .bodyFatPercentage:
      rawValue.formatted(.percent.precision(.fractionLength(0...1)))
    case .activityLevel:
      "\(rawValue.formatted(.number.precision(.fractionLength(0...2))))×"
    case .walkingSpeed, .stairClimbSpeed:
      rawValue.formatted(.number.precision(.fractionLength(2)))
    case .vo2Max, .sleepRespiratoryRate, .sleepDurationVariability, .alcohol, .smoking:
      rawValue.formatted(.number.precision(.fractionLength(0...1)))
    default:
      rawValue.formatted(.number.precision(.fractionLength(0)))
    }
  }

  /// What the reading is taken from, as `BiologicalAgeCalculator` does it.
  var readingSource: LocalizedStringKey {
    switch self {
    case .restingHeartRate, .walkingSpeed, .stairClimbSpeed, .sleepScore, .activityLevel, .sleepHeartRate, .sleepRespiratoryRate:
      "7-day average"
    case .vo2Max, .bodyFatPercentage:
      "Latest reading"
    case .bloodPressure:
      "Latest systolic reading"
    case .heartRateRecovery:
      "Reading from the last 30 days"
    case .hrvTrend:
      "Last 7 days compared to the last 30"
    case .heartRateReserve:
      "Highest heart rate minus resting, last 7 days"
    case .zoneMinutes, .alcohol:
      "Total for the last 7 days"
    case .sleepDurationVariability, .bedtimeConsistency:
      "Night-to-night variation, last 7 days"
    case .smoking:
      "From your health details"
    @unknown default:
      "Latest reading"
    }
  }

  /// Whether the reading itself makes a chart. Smoking is a status, so only its years do.
  var hasReadingChart: Bool {
    self != .smoking
  }
}

extension Double {

  /// Years with a sign, as in "+0.7 years".
  func signedYearsText(decimals: Int = 1) -> String {
    let formatter: NumberFormatter = decimals > 1 ? .twoDecimalPlaces : .oneDecimalPlace
    let scale = decimals > 1 ? 100.0 : 10.0
    let rounded = (self * scale).rounded() / scale

    if rounded == 0 {
      return String(localized: "0 years", comment: "Biological age contribution of a factor that has no effect")
    }
    let number = rounded.format(using: formatter)
    return rounded > 0
      ? String(localized: "+\(number) years", comment: "Biological age contribution. The placeholder is a number of years added.")
      : String(localized: "\(number) years", comment: "Biological age contribution. The placeholder is a signed number of years.")
  }
}

extension BioAgeFactorEffect {

  /// The colours of the list of factors.
  var color: Color {
    switch self {
    case .younger: .mutedGreen
    case .older: .mutedPink
    case .neutral: .mutedBlue
    }
  }
}
