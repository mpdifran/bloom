//
//  BioAgeDayChange+Preview.swift
//  Bloom
//

import Foundation
import CoreHealth

extension BioAgeDayChange {

  static let previewYounger = BioAgeDayChange(
    yesterdayAge: 35.64,
    todayAge: 35.591,
    factors: [
      Factor(metric: .zoneMinutes, years: -0.0302, cause: .yesterday(.init(value: 42))),
      Factor(metric: .sleepScore, years: -0.0165, cause: .yesterday(.init(value: 91))),
      Factor(metric: .bedtimeConsistency, years: 0.0137, cause: .yesterday(.init(value: 24 * 60 + 25))),
      Factor(metric: .activityLevel, years: -0.0083, cause: .yesterday(.init(value: 1.52, shownValue: 742))),
      Factor(metric: .walkingSpeed, years: 0.0055, cause: .olderDay),
      Factor(metric: .hrvTrend, years: -0.0028, cause: .yesterday(.init(value: 61))),
    ],
    steady: [
      .init(metric: .vo2Max, rawValue: 44.2, equivalentAge: 33, ageDelta: -5, weight: 0.15, weightedDelta: -0.75),
      .init(metric: .restingHeartRate, rawValue: 56, equivalentAge: 35, ageDelta: -3, weight: 0.06, weightedDelta: -0.18),
      .init(metric: .alcohol, rawValue: 2, equivalentAge: nil, ageDelta: 0, weight: 0.05, weightedDelta: 0),
    ]
  )

  static let previewOlder = BioAgeDayChange(
    yesterdayAge: 35.59,
    todayAge: 35.626,
    factors: [
      Factor(metric: .alcohol, years: 0.0247, cause: .yesterday(.init(value: 3))),
      Factor(metric: .sleepScore, years: 0.0192, cause: .yesterday(.init(value: 58))),
      Factor(metric: .restingHeartRate, years: -0.0055, cause: .yesterday(.init(value: 54))),
    ]
  )

  /// Things happened, and came out even.
  static let previewBalanced = BioAgeDayChange(
    yesterdayAge: 35.6,
    todayAge: 35.6,
    factors: [
      Factor(metric: .zoneMinutes, years: 0.0247, cause: .olderDay),
      Factor(metric: .sleepScore, years: -0.0165, cause: .yesterday(.init(value: 88))),
      Factor(metric: .hrvTrend, years: -0.0083, cause: .yesterday(.init(value: 61))),
    ]
  )

  static let previewUnchanged = BioAgeDayChange(yesterdayAge: 35.6, todayAge: 35.6, factors: [])
}
