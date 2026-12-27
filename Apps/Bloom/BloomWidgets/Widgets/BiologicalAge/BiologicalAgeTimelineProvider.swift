//
//  BiologicalAgeTimelineProvider.swift
//  BloomWidgets
//

import BloomFoundation
import Foundation
import WidgetKit

/// Shows what the app last worked out (`BiologicalAgeWidgetCache`). The app has the widget drawn
/// again whenever that changes, so the hourly refresh only keeps "Calculated yesterday" true.
struct BiologicalAgeTimelineProvider: TimelineProvider {

  func placeholder(in context: Context) -> BiologicalAgeEntry {
    .placeholder
  }

  func getSnapshot(in context: Context, completion: @escaping (BiologicalAgeEntry) -> Void) {
    let entry = loadEntry()
    // In the widget gallery, someone with no result yet sees what the widget will look like.
    completion(context.isPreview && entry.data == nil ? .placeholder : entry)
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<BiologicalAgeEntry>) -> Void) {
    let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    completion(Timeline(entries: [loadEntry()], policy: .after(nextUpdate)))
  }
}

private extension BiologicalAgeTimelineProvider {

  func loadEntry() -> BiologicalAgeEntry {
    BiologicalAgeEntry(date: .now, data: BiologicalAgeWidgetCache.load())
  }
}
