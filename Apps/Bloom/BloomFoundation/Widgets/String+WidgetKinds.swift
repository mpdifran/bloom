//
//  String+WidgetKinds.swift
//  BloomFoundation
//
//  Created by Claude Code on 2025-10-19.
//

import Foundation

public extension String {
  enum WidgetKind {
    public static let todayInsight = "com.lotus-labs.bloom.TodayInsightWidget"
    public static let healthInsight = "com.lotus-labs.bloom.HealthInsightWidget"
    public static let logMeal = "com.lotus-labs.bloom.LogMealWidget"
    public static let logActions = "com.lotus-labs.bloom.LogActionsWidget"
    public static let actionControl = "com.lotus-labs.bloom.ActionControl"
    public static let budSummary = "com.lotus-labs.bloom.BudSummaryWidget"
    public static let watchReminder = "com.lotus-labs.bloom.WatchReminderWidget"
    public static let steps = "com.lotus-labs.bloom.StepsWidget"
    public static let biologicalAge = "com.lotus-labs.bloom.BiologicalAgeWidget"
  }
}
