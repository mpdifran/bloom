//
//  BiologicalAgeEntry.swift
//  BloomWidgets
//

import BloomFoundation
import CoreHealth
import Foundation
import WidgetKit

struct BiologicalAgeEntry: TimelineEntry {
  let date: Date
  /// Nil until the app has worked a biological age out.
  let data: BiologicalAgeWidgetData?

  /// Made-up numbers for the widget gallery and for previews.
  static var placeholder: BiologicalAgeEntry {
    BiologicalAgeEntry(
      date: .now,
      data: BiologicalAgeWidgetData(
        biologicalAge: 35.2,
        actualAge: 40,
        lastCalculated: .now,
        factors: [
          .init(metric: BiologicalAgeMetric.vo2Max.rawValue, years: -1.8),
          .init(metric: BiologicalAgeMetric.restingHeartRate.rawValue, years: -1.1),
          .init(metric: BiologicalAgeMetric.sleepScore.rawValue, years: 0.4),
        ]
      )
    )
  }

  static var empty: BiologicalAgeEntry {
    BiologicalAgeEntry(date: .now, data: nil)
  }
}
