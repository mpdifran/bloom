//
//  TodayView.swift
//  Supplements
//
//  Created by Mark DiFranco on 2024-09-01.
//

import SwiftUI
import AppUI
import SwiftData
import DataContainer
import SFSafeSymbols
import BloomFoundation
import BloomModel
import BloomUI
import CoreHealth
import TelemetryDeck
import CoreNetwork

@MainActor
struct TodayView: View {

  init() {
    _habits = Query(
      filter: #Predicate<Habit> { habit in
        habit.endDate == nil
      },
      sort: \Habit.startDate,
      order: .reverse
    )

    _reminders = Query(
      sort: \Reminder.modifiedDate,
      order: .reverse
    )
  }

  @Query var habits: [Habit]
  @Query var reminders: [Reminder]

  @ObservedObject private var habitsViewModel = HabitsViewModel.shared
  @ObservedObject private var remindersManager = RemindersManager.shared
  @ObservedObject private var entitlementController = EntitlementController.shared
  @ObservedObject private var authTokenManager = AuthTokenManager.shared
  @ObservedObject private var aiFeatureSettings = AIFeatureSettings.shared
  @State private var todayViewModel = ViewModel.shared
  @State private var vitalsViewModel = YouStatsViewModel.shared
  @State private var bioAgeViewModel = BiologicalAgeViewModel.shared
  @State private var bioAgeDayChangeViewModel = BioAgeDayChangeViewModel.shared

  @Environment(ThemeController.self) private var themeController: ThemeController
  @Environment(TabController.self) private var tabController: TabController

  @State private var presentedFullScreen: AnyView?
  @State private var presentedSheet: AnyView?
  @State private var presentedNavPush: AnyView?
  @State private var confirmationDialogDetails: ConfirmationDialogDetails?
  @State private var alertDetails: AlertDetails?
  @TodaySettingsStorage("TodayView.settings") private var todaySettings = TodaySettings()
  @State private var currentTimeMode: TimeMode = .morning
  @State private var hideScrollEdge = true

  @AppStorage("TodayView.showWeightWidget") private var showWeightWidget: Bool = true
  @AppStorage("TodayView.showNutritionTodayWidget") private var showNutritionTodayWidget: Bool = true
  @AppStorage("GetBloomPlusTodayCell.hasDismissed") private var getBloomPlusHasDismissed = false

  @State private var activeSales: [(sale: SaleDetails, image: UIImage?)] = []

  @Namespace private var namespace

  var body: some View {
    @Bindable var tabController = tabController // Hopefully Apple fixes this in the future.

    NavigationStack {
      TimelineView(.everyMinute) { context in
        BloomScrollView(padding: .bottom) {
          ZStack {
            currentSceneryImage
              .resizable()
              .scaledToFit()
              .compositingGroup()
              .drawingGroup()
              .parallaxOverscroll()
              .zStackAlignment(.top)

            VStack {
              if todayViewModel.hasBloomPlus {
                bloomPlusContent
              } else {
                nonBloomPlusContent
              }

              salesSection
                .padding(.horizontal)

              MedicalDisclaimerFooterView()
                .padding(.horizontal)
            }
            .padding(.top, 160)
          }
        }
        .removeScrollEdgeEffect(shouldHide: hideScrollEdge)
        .ignoresSafeArea(.all, edges: .top)
        .onAppear {
          currentTimeMode = TimeMode.current(for: context.date, settings: todaySettings)
        }
        .onChange(of: context.date) { _, newDate in
          currentTimeMode = TimeMode.current(for: newDate, settings: todaySettings)
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
          return geometry.contentOffset.y < 100
        } action: { oldValue, newValue in
          self.hideScrollEdge = newValue
        }
      }
      .navigationTitle("Today")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        SettingsProfileViewToolbarButton()

        ToolbarItemGroup(placement: .topBarLeading) {
          Button {
            presentedSheet = TodaySettingsView().asAny
          } label: {
            Image(systemSymbol: .sliderHorizontal3)
          }
          .buttonStyle(.plain)
          .bold()

          Button {
            presentedFullScreen = AchievementsView().asAny
          } label: {
            Image(systemSymbol: .trophy)
          }
          .buttonStyle(.plain)
          .bold()
        }
      }
      .sheet($presentedSheet)
      .navigationDestination($presentedNavPush)
      .fullScreenCover($presentedFullScreen)
      .confirmationDialog($confirmationDialogDetails)
      .alert(alertDetails: $alertDetails)
    }
    .animation(.default, value: todayViewModel.todayContent)
    .animation(.default, value: habits)
    .animation(.default, value: todayViewModel.isLoadingContent)
    .animation(.default, value: todayViewModel.hasLoadError)
    .animation(.default, value: getBloomPlusHasDismissed)
    .animation(.default, value: currentTimeMode)
    .animation(.default, value: bioAgeDayChangeViewModel.change?.todayAge)
    .task(id: bioAgeCalculated) {
      await refreshBioAgeDayChange()
    }
    .onAppear {
      habitsViewModel.checkUpdateSuggestedHabits()
      todayViewModel.checkEntitlement()
    }
    .onForeground {
      habitsViewModel.checkUpdateSuggestedHabits()
      todayViewModel.checkEntitlement()
      Task { await refreshBioAgeDayChange() }
    }
    .task {
      activeSales = await SalesManager.shared.getApplicableSalesWithImages()
    }
    .onChange(of: entitlementController.hasBloomPro) { _, _ in
      Task {
        activeSales = await SalesManager.shared.getApplicableSalesWithImages()
      }
    }
    .onChange(of: tabController.pendingGoalNavigation) { oldValue, newValue in
      if let goalId = newValue {
        // Try to find the matching habit by targetMetric rawValue
        if let matchingHabit = habits.first(where: { $0.targetMetric.rawValue == goalId }) {
          presentedNavPush = HabitDetailsView(habit: matchingHabit).asAny
        } else {
          alertDetails = AlertDetails(
            title: String(localized: "Goal Not Found", comment: "Alert title when a goal notification points at a deleted goal"),
            message: String(localized: "This goal is no longer active.", comment: "Alert message when a goal notification points at a deleted goal")
          )
        }
        tabController.pendingGoalNavigation = nil
      }
    }
  }
}

private extension TodayView {

  /// When the age was last worked out, or `nil` while the section that shows it is off or needs Bloom Plus.
  var bioAgeCalculated: Date? {
    let configuration = todaySettings.configuration(for: currentTimeMode)
    guard todayViewModel.hasBloomPlus, configuration.enabledSections.contains(.biologicalAge) else { return nil }
    return bioAgeViewModel.biologicalAgeResult?.lastCalculated
  }

  func refreshBioAgeDayChange() async {
    guard bioAgeCalculated != nil else { return }
    await bioAgeDayChangeViewModel.refresh()
  }

  var currentSceneryImage: Image {
    switch currentTimeMode {
    case .morning:
      return Image(.morningScenery)
    case .afternoon:
      return Image(.afternoonScenery)
    case .evening:
      return Image(.eveningScenery)
    case .night:
      return Image(.nightScenery)
    @unknown default:
      return Image(.morningScenery)
    }
  }

  var isYearInBloomVisible: Bool {
    let calendar = Calendar.current
    let now = Date()
    let month = calendar.component(.month, from: now)
    let day = calendar.component(.day, from: now)

    // Visible Dec 15 - Dec 31 OR Jan 1 - Jan 10
    return (month == 12 && day >= 15) || (month == 1 && day <= 10)
  }

  var yearInBloomYear: Int {
    let calendar = Calendar.current
    let now = Date()
    let month = calendar.component(.month, from: now)
    let year = calendar.component(.year, from: now)

    // In January, show previous year's YIB
    return month == 1 ? year - 1 : year
  }

  @ViewBuilder
  var yearInBloomSection: some View {
    HStack {
      Image(.YIB_2026)
        .resizable()
        .scaledToFill()
        .frame(width: 90, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .clipped()

      VStack(alignment: .leading) {
        Text("Year In Bloom")
          .fontWeight(.black)
          .font(.title3)
          .fontDesign(.rounded)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
        Text("See how you did in \(yearInBloomYear, format: .number.grouping(.never))!")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Spacer()

      DisclosureIndicator()
    }
    .padding(.vertical, 8)
    .padding(.leading, 8)
    .padding(.trailing)
    .cardContainer(includePadding: false)
    .onTapGesture {
      presentedSheet = YearInBloomStoriesView(year: yearInBloomYear).asAny
    }
    .padding(.horizontal)
  }

  @ViewBuilder
  var bloomPlusContent: some View {
    VStack {
      // Hero section with Bud and summary (always shown, mirrors non-subscriber experience when insights disabled)
      TodayHeroCell(
        budState: todayViewModel.budState,
        summary: todayViewModel.todayContent?.summary,
        hasError: todayViewModel.hasLoadError,
        isLoading: todayViewModel.todayContent == nil && todayViewModel.isLoadingContent,
        onReload: todayViewModel.hasLoadError ? {
          await todayViewModel.retryLoadContent()
        } : nil
      )
      .padding(.horizontal)
      .padding(.bottom)

      if !authTokenManager.isAuthenticated, aiFeatureSettings.todayInsightsEnabled, todayViewModel.todayContent == nil {
        SignInPromptCell(reason: .insights)
          .padding(.horizontal)
          .padding(.bottom, 8)
      }

      if isYearInBloomVisible {
        yearInBloomSection
          .padding(.bottom, 8)
      }

      // Dynamic sections based on time mode and settings
      let configuration = todaySettings.configuration(for: currentTimeMode)
      ForEach(configuration.sectionOrder) { section in
        // Only show enabled sections that user has access to
        let hasBloomPlusAccess = !section.requiresBloomPlus || todayViewModel.hasBloomPlus
        let hasSexAccess = !section.requiresFemale || HealthManager.shared.sex() == .female
        let hasAccess = hasBloomPlusAccess && hasSexAccess
        if configuration.enabledSections.contains(section) && hasAccess {
          sectionView(for: section)
        }
      }
    }
  }

  @ViewBuilder
  var nonBloomPlusContent: some View {
    VStack {
      TodayHeroCell(
        budState: .proudCoach,
        summary: nil,
        hasError: false,
        isLoading: false,
        onReload: nil
      )
      .padding(.horizontal)
      .padding(.bottom)

      if isYearInBloomVisible {
        yearInBloomSection
          .padding(.bottom)
      }

      // Show sections based on settings but only those available without Bloom Plus
      let configuration = todaySettings.configuration(for: currentTimeMode)
      ForEach(configuration.sectionOrder) { section in
        // Only show sections that don't require Bloom Plus and match user's sex
        let hasSexAccess = !section.requiresFemale || HealthManager.shared.sex() == .female
        if configuration.enabledSections.contains(section) && !section.requiresBloomPlus && hasSexAccess {
          sectionView(for: section)
        }
      }

      // Show Bloom Plus upsell at the bottom if not dismissed
      if !getBloomPlusHasDismissed {
        SectionTitleView("Bloom Plus")
          .padding(.horizontal)
          .padding(.horizontal)
        GetBloomPlusTodayCell {
          EntitledAction(presentedSheet: $presentedSheet, focus: .todayInsights) {
            // Do nothing
          }
        }
        .padding(.horizontal)
      }
    }
  }

  @ViewBuilder
  func sectionView(for section: TodaySection) -> some View {
    switch section {
    case .todaysAdvice:
      if let content = todayViewModel.getSectionContent(for: section),
         case .text(let advice) = content {
        TodaysAdviceTodayCell(advice: advice)
          .padding(.horizontal)
          .contextMenu {
            Button("Chat with Bud", systemSymbol: .ellipsisMessage) {
              handleAskBudAction(
                title: "Today's Advice",
                content: advice,
                source: "Today's Advice"
              )
            }
          }
      }

    case .insights:
      if let content = todayViewModel.getSectionContent(for: section),
         case .insights(let insights) = content {

        SectionTitleView("Insights")
          .padding(.horizontal)
          .padding(.horizontal)
        InsightTodayCell(insights: insights)
      }

    case .biologicalAge:
      // With the rest of Bud's report, not before it
      if let content = todayViewModel.todayContent {
        let change = bioAgeDayChangeViewModel.change
        if change != nil || content.biologicalAgeSummary != nil {
          Button {
            guard let change else { return }
            presentedNavPush = BioAgeDayChangeDetailsView(change: change).asAny
          } label: {
            BioAgeTodayCell(change: change, summary: content.biologicalAgeSummary)
          }
          .buttonStyle(.plain)
          .padding(.horizontal)
        }
      }

    case .sleepDetails:
      if let content = todayViewModel.getSectionContent(for: section),
         case .text(let details) = content {
        SectionTitleView("Sleep Summary")
          .padding(.horizontal)
          .padding(.horizontal)
        SleepSummaryTodayCell(summary: details)
          .onTapGesture {
            presentedNavPush = SleepDayView().asAny
          }
          .padding(.horizontal)
      }

    case .tonightsSleep:
      if let content = todayViewModel.getSectionContent(for: section),
         case .text(let recommendations) = content {
        TonightsSleepTodayCell(recommendations: recommendations)
          .padding(.horizontal)
          .contextMenu {
            Button("Chat with Bud", systemSymbol: .ellipsisMessage) {
              handleAskBudAction(
                title: "Tonight's Sleep",
                content: recommendations,
                source: "Tonight's Sleep"
              )
            }
          }
      }

    case .phaseTip:
      if let content = todayViewModel.getSectionContent(for: section),
         case .text(let tip) = content {
        SectionTitleView("Phase Tip")
          .padding(.horizontal)
          .padding(.horizontal)

        PhaseTipTodayCell(
          phase: vitalsViewModel.menstrualSummary?.currentPhase(),
          tip: tip
        )
        .padding(.horizontal)
        .onTapGesture {
          presentedNavPush = MenstruationDetailView().asAny
        }
        .contextMenu {
          Button("Chat with Bud", systemSymbol: .ellipsisMessage) {
            handleAskBudAction(
              title: "Cycle Phase Tip",
              content: tip,
              source: "Cycle Phase Tip"
            )
          }
        }
      }

    case .periodForecast:
      if let content = todayViewModel.getSectionContent(for: section),
         case .text(let forecast) = content {
        SectionTitleView("Upcoming Period")
          .padding(.horizontal)
          .padding(.horizontal)

        PeriodForecastTodayCell(
          forecast: forecast,
          menstrualSummary: vitalsViewModel.menstrualSummary
        )
        .padding(.horizontal)
        .onTapGesture {
          presentedNavPush = MenstruationDetailView().asAny
        }
        .contextMenu {
          Button("Chat with Bud", systemSymbol: .ellipsisMessage) {
            handleAskBudAction(
              title: "Period Forecast",
              content: forecast,
              source: "Period Forecast"
            )
          }
        }
      }

    case .goals:
      Group {
        habitsSection
      }
      .padding(.horizontal)

    case .reminders:
      remindersSection

    case .todaysEvents:
      SectionTitleView("Today's Events")
        .padding(.horizontal)
        .padding(.horizontal)
      CalendarTodayCell(day: .today)
        .padding(.horizontal)

    case .tomorrowsEvents:
      SectionTitleView("Tomorrow's Events")
        .padding(.horizontal)
        .padding(.horizontal)
      CalendarTodayCell(day: .tomorrow)
        .padding(.horizontal)

    case .todaysWeather:
      SectionTitleView("Today's Weather")
        .padding(.horizontal)
        .padding(.horizontal)
      WeatherTodayCell(day: .today)
        .padding(.horizontal)

    case .tomorrowsWeather:
      SectionTitleView("Tomorrow's Weather")
        .padding(.horizontal)
        .padding(.horizontal)
      WeatherTodayCell(day: .tomorrow)
        .padding(.horizontal)
    @unknown default:
      EmptyView()
    }
  }

  @ViewBuilder
  var remindersSection: some View {
    TimelineView(.everyMinute) { context in
      VStack(alignment: .leading) {
        SectionTitleView(reminderSectionTitle)
          .padding(.horizontal)
          .padding(.horizontal)

        ScrollView(.horizontal) {
          HStack {
            ForEach(sortedOccurrences) { occurrence in
              ReminderCell(
                reminder: occurrence.reminder,
                occurrence: occurrence.occurrence,
                scheduledTime: occurrence.scheduledTime,
                isCompleted: occurrence.isCompleted
              )
              .onTapGesture {
                handleOccurrenceTap(occurrence)
              }
              .contextMenu {
                Button("Edit", systemSymbol: .sliderHorizontal3) {
                  handleEditReminder(occurrence.reminder)
                }
                Divider()
                Button("Delete", systemSymbol: .trash, role: .destructive) {
                  confirmationDialogDetails = ConfirmationDialogDetails(
                    title: String(localized: "Delete Reminder", comment: "Confirmation dialog title for deleting a reminder"),
                    message: String(localized: "Are you sure you want to delete \"\(occurrence.reminder.title)\"? This action cannot be undone.", comment: "Confirmation dialog message, %@ is the name the person gave the item"),
                    buttons: [
                      ConfirmationDialogDetails.Button(title: String(localized: "Delete", comment: "Destructive button in a delete confirmation dialog"), role: .destructive) {
                        Task {
                          do {
                            try await remindersManager.deleteReminder(withID: occurrence.reminder.id)
                          } catch {
                            print("Failed to delete reminder: \(error)")
                          }
                        }
                      }
                    ]
                  )
                }
                .tint(.red)
              }
              .transition(.scale.combined(with: .opacity))
            }

            AddReminderCell()
              .onTapGesture {
                presentedSheet = CreateEditReminderView().asAny
              }
          }
          .scrollTargetLayout()
          .padding(.horizontal)
          .animation(.bouncy(duration: 0.6), value: sortedOccurrences.map(\.id))
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
      }
    }
  }

  /// LocalizedStringKey, not String: a String built here is handed to Text verbatim, so both the
  /// copy and its English-only plural rule survived into every other language.
  var reminderSectionTitle: LocalizedStringKey {
    let totalCount = filteredTodaysOccurrences.count
    let completedCount = filteredTodaysOccurrences.filter { $0.isCompleted }.count

    if completedCount > 0 {
      return "\(totalCount) reminders • \(completedCount) completed"
    } else {
      return "\(totalCount) reminders"
    }
  }

  @ViewBuilder
  var habitsSection: some View {
    SectionTitleView("Today's Goals")
      .padding(.horizontal)

    ForEach(habits) { habit in
      NavigationLink {
        HabitDetailsView(habit: habit)
      } label: {
        HabitDailyUpdateCell(habit: habit)
      }
      .buttonStyle(.plain)
      .contextMenu {
        Button("Edit", systemSymbol: .sliderHorizontal3) {
          handleEditHabit(habit)
        }
        Divider()
        Button("Delete", systemSymbol: .trash, role: .destructive) {
          handleDeleteHabit(habit)
        }
        .tint(.red)
      }
    }

    if remainingMetrics.isNotEmpty {
      SettingsAddHabitCell()
        .onTapGesture {
          // Check if user has reached their goal limit
          if let maxGoals = entitlementController.maxGoals, habits.count >= maxGoals {
            EntitledPresent(presentedSheet: $presentedSheet) {
              NewGoalCard()
            }
          } else {
            presentedSheet = NewGoalCard().asAny
          }
        }
    }
  }

  var remainingMetrics: [TargetMetric] {
    TargetMetric.allCases.filter({ targetMetric in
      !habits.contains(where: { habit in
        habit.targetMetric == targetMetric
      })
    })
  }

  @ViewBuilder
  var salesSection: some View {
    if activeSales.isNotEmpty {
      SectionTitleView("Sales")
        .padding(.horizontal)
      ForEach(activeSales, id: \.sale.id) { saleData in
        SaleDetailsCell(sale: saleData.sale, preloadedImage: saleData.image)
      }
    }
  }
}

// MARK: - Reminder Helpers

extension TodayView {

  /// Filtered reminder occurrences that should show on today's view
  var filteredTodaysOccurrences: [ReminderOccurrenceDisplay] {
    let reminderDTOs = reminders.map { $0.asDTO() }
    return reminderDTOs
      .filter { reminder in
        reminder.hasNotificationToday || reminder.isOverdueToday(completionRecords: reminder.completionRecords)
      }
      .flatMap { $0.todaysOccurrenceDisplays() }
  }

  var sortedOccurrences: [ReminderOccurrenceDisplay] {
    // Ordering lives in ReminderSchedule so the watch shows the same order this does.
    filteredTodaysOccurrences.sorted { first, second in
      if first.isCompleted && second.isCompleted {
        if let firstDate = first.completionDate, let secondDate = second.completionDate {
          return firstDate > secondDate
        }
        return first.scheduledTime > second.scheduledTime
      }

      if first.isCompleted != second.isCompleted {
        return !first.isCompleted
      }

      let firstPriority = first.status.sortPriority
      let secondPriority = second.status.sortPriority

      if firstPriority != secondPriority {
        return firstPriority < secondPriority
      }

      return first.scheduledTime < second.scheduledTime
    }
  }

  func isReminderCompleted(_ reminder: ReminderDTO) -> Bool {
    return remindersManager.isReminderCompletedToday(reminder)
  }

  func handleReminderTap(_ reminder: ReminderDTO) {
    let isCurrentlyCompleted = isReminderCompleted(reminder)

    Task {
      do {
        if isCurrentlyCompleted {
          // Uncomplete the reminder
          try await remindersManager.markReminderUncompleted(withID: reminder.id)
        } else {
          // Complete the reminder
          try await remindersManager.markReminderCompleted(withID: reminder.id)
        }
      } catch {
        print("Failed to mark reminder as \(isCurrentlyCompleted ? "uncompleted" : "completed"): \(error)")
      }
    }
  }

  func handleOccurrenceTap(_ occurrence: ReminderOccurrenceDisplay) {
    Task {
      do {
        if occurrence.isCompleted {
          // Uncomplete the reminder (removes the completion for this specific occurrence)
          try await remindersManager.markReminderUncompleted(
            withID: occurrence.reminder.id,
            occurrenceID: occurrence.occurrence.id
          )
        } else {
          // Complete the reminder (adds a new completion for this specific occurrence)
          try await remindersManager.markReminderCompleted(
            withID: occurrence.reminder.id,
            occurrenceID: occurrence.occurrence.id
          )
        }
      } catch {
        print("Failed to mark occurrence as \(occurrence.isCompleted ? "uncompleted" : "completed"): \(error)")
      }
    }
  }

  func handleEditReminder(_ reminderDTO: ReminderDTO) {
    // Find the actual Reminder model from the DTO ID
    if let reminder = reminders.first(where: { $0.id == reminderDTO.id }) {
      presentedSheet = CreateEditReminderView(reminder: reminder).asAny
    }
  }

  func handleEditHabit(_ habit: Habit) {
    presentedSheet = EditUserAddedHabitView(habit: habit) { updatedHabit in
      // The EditUserAddedHabitView handles the update
      // If updatedHabit is nil, the habit was deleted from within the edit view
    }.asAny
  }

  func handleDeleteHabit(_ habit: Habit) {
    confirmationDialogDetails = ConfirmationDialogDetails(
      title: String(localized: "Delete Goal", comment: "Confirmation dialog title for deleting a goal"),
      message: String(localized: "Are you sure you want to delete \"\(habit.targetMetric.name)\"? This action cannot be undone.", comment: "Confirmation dialog message, %@ is the name the person gave the item"),
      buttons: [
        ConfirmationDialogDetails.Button(title: String(localized: "Delete", comment: "Destructive button in a delete confirmation dialog"), role: .destructive) {
          do {
            try HabitsViewModel.shared.delete(habit)
          } catch {
            print("Failed to delete habit: \(error)")
          }
        }
      ]
    )
  }

  func handleAskBudAction(title: String, content: String, source: String) {
    TelemetryDeck.signal("Ask Bud Attempted", parameters: ["source": source])

    EntitledAction(presentedSheet: $presentedSheet, signInReason: .chat) {
      let context = ChatContext(title: title, context: content, source: .todayInsight)
      tabController.chatContexts = [context]
      tabController.isShowingChat = true

      TelemetryDeck.signal("Ask Bud", parameters: ["source": source])
    }
  }
}

#Preview {
  PreviewEnvironment {
    TodayView()
  }
}
