//
//  BiologicalAgeWidget.swift
//  BloomWidgets
//

import BloomFoundation
import SwiftUI
import WidgetKit

struct BiologicalAgeWidget: Widget {
  let kind: String = .WidgetKind.biologicalAge

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: BiologicalAgeTimelineProvider()) { entry in
      BiologicalAgeWidgetView(entry: entry)
    }
    .configurationDisplayName("Biological Age")
    .description("See your biological age at a glance.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Previews

#Preview("Younger - Small", as: .systemSmall) {
  BiologicalAgeWidget()
} timeline: {
  BiologicalAgeEntry.placeholder
}

#Preview("Younger - Medium", as: .systemMedium) {
  BiologicalAgeWidget()
} timeline: {
  BiologicalAgeEntry.placeholder
}

#Preview("Older - Medium", as: .systemMedium) {
  BiologicalAgeWidget()
} timeline: {
  BiologicalAgeEntry(
    date: .now,
    data: BiologicalAgeWidgetData(biologicalAge: 43.1, actualAge: 40, lastCalculated: .now)
  )
}

#Preview("No Data - Small", as: .systemSmall) {
  BiologicalAgeWidget()
} timeline: {
  BiologicalAgeEntry.empty
}

#Preview("No Data - Medium", as: .systemMedium) {
  BiologicalAgeWidget()
} timeline: {
  BiologicalAgeEntry.empty
}
