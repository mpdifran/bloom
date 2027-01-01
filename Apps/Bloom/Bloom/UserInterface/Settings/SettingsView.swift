//
//  SettingsView.swift
//  Supplements
//
//  Created by Mark DiFranco on 2024-12-16.
//

import SFSafeSymbols
import SwiftUI
import AppUI
import BloomUI
import SwiftData
import DataContainer
import HealthKit
import RevenueCat
import TelemetryDeck
import Swipy
import CoreHealth
import CoreNetwork
import BloomFoundation

struct SettingsView: View {

  @ObservedObject private var healthManager = HealthManager.shared
  @ObservedObject private var toDoManager = ToDoManager.shared
  @ObservedObject private var habitsViewModel = HabitsViewModel.shared
  @ObservedObject private var apiHost = APIHost.shared

  @Bindable private var reportViewModel = ReportCoordinatorViewModel.shared
  @Bindable private var unitPreferences = HealthUnitPreferences.shared

  @AppStorage("TodayView.showWeightWidget") private var showWeightWidget: Bool = true
  @AppStorage("TodayView.showNutritionTodayWidget") private var showNutritionTodayWidget: Bool = true
  @AppStorage(.FeatureFlag.developerMode) private var showDeveloperMode: Bool = false
  @AppStorage(.crashReportingEnabledKey, store: .group) private var crashReportingEnabled = true

  @ObservedObject private var aiFeatureSettings = AIFeatureSettings.shared

  @Environment(\.openURL) private var openURL
  @Environment(\.modelContext) private var modelContext
  @Environment(ThemeController.self) private var themeController

  @ObservedObject private var userController = UserController.shared
  @ObservedObject private var authTokenManager = AuthTokenManager.shared
  @ObservedObject private var entitlementController = EntitlementController.shared
  @State private var shouldRequestHealthPermissions = false
  @State private var isSwipingAnItem = false
  @State private var presentedSheet: AnyView?
  @State private var confirmationDialogDetails: ConfirmationDialogDetails?
  @State private var error: Error?

  @Query private var userAddedHabits: [Habit]
  @Query private var reminders: [Reminder]

  init() {
    _userAddedHabits = Query(
      filter: #Predicate<Habit> { habit in
        habit.endDate == nil
      },
      sort: \Habit.startDate,
      order: .forward
    )
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 20) {
        userSection
        healthPermissionsSection
        healthGoalsSection

        if entitlementController.hasBloomPro == true {
          aiPrivacySection
        }

        notificationsSection
        workoutEquipmentSection
        unitsSection
        subscriptionSection
        supportSection
        authenticationSection
        if showDeveloperMode {
          developerSection
        }
        disclaimerSection
      }
      .padding()
    }
    .scrollDisabled(isSwipingAnItem)
    .groupedBackground()
    .presentationCornerRadius(30)
    .presentationDragIndicator(.visible)
    .animation(.default, value: shouldRequestHealthPermissions)
    .animation(.easeInOut, value: showDeveloperMode)
    .sheet($presentedSheet)
    .confirmationDialog($confirmationDialogDetails)
    .alert(error: $error)
    .onAppear {
      #if DEBUG
      showDeveloperMode = true
      #endif
    }
    .task {
      await checkHealthKitPermissions()
    }
  }
}

private extension SettingsView {

  func checkHealthKitPermissions() async {
    do {
      let shouldRequest = try await HealthPermissionChecker.shared.checkAccessForAllTypes() == .shouldRequest
      self.shouldRequestHealthPermissions = shouldRequest
    } catch {
      TelemetryDeck.errorOccurred(
        id: "SettingsView.HealthPermissionChecker.checkAccessForAllTypes",
        category: .thrownException,
        message: error.localizedDescription
      )
      print(error)
    }
  }
}

private extension SettingsView {

  var userSection: some View {
    VStack(spacing: 16) {
      UserProfilePhotoView(canEdit: true)

      TextField("", text: $healthManager.name, prompt: Text("Your Name"))
        .font(.title)
        .bold()
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)
        .submitLabel(.done)

      CurrentThemeView()
        .selectable()
        .onTapGesture {
          presentedSheet = ThemeSelectionCard().asAny
        }
    }
    .padding(.top, 40)
  }

  var healthGoalsSection: some View {
    VStack {
      SectionTitleView("Health Focus")
        .padding(.horizontal)

      HStack {
        SettingsHealthGoalCell(
          image: Image(systemSymbol: .scope),
          value: "Focus",
          subtitle: healthManager.focus
        )
        .tint(.mutedIndigo)
        .onTapGesture {
          presentedSheet = HealthGoalEditCard().asAny
        }
      }

      SettingsSectionContainer {
        SettingsCell("Personal Details", iconType: .disclosure) {
          EmptyView()
        }
        .onTapGesture {
          presentedSheet = PersonalizationSettingsView().asAny
        }
      }
    }
  }

  var aiPrivacySection: some View {
    VStack {
      SectionTitleView("AI & Privacy")
        .padding(.horizontal)

      TodayInsightsPrivacyAIFeatureOptInCell()
        .cardContainer()

      ChatPrivacyAIFeatureOptInCell()
        .cardContainer()

      MonitorPrivacyAIFeatureOptInCell()
        .cardContainer()

      AIDataShareCell()
        .cardContainer()
        .onTapGesture {
          presentedSheet = AIDataSharingView(showDismiss: true).asAny
        }

      SettingsSectionContainer {
        SettingsCell("Share Crash Reports") {
          Toggle("", isOn: $crashReportingEnabled)
        }
      }

      Text("If Bloom crashes, a report of what the app was doing is sent so it can be fixed. Reports never include your health data or who you are.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal)
    }
    .onChange(of: crashReportingEnabled) { _, isEnabled in
      if isEnabled {
        CrashReporter.shared.install()
      } else {
        CrashReporter.shared.discardPending()
      }
    }
    .onChange(of: aiFeatureSettings.monitorEnabled) {
      Task {
        await ConsentManager.shared.syncGranularConsentSilently()
      }
    }
  }

  @ViewBuilder
  var healthPermissionsSection: some View {
    if shouldRequestHealthPermissions {
      VStack {
        SectionTitleView("Health Permissions")
          .padding(.horizontal)

        SettingsSectionContainer {
          SettingsHealthAppCell(title: "Grant New Permissions")
            .onTapGesture {
              Task {
                await HealthPermissionChecker.shared.requestAccessIfNeeded()
                await checkHealthKitPermissions()
              }
            }
        }
      }
    }
  }

  var habitsSection: some View {
    VStack {
      SectionTitleView("\(userAddedHabits.count) Goals")
        .padding(.horizontal)

      ForEach(userAddedHabits) { habit in
        SettingsHabitCell(
          image: Image(systemSymbol: SFSymbol(rawValue: habit.targetMetric.systemImage)),
          title: habit.targetMetric.name,
          subtitle: "\(habit.displayQuantity) • \(habit.timePeriod.name)"
        )
        .tint(habit.targetMetric.color)
        .onTapGesture {
          presentedSheet = EditUserAddedHabitView(habit: habit) { _ in }.asAny
        }
        .contextMenu {
          Button("Delete", systemSymbol: .trash, role: .destructive) {
            delete(habit: habit)
          }
        }
      }
      if remainingMetrics.isNotEmpty {
        SettingsAddHabitCell()
          .onTapGesture {
            // Check if user has reached their goal limit
            if let maxGoals = entitlementController.maxGoals, userAddedHabits.count >= maxGoals {
              EntitledPresent(presentedSheet: $presentedSheet) {
                NewGoalCard()
              }
            } else {
              presentedSheet = NewGoalCard().asAny
            }
          }
      }
    }
  }

  var remainingMetrics: [TargetMetric] {
    TargetMetric.allCases.filter({ targetMetric in
      !userAddedHabits.contains(where: { habit in
        habit.targetMetric == targetMetric
      })
    })
  }
  
  var notificationsSection: some View {
    VStack {
      SectionTitleView("Notifications")
        .padding(.horizontal)

      SettingsSectionContainer {
        SettingsCell("Notification Settings", iconType: .disclosure) {
          EmptyView()
        }
        .onTapGesture {
          presentedSheet = NotificationSettingsView().asAny
        }
      }
    }
  }

  var workoutEquipmentSection: some View {
    VStack {
      SectionTitleView("Workouts")
        .padding(.horizontal)

      SettingsSectionContainer {
        SettingsCell("Workout Equipment") {
          HStack {
            Text("\(healthManager.selectedWorkoutEquipment.count) selected")
              .foregroundStyle(.secondary)
            DisclosureIndicator()
          }
        }
        .onTapGesture {
          presentedSheet = WorkoutEquipmentView().asAny
        }
      }
    }
  }
  
  var remindersSection: some View {
    VStack {
      SectionTitleView("Reminders")
        .padding(.horizontal)
      
      SettingsSectionContainer {
        SettingsCell("Reminders") {
          HStack {
            Text(verbatim: "\(reminders.count)")
              .foregroundStyle(.secondary)
            DisclosureIndicator()
          }
        }
        .onTapGesture {
          presentedSheet = RemindersEditListView().asAny
        }
      }
    }
  }

  var unitsSection: some View {
    VStack {
      SectionTitleView("Units")
        .padding(.horizontal)

      SettingsSectionContainer {
        SettingsCell("Distance") {
          Picker("", selection: $unitPreferences.distanceUnit) {
            ForEach(HKUnit.distanceUnits, id: \.unitString) { unit in
              Text(unit.descriptiveUnitName)
                .tag(unit)
            }
          }
        }

        Divider()

        SettingsCell("Liquid Volume") {
          Picker("", selection: $unitPreferences.liquidVolumeUnit) {
            ForEach(HKUnit.liquidVolumeUnits, id: \.unitString) { unit in
              Text(unit.descriptiveUnitName)
                .tag(unit)
            }
          }
        }

        Divider()

        SettingsCell("Weight") {
          Picker("", selection: $unitPreferences.weightUnit) {
            ForEach(HKUnit.weightUnits, id: \.unitString) { unit in
              Text(unit.descriptiveUnitName)
                .tag(unit)
            }
          }
        }

        Divider()

        SettingsCell("Height") {
          Picker("", selection: $unitPreferences.heightUnit) {
            ForEach(HKUnit.heightUnits, id: \.unitString) { unit in
              Text(unit.descriptiveUnitName)
                .tag(unit)
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  var subscriptionSection: some View {
    VStack {
      SectionTitleView("Bloom Plus")
        .padding(.horizontal)

      SettingsSectionContainer {
        if let entitlementInfo = entitlementController.bloomProEntitlement {
          SettingsCell("Plan") {
            Text(LocalizedStringKey(entitlementInfo.activeSubscriptionName))
          }

          Divider()

          if let cellInfo = entitlementInfo.statusCellInfo {
            SettingsCell(LocalizedStringKey(cellInfo.title)) {
              Text(cellInfo.date, style: .date)
            }
            Divider()
          }

          if entitlementInfo.isActive {
            SettingsCell("Manage Subscription", iconType: .disclosure) { }
            .onTapGesture {
              ThrowingUserTask(error: $error) {
                try await Purchases.shared.showManageSubscriptions()
                TelemetryDeck.signal("View Manage Subscriptions")
              }
            }
          } else {
            SettingsCell("Subscribe to Bloom Plus", iconType: .disclosure) { }
            .onTapGesture {
              EntitledAction(presentedSheet: $presentedSheet) {
                // Do nothing
              }
            }
          }
        } else {
          SettingsCell("Subscribe to Bloom Plus", iconType: .disclosure) { }
          .onTapGesture {
            EntitledAction(presentedSheet: $presentedSheet) {
              // Do nothing
            }
          }
        }
      }
    }
  }

  var supportSection: some View {
    VStack {
      SectionTitleView("Help")
        .padding(.horizontal)

      SettingsSectionContainer {
        SettingsCell("App Version") {
          Text(Bundle.main.appVersion ?? String(localized: "Unknown", comment: "Placeholder shown when the app version can't be determined"))
            .onTapGesture(count: 10) {
              showDeveloperMode = true
            }
        }

        Divider()

        SettingsCell("Post in r/tryBloom", iconType: .link) {
          Image(systemSymbol: .heartFill)
            .foregroundStyle(.mutedRed)
        }
        .onTapGesture {
          openURL(.subreddit)
        }

        Divider()

        SettingsCell("Privacy Policy", iconType: .link) { }
        .onTapGesture {
          openURL(.privacyPolicy)
        }

        Divider()

        SettingsCell("Terms of Service", iconType: .link) { }
        .onTapGesture {
          openURL(.termsOfService)
        }
      }
    }
  }

  var authenticationSection: some View {
    VStack {
      SectionTitleView("Account")
        .padding(.horizontal)

      SettingsSectionContainer {
        if authTokenManager.isAuthenticated {
          SettingsCell("Email") {
            Text(userController.email ?? "--")
          }

          Divider()

          AsyncButton {
            try await UserController.shared.logout()
          } label: {
            Text("Sign Out")
          }
          .bold()
          .frame(minHeight: 60)
        } else {
          SettingsCell("Sign In", iconType: .disclosure) { }
          .onTapGesture {
            SignedInAction(presentedSheet: $presentedSheet, reason: .settings) { }
          }
        }
      }

      if authTokenManager.isAuthenticated {
        SettingsSectionContainer {
          AsyncButton(role: .destructive) {
            try await withCheckedThrowingContinuation { continuation in
              confirmationDialogDetails = ConfirmationDialogDetails(
                title: String(localized: "Are You Sure?", comment: "Title of the confirmation dialog for deleting your account"),
                message: String(
                  localized: "This can't be undone. Your personal data and existing food logs will not be deleted, and will remain on your device.",
                  comment: "Message of the confirmation dialog for deleting your account"
                ),
                buttons: [
                  ConfirmationDialogDetails.Button(
                    title: String(localized: "Delete", comment: "Button that confirms deleting your account"),
                    role: .destructive
                  ) {
                    Task {
                      do {
                        try await UserController.shared.deleteAccount()
                        continuation.resume()
                      } catch {
                        continuation.resume(throwing: error)
                      }
                    }
                  },
                  ConfirmationDialogDetails.Button(
                    title: String(localized: "Cancel", comment: "Button that dismisses the account deletion confirmation dialog"),
                    role: .cancel
                  ) {
                    continuation.resume()
                  }
                ]
              )
            }
          } label: {
            Text("Delete Account")
              .bold()
              .horizontallyCentered()
              .frame(minHeight: 60)
          }
        }
      }
    }
  }

  var developerSection: some View {
    VStack {
      SectionTitleView("Developer")
        .padding(.horizontal)

      SettingsSectionContainer {
        SettingsCell("Developer Tools", iconType: .disclosure) {
          EmptyView()
        }
        .onTapGesture {
          presentedSheet = DeveloperSettingsView().asAny
        }
      }
    }
  }

  var disclaimerSection: some View {
    VStack {
      Text("© 2025-2027 Lotus Labs Inc. All Rights Reserved.")

      Text("Bloom is not a substitute for professional medical advice. Always consult your physician first.")
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)

      Text("Bud is an AI-powered health assistant. Responses are AI-generated and not medical advice.")
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .font(.caption)
    .bold()
    .fontDesign(.rounded)
    .padding(.horizontal)
  }
}

private extension SettingsView {

  func delete(habit: Habit) {
    do {
      try habitsViewModel.delete(habit)
    } catch {
      self.error = error
    }
  }
}

#Preview {
  PreviewEnvironment {
    PreviewSheetPresent {
      SettingsView()
    }
  }
}
