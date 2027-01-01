//
//  DayReviewCalculator.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-07-22.
//

import Foundation
import DataContainer
import BloomFoundation
import BloomUI
import CoreHealth
import CoreNetwork

final actor DayReviewCalculator {
  static let shared = DayReviewCalculator()

  private init() { }
}

extension DayReviewCalculator {

  func calculateDayReviewHealthDataString(for date: Date) async throws -> String {
    let healthData = try await calculateDayReviewHealthData(for: date)
    let jsonData = try JSONEncoder.aiContext.encode(healthData)
    return String(data: jsonData, encoding: .utf8) ?? "{}"
  }

  func calculateDayReviewHealthData(for date: Date) async throws -> DayReviewHealthData {
    // Privacy check: If Today Insights is disabled, return empty data
    guard await AIFeatureSettings.shared.todayInsightsEnabled else {
      return DayReviewHealthData(
        demographics: nil,
        vitals: nil,
        goalProgress: nil,
        weather: nil,
        simplifiedWeather: nil,
        events: nil,
        biologicalAgeDiff: nil,
        monitorAlerts: nil
      )
    }

    // Access enabled categories from settings singleton
    let enabledCategories = await AIDataSharingSettings.shared.enabledCategories
    let shouldFetchDemographics = await shouldFetch(category: .demographics)
    let shouldFetchLocation = await shouldFetch(category: .location)
    let shouldFetchDemographicsOrLocation = shouldFetchDemographics || shouldFetchLocation
    let shouldFetchGoals = await shouldFetch(category: .goals)
    let shouldFetchWeather = await shouldFetch(category: .weather)
    let shouldFetchCalendarEvents = await shouldFetch(category: .calendarEvents)

    // Fetch enabled data concurrently - demographics/location filtered internally by generateDemographics()
    async let demographics = shouldFetchDemographicsOrLocation
      ? ChatVitalConverter.shared.generateDemographics(enabledCategories: enabledCategories)
      : nil
    async let vitals = DayVitalsCalculator.shared.calculateVitals(for: date, enabledCategories: enabledCategories)
    async let goalProgress = shouldFetchGoals ? try GoalProgressCalculator.shared.calculateGoalProgress(for: date) : nil
    async let simplifiedWeather = shouldFetchWeather ? DayReviewWeatherCalculator.shared.calculateSimplifiedWeatherData(for: date) : nil
    async let events = shouldFetchCalendarEvents ? DayReviewEventCalculator.shared.calculateEventData(for: date) : nil
    async let bioAgeDiff = generateBiologicalAgeDiff(for: date, enabledCategories: enabledCategories)
    async let monitorAlerts = fetchMonitorAlerts(enabledCategories: enabledCategories)

    let (demographicsResult, vitalsResult, goalProgressResult, simplifiedWeatherResult, eventsResult, bioAgeDiffResult, monitorAlertsResult) = await (
      demographics,
      vitals,
      try goalProgress,
      simplifiedWeather,
      events,
      bioAgeDiff,
      monitorAlerts
    )

    return DayReviewHealthData(
      demographics: demographicsResult,
      vitals: vitalsResult,
      goalProgress: goalProgressResult,
      weather: nil,
      simplifiedWeather: simplifiedWeatherResult,
      events: eventsResult,
      biologicalAgeDiff: bioAgeDiffResult,
      monitorAlerts: monitorAlertsResult
    )
  }

  private func shouldFetch(category: AIHealthCategory) async -> Bool {
    await AIDataSharingSettings.shared.enabledCategories.contains(category)
  }
}

// MARK: - Biological Age Diff

private extension DayReviewCalculator {

  /// What yesterday did to today's age, the same as the Biological Age section on Today shows.
  func generateBiologicalAgeDiff(
    for date: Date,
    enabledCategories: Set<AIHealthCategory>
  ) async -> HealthVitalData.BioAgeDailyDiff? {
    let provider = BioAgeDayChangeProvider()

    // Today's age is only blended with yesterday's, so there is no change to tell of for any other day.
    guard
      Calendar.current.isDateInYesterday(date),
      let yesterday = await provider.yesterday(),
      let result = await BiologicalAgeCalculator.shared.todaysResult(),
      let change = await provider.change(to: result, during: yesterday)
    else { return nil }

    return change.report { enabledCategories.contains(privacyCategory(for: $0)) }
  }

  // Privacy category mapping (same as ChatVitalConverter)
  func privacyCategory(for metric: BiologicalAgeMetric) -> AIHealthCategory {
    switch metric {
    case .vo2Max, .restingHeartRate, .heartRateRecovery, .heartRateReserve, .bodyFatPercentage:
      return .bodyMetrics
    case .hrvTrend, .bloodPressure:
      return .mentalWellness
    case .zoneMinutes, .activityLevel, .walkingSpeed, .stairClimbSpeed:
      return .physicalActivity
    case .sleepScore, .sleepDurationVariability, .bedtimeConsistency, .sleepHeartRate, .sleepRespiratoryRate:
      return .sleep
    case .smoking, .alcohol:
      return .lifestyle
    @unknown default:
      return .bodyMetrics
    }
  }
}

// MARK: - Monitor Alerts

private extension DayReviewCalculator {

  /// Fetches monitor alerts (only alert/attention states) filtered by privacy settings.
  /// A monitor's data is only included if all of its required categories are enabled.
  func fetchMonitorAlerts(enabledCategories: Set<AIHealthCategory>) async -> [MonitorContextData]? {
    // Get cached monitor results
    let results = await MonitorCalculator.shared.getCachedStates()

    // Filter to only concerning states (alert or attention)
    let concerningResults = results.filter { $0.state.isConcerning }

    guard !concerningResults.isEmpty else { return nil }

    // Filter by privacy settings - all required categories must be enabled
    let filteredResults = concerningResults.filter { result in
      let requiredCategories = requiredCategories(for: result.monitorType)
      return requiredCategories.isSubset(of: enabledCategories)
    }

    guard !filteredResults.isEmpty else { return nil }

    // Convert to context data
    return filteredResults.map { result in
      MonitorContextData(
        monitorType: result.monitorType.rawValue,
        state: result.state.rawValue,
        consecutiveDays: result.consecutiveDays,
        findings: result.findings.map { finding in
          MonitorContextData.FindingData(
            title: finding.title,
            explanation: finding.explanation
          )
        },
        stressSubtype: result.stressSubtype?.rawValue
      )
    }
  }

  /// Returns the required health categories for a monitor type.
  /// Same mapping as MonitorInsightManager.
  func requiredCategories(for monitorType: MonitorType) -> Set<AIHealthCategory> {
    switch monitorType {
    case .sleep:
      return [.sleep, .physicalActivity]
    case .recovery:
      return [.bodyMetrics, .physicalActivity]
    case .stress:
      return [.physicalActivity, .bodyMetrics, .mentalWellness]
    }
  }
}
