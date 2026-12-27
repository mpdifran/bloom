//
//  BiologicalAgeWidgetView.swift
//  BloomWidgets
//

import BloomFoundation
import BloomUI
import CoreHealth
import SwiftUI
import WidgetKit

struct BiologicalAgeWidgetView: View {
  let entry: BiologicalAgeEntry
  @Environment(\.widgetFamily) private var widgetFamily

  var body: some View {
    BiologicalAgeWidgetContent(entry: entry, family: widgetFamily)
      .widgetURL(URL(string: "https://api.trybloom.app/you/biological-age"))
      .containerBackground(.background, for: .widget)
  }
}

/// What the widget draws, with the size passed in rather than read from the environment, so it can
/// be drawn outside a widget too.
struct BiologicalAgeWidgetContent: View {
  let entry: BiologicalAgeEntry
  let family: WidgetFamily

  var body: some View {
    switch family {
    case .systemMedium:
      mediumView
    default:
      smallView
    }
  }
}

private extension BiologicalAgeWidgetContent {

  var meter: some View {
    BiologicalAgeMeter(
      chronologicalAge: entry.data?.actualAge ?? 0,
      biologicalAge: entry.data?.biologicalAge
    )
  }

  /// The meter, named in the gap its arc leaves at the bottom.
  var smallView: some View {
    meter
      .overlay(alignment: .bottom) {
        Text("Bio Age")
          .font(.system(.caption2, design: .rounded, weight: .bold))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
  }

  var mediumView: some View {
    HStack(spacing: 16) {
      // The meter takes its square first, and the text everything left of the width. Sharing it
      // out with spacers left the names shrunk and cut short with room to spare.
      meter
        .layoutPriority(1)

      VStack(alignment: .leading, spacing: 4) {
        Text("Biological Age")
          .font(.system(.caption, design: .rounded, weight: .bold))
          .foregroundStyle(.secondary)

        if let factors = entry.data?.factors, !factors.isEmpty {
          // The meter already says how far from the actual age; these say why.
          VStack(alignment: .leading, spacing: 4) {
            ForEach(factors, id: \.metric) { factor in
              factorTag(factor)
            }
          }
          .padding(.vertical, 2)
        } else {
          summary
            .font(.system(.headline, design: .rounded, weight: .bold))
            // Two lines, shrunk to fit: three left a word alone on the last.
            .lineLimit(entry.data == nil ? 3 : 2)
            .minimumScaleFactor(0.75)
        }

        if let data = entry.data {
          Text("Calculated \(data.lastCalculated, format: .relative(presentation: .named))")
            .font(.system(.caption2, design: .rounded))
            .foregroundStyle(.secondary)
        }
      }
      .lineLimit(3)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// A small tag: the factor's name, and the years it adds or takes off in the meter's colours.
  func factorTag(_ factor: BiologicalAgeWidgetData.Factor) -> some View {
    let color = factor.years > 0 ? Color.mutedPink : Color.mutedGreen

    return HStack(spacing: 4) {
      Text(BiologicalAgeMetric(rawValue: factor.metric)?.displayName ?? factor.metric)
        .font(.system(.caption2, design: .rounded, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)

      Text(verbatim: (factor.years > 0 ? "+" : "") + factor.years.format(using: .oneDecimalPlace))
        .font(.system(.caption2, design: .rounded, weight: .heavy))
        .monospacedDigit()
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize()
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 3)
    .background(color.opacity(0.16), in: Capsule())
  }

  @ViewBuilder
  var summary: some View {
    if let data = entry.data {
      switch data.comparison {
      case .younger(let years):
        Text("\(years.format(using: .oneDecimalPlace)) years younger than your actual age")
      case .older(let years):
        Text("\(years.format(using: .oneDecimalPlace)) years older than your actual age")
      case .same:
        Text("The same as your actual age")
      }
    } else {
      Text("Open Bloom to see your biological age.")
    }
  }
}
