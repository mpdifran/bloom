//
//  BiologicalAgeEntry.swift
//  BloomWidgets
//

import BloomFoundation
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
      data: BiologicalAgeWidgetData(biologicalAge: 35.2, actualAge: 40, lastCalculated: .now)
    )
  }

  static var empty: BiologicalAgeEntry {
    BiologicalAgeEntry(date: .now, data: nil)
  }
}
