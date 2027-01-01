//
//  BioAgeDiffView.swift
//  Bloom
//

import SwiftUI
import AppUI
import BloomFoundation
import CoreHealth

/// The biological age going from yesterday's to today's: downhill and green for younger, uphill and pink for older.
struct BioAgeDiffView: View {
  let change: BioAgeDayChange

  private let dotSize: CGFloat = 14
  private let lineWidth: CGFloat = 5

  private var tint: Color { Color.bioAgeChange(days: change.days) }

  var body: some View {
    VStack(spacing: 6) {
      slope
        .frame(height: 76)
        .overlay { badge }

      HStack(alignment: .firstTextBaseline) {
        age(change.yesterdayAge, title: Text("Yesterday"), alignment: .leading)
          .foregroundStyle(.secondary)
        Spacer()
        age(change.todayAge, title: Text("Today"), alignment: .trailing)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

private extension BioAgeDiffView {

  /// How far the line goes from one side to the other, from -1 (younger) to 1. A small change still has to look like
  /// one, and past a month it is as steep as it gets.
  var steepness: Double {
    guard change.days != 0 else { return 0 }
    let size = 0.35 + 0.65 * min(1, Double(abs(change.days)) / 30)
    return change.days < 0 ? -size : size
  }

  var slope: some View {
    GeometryReader { geometry in
      let size = geometry.size
      let inset = dotSize / 2
      let reach = (size.height / 2 - inset) * steepness
      let start = CGPoint(x: inset, y: size.height / 2 + reach)
      let end = CGPoint(x: size.width - inset, y: size.height / 2 - reach)

      ZStack {
        BioAgeSlope(start: start, end: end, isClosed: true)
          .fill(LinearGradient(colors: [tint.opacity(0.25), tint.opacity(0)], startPoint: .top, endPoint: .bottom))

        BioAgeSlope(start: start, end: end, isClosed: false)
          .stroke(
            LinearGradient(colors: [tint.opacity(0.3), tint], startPoint: .leading, endPoint: .trailing),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
          )

        Circle()
          .fill(.background)
          .overlay { Circle().strokeBorder(tint.opacity(0.5), lineWidth: 3) }
          .frame(width: dotSize, height: dotSize)
          .position(start)

        Circle()
          .fill(tint)
          .frame(width: dotSize, height: dotSize)
          .position(end)
      }
    }
    .accessibilityHidden(true)
  }

  var badge: some View {
    Text(change.headline)
      .font(.headline)
      .fontWeight(.heavy)
      .fontDesign(.rounded)
      .foregroundStyle(tint)
      .contentTransition(.numericText())
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background {
        Capsule()
          .fill(.background)
          .overlay { Capsule().fill(tint.opacity(0.15)) }
      }
  }

  func age(_ value: Double, title: Text, alignment: HorizontalAlignment) -> some View {
    VStack(alignment: alignment, spacing: 0) {
      title
        .font(.caption)
        .foregroundStyle(.secondary)
      Text(value, format: .number.precision(.fractionLength(2)))
        .font(.title2)
        .fontWeight(.heavy)
        .fontDesign(.rounded)
        .monospacedDigit()
    }
  }
}

/// An S from one point to the other, level at both ends. Closed, it is the area below the line.
private struct BioAgeSlope: Shape {
  let start: CGPoint
  let end: CGPoint
  let isClosed: Bool

  func path(in rect: CGRect) -> Path {
    let middle = (start.x + end.x) / 2
    return Path { path in
      path.move(to: start)
      path.addCurve(
        to: end,
        control1: CGPoint(x: middle, y: start.y),
        control2: CGPoint(x: middle, y: end.y)
      )
      if isClosed {
        path.addLine(to: CGPoint(x: end.x, y: rect.maxY))
        path.addLine(to: CGPoint(x: start.x, y: rect.maxY))
        path.closeSubpath()
      }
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
      BioAgeDiffView(change: .previewUnchanged)
        .cardContainer()
    }
  }
}
