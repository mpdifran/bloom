//
//  BloomApp.swift
//  Supplements
//
//  Created by Mark DiFranco on 2024-03-21.
//

import SwiftUI
import TelemetryDeck
import DataContainer
import RevenueCat
import CoreHealth
import BloomFoundation
import SwiftData
import HealthKit

@main
struct BloomApp: App {

  @UIApplicationDelegateAdaptor(BloomAppDelegate.self) var appDelegate

  private let tokenManager = PushNotificationTokenManager.shared

  init() {
    // First, so a crash anywhere below is caught.
    CrashReporter.shared.install()

    // Setup TelemetryDeck
    let telemetryConfiguration = TelemetryManagerConfiguration(
      appID: .telemetryDeckAppID,
      salt: .telemetryDeckSalt
    )
    // The health goal is a property of the user, not an event. Sending it with every signal lets
    // any query break down by goal without a separate per-foreground signal.
    telemetryConfiguration.defaultParameters = {
      ["healthGoal": HealthDefaults.shared.getFocus()]
    }
    TelemetryDeck.initialize(config: telemetryConfiguration)

    // Setup RevenueCat
    Purchases.configure()
    Purchases.logLevel = .warn

    // Standard Apple Ads attribution (AdServices token collection) until RevenueCat is fully wired up.
    Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()

    // Link TelemetryDeck with RevenueCat
    Purchases.shared.attribution.setAttributes([
      "$telemetryDeckUserId": TelemetryManager.shared.hashedDefaultUser,
      "$telemetryDeckAppId": .telemetryDeckAppID
    ])
    _ = EntitlementController.shared

    // Note: Background task handlers are registered in AppDelegate.didFinishLaunchingWithOptions, scheduling happens in .task blocks

    NotificationManager.shared.removeAllScheduledNotifications()
    migrateUserDefaults()
    HealthDefaults.migrateFromLegacyKeys()

    // Listen for workouts starting from Apple Watch
//    WorkoutManager.shared.setupRemoteSessionHandler()
  }

  var body: some Scene {
    WindowGroup {
      RootView()
        .requiresAdultAgeRange()
        .tint(.accent)
        .onForeground {
          NutritionTrackingViewModel.shared.updateMealForCurrentTime()
          RatingPromptTracker.shared.incrementEventCount()
        }
        .onForegroundTask {
          await UserController.shared.identify()
        }
        .onForegroundTask {
          // Health catches up with food logged while it couldn't be written to.
          await NutritionTrackingViewModel.shared.syncPendingHealthKitDays()
        }
        .onForegroundTask {
          // Includes what the extensions queued since the app last ran.
          await CrashReporter.shared.drainPending()
        }
        .onForegroundTask {
          await tokenManager.refreshTokenIfNeeded()
        }
        .onForegroundTask {
          await YouStatsCalculator.shared.refreshStats()
        }
        .onForegroundTask {
          try? await MonitorCalculator.shared.backfillMetrics(days: 7)
        }
        .onForegroundTask {
          await TodayInsightsManager.shared.refreshContentIfNeeded()
        }
        .onForeground {
          Task {
            await BiologicalAgeViewModel.shared.calculateBiologicalAgeIfNeeded()
          }
        }
        .onForegroundTask {
          await RemindersManager.shared.rescheduleAllReminders()
          ReminderTriggerObserver.shared.startObserving()
        }
        .onForegroundTask {
          await PeriodPredictionScheduler.shared.schedulePeriodPredictionNotifications()
        }
        .onForegroundTask { @MainActor in
          await ReEngagementScheduler.shared.scheduleNotificationIfNeeded()
        }
        .onForegroundTask {
          await SalesManager.shared.refreshSalesIfNeeded()
        }
        .onForegroundTask {
          await HealthUnitPreferences.shared.syncToWatch()
        }
        .onForegroundTask {
          await BiologicalAgeCalculator.shared.syncBiologicalAgeToWatch()
        }
        .onForegroundTask {
          await WatchTodaySyncer.shared.syncToWatch()
          await WatchFoodSyncer.shared.syncToWatch()
          await EntitlementController.shared.syncToWatch()
          await WatchHeartRateZoneSettingsSyncer.shared.syncToWatch()
          await GoalWidgetCacheManager.shared.updateCache() // Updates cache then syncs goals to watch
        }
        .task {
          // onForegroundTask doesn't run at launch; catch Health up here too.
          await NutritionTrackingViewModel.shared.syncPendingHealthKitDays()
        }
        .task {
          await GoalWidgetHealthObserver.shared.startObserving()
        }
        .task {
          await HealthSleepObserver.shared.observeSleep()
        }
        .task {
          await TrainingLoadObserver.shared.observeTrainingLoad()
        }
        .task {
          await StepsObserver.shared.startObserving()
        }
        .task {
          await NotificationCategoryManager.shared.registerNotificationCategories()
        }
        .task {
          do {
            try await UserController.shared.verifyAuthentication()
          } catch {
            TelemetryDeck.errorOccurred(
              id: "BloomApp.verifyAuthentication",
              category: .appState,
              message: error.localizedDescription
            )
          }
        }
        .task {
          ChatConversationMigration.shared.runMigrationIfNeeded()
        }
        .task {
          PngToJpegMigration.shared.runMigrationIfNeeded()
        }
        .task { @MainActor in
          ImageResizeMigration.shared.runMigrationIfNeeded()
        }
        .task { @MainActor in
          // Initialize watch message router to receive messages from watch
          _ = WatchMessageRouter.shared
        }
    }
    .modelContainer(ContainerHolder.shared.container)
  }
}

private extension BloomApp {

  func migrateUserDefaults() {
    let keys = UserDefaults.legacyGroup.dictionaryRepresentation().keys

    for key in keys {
      if
        UserDefaults.group.value(forKey: key) == nil,
        let value = UserDefaults.legacyGroup.value(forKey: key)
      {
        UserDefaults.group.set(value, forKey: key)
        UserDefaults.legacyGroup.removeObject(forKey: key)
      }
    }
  }
}
