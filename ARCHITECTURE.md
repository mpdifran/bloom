# Bloom Architecture Patterns & Conventions

This document outlines the common patterns, conventions, and best practices used throughout the Bloom codebase.

## Architecture Patterns

### MVVM with @Observable
```swift
@Observable @MainActor
final class ChatViewModel {
    var assistantTypingStatus: String?
    var assistantIsTyping = false
    var inProgressMessages = [ChatController.InProgressMessage]()
    var error: Error?
    
    init() {
        setupObservers()
    }
}
```

### Actor-Based Architecture
```swift
final actor ChatVitalConverter {
    static let shared = ChatVitalConverter()
    private init() { }
}

// Model actors for thread-safe data access
actor FoodItemLogModelActor {
    static func standard() -> FoodItemLogModelActor { }
}
```

### Dependency Injection via Environment
```swift
@Environment(TabController.self) private var tabController: TabController
@Environment(\.modelContext) private var modelContext
```

## SwiftUI Patterns

### View Composition
```swift
struct ChatView: View {
    @State private var viewModel = ChatViewModel()
    @Query private var chatMessages: [ChatMessage]
    
    init() {
        var descriptor = FetchDescriptor<ChatMessage>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 20
        _chatMessages = Query(descriptor, animation: .default)
    }
}
```

### Custom View Modifiers
```swift
// Consistent background styling
.groupedBackground()
.cardContainer()
.roundedBackground(Color.container, cornerRadius: 16)
```

### SwiftUI Styling Conventions
```swift
// ALWAYS use .foregroundStyle instead of .foregroundColor
Text("Example")
  .foregroundStyle(.primary)  // ✅ Correct
  .foregroundStyle(.secondary) // ✅ Correct
  .foregroundStyle(.accent)    // ✅ Correct (not .accentColor)

// DON'T use deprecated .foregroundColor
Text("Example")
  .foregroundColor(.primary)   // ❌ Deprecated
```

### Private Extension Pattern
```swift
private extension ChatView {
    func updateCells() { }
    var bottomAnchorView: some View { }
}
```

### Sheet Presentation Pattern
Use the `presentedSheet: AnyView?` pattern for presenting modal sheets throughout the app:

```swift
struct MyView: View {
  @State private var presentedSheet: AnyView?

  var body: some View {
    VStack {
      Button("Show Detail") {
        presentedSheet = DetailView().asAny
      }
    }
    .sheet($presentedSheet)
  }
}
```

**Benefits:**
- Type-erased sheet presentation without complex state management
- Single binding handles all sheet presentations
- Consistent pattern across the codebase
- Works seamlessly with the `.sheet($presentedSheet)` modifier

### Navigation & Presentation (`AnyView?` binding pattern)
All presentation in the app — sheets, full-screen covers, and **navigation pushes** — uses the same
type-erased idiom: an `@State … : AnyView?` binding, `.asAny` to erase the destination, and a convenience
`View` overload from the external **AppUI** package (`Sources/AppUI/Extensions/View/`):

| Modifier | Effect |
| --- | --- |
| `.sheet($presented)` | Modal sheet |
| `.fullScreenCover($presented)` | Full-screen cover (falls back to a sheet on macOS) |
| `.navigationDestination($presented)` | Push onto the enclosing `NavigationStack` |
| `.popover($presented)` / `.inspector($presented)` | Popover / inspector |

Each overload is implemented as `.<presenter>(isPresented: Binding(isNotNil: view, …)) { view.wrappedValue }`.

```swift
struct MyView: View {
  @State private var presentedNavigationDestination: AnyView?

  var body: some View {
    NavigationStack {
      content
        .onTapGesture { presentedNavigationDestination = DetailView().asAny } // push
        .navigationDestination($presentedNavigationDestination)
    }
  }
}
```

**Multi-level navigation:** because these overloads key off an *`isPresented` flag* (not the `AnyView`
type), multiple can coexist in one `NavigationStack`. A pushed view declares its **own**
`@State presentedNavigationDestination` + `.navigationDestination($…)` to push the next level, giving true
multi-level navigation with working back buttons. Example in the tree: `YouView` → `MonitorView` →
a monitor detail, and `YouView` → `BowelMovementsDetailView` → a further push — each level owns its binding.

**Conventions:**
- Push with `presentedNavigationDestination = SomeView().asAny`; pop by setting it back to `nil`.
- Don't hand-roll `NavigationLink`. Reserve typed `.navigationDestination(for:)` / `NavigationPath` for
  value-routed flows (e.g. `YouView`'s `VitalModel.Kind`).
- Cross-tab / notification routing: set a `TabController.pending…Navigation` property and `select(_:)` the
  destination tab; the tab's root view observes it via `.onChange` and performs the push (see
  `pendingVitalNavigation`, `pendingMonitorNavigation`).

## Data Flow Patterns

### SwiftData with DTOs
```swift
// Persistent model
@Model
final class ChatMessage {
    var id: String
    var isCurrentUser: Bool
    var content: ChatContent
    var date: Date
}

// Network/transfer objects
struct ChatHealthData: SendableNetworkModel {
    let demographics: UserInfo?
    let activityLevel: ActivityLevel?
}

// DTOs for thread-safe data passing (located in DataContainer/SwiftData/Schema/DTOs/)
// Each DTO is in its own file and includes all model properties
struct ReminderDTO: Sendable, Equatable, Identifiable {
    public let persistentModelID: PersistentIdentifier
    public let id: String
    public let title: String
    // ... all other properties from the model
}

// Models have asDTO() method defined in the DTO file
extension SchemaV18.Reminder {
    public func asDTO() -> ReminderDTO {
        ReminderDTO(
            persistentModelID: persistentModelID,
            id: id,
            title: title
            // ... map all properties
        )
    }
}
```

### HealthKit Integration
```swift
extension TargetMetric {
    func fetchCollatedDailyQuantity(
        unit: HKUnit,
        dateRange: DateRange
    ) async -> [DateQuantitySample] { }
}
```

### Biological Age Factors
Tapping a factor on `BiologicalAgeDetailsView` opens `BioAgeFactorDetailsView` (`You/Details/BioAgeFactor/`): its effect, its history, where the user is on its scale, and how it adds up.
- **One scale for scoring and drawing.** `BiologicalAgeFactorScale` (CoreHealth) turns a reading into years. `BiologicalAgeCalculator` scores with it and the details screen draws it, so change the data points in `HealthGoalProvider` and both follow.
- **Past contributions aren't stored**, only the age of each day and the latest contributions. `BioAgeFactorHistory` works the past out again from Health, with today's scoring. Its windows (7-day average, latest in 30 days and so on) mirror the calculator's: change them together.
- **A new factor** also needs its reading format and source (`BiologicalAgeMetric+Reading`), its texts and details screen (`BiologicalAgeMetric+Explanation`), and its window in `BioAgeFactorHistory`.

### Biological Age Since Yesterday
The Biological Age section on Today (`BioAgeTodayCell`, drawn by `BioAgeDiffView`) says how the age moved since yesterday and what the user did that moved it. It is part of Bloom Plus. All but Bud's text is worked out on the device. Code: `You/BioAgeDayChange/`.
- **What yesterday did is exact.** An age is 70% the day before's and 30% a fresh calculation (`BioAgeDayChange.freshShare`), and a fresh calculation adds its factors up one by one. So `BioAgeDayChangeProvider` runs the calculation as it stood before yesterday and again with yesterday in it, and 30% of each factor's difference is its effect. What is left ("Everything Else") is earlier days still blending in, and today so far.
- **Yesterday runs from waking up to waking up** (`BioAgeYesterday`). A cut at midnight would make last night look like a very short one. Resting heart rate, heart rate reserve, activity level and alcohol go by calendar days, as `fetchCollatedQuantity` always takes in the whole of the last day: that is `dailyReferenceDate`.
- **Bud's daily report is told the same** (`BioAgeDayChange.report`, sent by `DayReviewCalculator`), so that what Bud says can't contradict the card. Before there is an age for today, `BiologicalAgeCalculator.todaysResult()` works one out without saving it.
- **The card is a chart and a sentence or two from Bud.** The chart is one step for each factor, from yesterday's age to today's, with the factor's icon under it (`BioAgeDayChange.steps`). The text at the bottom is `biologicalAgeSummary` in the daily report, so it costs no request of its own. The card comes with that report, as the sleep summary does, and not without one (signed out, insights off): `TodayInsightsManager` has the change worked out before it publishes the report. When the report has no such text, the card gives the comment of the factor that yesterday moved the most. Tapping it opens `BioAgeDayChangeDetailsView`, which has every factor.
- **It speaks in days**, since a day's change is a few hundredths of a year.
- **A comment only credits yesterday if yesterday explains the direction.** Otherwise an older day has left the factor's window, and the comment says that.
- **A new factor** also needs its reading in `BioAgeDayChangeProvider`, a case in `BioAgeDayChange.pushesYounger` if it isn't an average, its comment in `BioAgeDayChange+Text`, its value in `BioAgeDayChange+Report` and its icon (`BiologicalAgeMetric.symbol`).

### Async Stream Pattern
```swift
for await assistantTypingStatus in await ChatController.shared.$assistantTypingStatus {
    await MainActor.run { [weak self] in
        self?.assistantTypingStatus = assistantTypingStatus
    }
}
```

## Networking Patterns

### Request/Response Pattern
```swift
extension URLRequest {
    static func submitChatMessage(body: ChatMessageRequest) -> URLRequest {
        URLRequest(
            host: .api,
            method: .post,
            endpoint: "/v1/chat",
            headers: .authorization
        )
        .encoding(body)
    }
}
```

### WebSocket Management
```swift
final class WebSocketHandle: NSObject {
    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    
    func send<T: Encodable>(payload: T) async throws { }
}
```

### Error Handling
```swift
do {
    try await performOperation()
} catch {
    TelemetryDeck.errorOccurred(
        id: "OperationName",
        category: .thrownException,
        message: error.localizedDescription
    )
    self.error = error
}
```

## Deep Linking & Universal Links

Bloom uses universal links for secure deep linking into the app.

### Universal Links Configuration
Universal links use the domain `https://api.trybloom.app/*` and are configured via Apple App Site Association (AASA) files:
- **Production**: `Backend/Bloom-Backend/Resources/association-prod.json`
- **Development**: `Backend/Bloom-Backend/Resources/association-dev.json`

AASA files are served at `https://api.trybloom.app/.well-known/apple-app-site-association` via `AppSiteAssociationController.swift`.

### Supported Deep Link Paths

#### Navigation Links
- `https://api.trybloom.app/today` - Navigate to Today tab
  - Used by: Today Insight widget
- `https://api.trybloom.app/paywall` - Show subscription paywall
  - Query parameters:
    - `?focus=standard` (default) - Standard paywall content
    - `?focus=todayInsights` - Paywall focused on Today Insights feature
    - `?focus=biologicalAge` - Paywall focused on Biological Age feature
  - Used by: Bud Summary widget, Today Insight widget (non-subscribers)

#### Action Shortcuts
- `https://api.trybloom.app/action/magic-scan` - Open AI food scanner (magic scan)
- `https://api.trybloom.app/action/barcode-scan` - Open barcode scanner
- `https://api.trybloom.app/action/log-food` - Log food
- `https://api.trybloom.app/action/log-water` - Log water
- `https://api.trybloom.app/action/log-bowel-movement` - Log bowel movement
- `https://api.trybloom.app/action/log-period` - Log period
- `https://api.trybloom.app/action/log-weight` - Log weight
- `https://api.trybloom.app/action/log-blood-pressure` - Log blood pressure

#### Vital Shortcuts
- `https://api.trybloom.app/vital/sleep-quality` - View Sleep Quality vital
- `https://api.trybloom.app/vital/activity-level` - View Activity Level vital
- `https://api.trybloom.app/vital/heart-health` - View Heart Health vital
- `https://api.trybloom.app/vital/body-composition` - View Body Composition vital
- `https://api.trybloom.app/vital/stress-levels` - View Stress Levels vital
- `https://api.trybloom.app/vital/nutrition` - View Nutrition vital
- `https://api.trybloom.app/vital/exercise-effectiveness` - View Exercise Effectiveness vital
- `https://api.trybloom.app/vital/cycle-tracking` - View Cycle Tracking vital
- `https://api.trybloom.app/vital/bowel-movements` - View Bowel Movements vital
- `https://api.trybloom.app/vital/cardio-fitness` - View Cardio Fitness vital

#### You Shortcuts
- `https://api.trybloom.app/you/steps` - Steps and walking details
  - Used by: Steps widget
- `https://api.trybloom.app/you/biological-age` - Biological age details
  - Used by: Biological Age widget

### URL Handling Pattern
All deep links are handled in `RootView.handleURL()`:

```swift
.onOpenURL { url in
    handleURL(url)
}

private func handleURL(_ url: URL) {
    // Support universal links only
    guard url.host == "api.trybloom.app" ||
          url.host == "trybloom.app" else { return }

    switch url.path {
    case "/today":
        tabController.activeTab = .today
    case "/paywall":
        // Parse focus parameter from query string
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let focusParam = components?.queryItems?.first(where: { $0.name == "focus" })?.value
        let focus: BloomPlusPaywall.Focus

        switch focusParam {
        case "todayInsights":
            focus = .todayInsights
        case "biologicalAge":
            focus = .biologicalAge
        default:
            focus = .standard
        }

        presentedPaywall = BloomPlusPaywall(focus: focus).asAny
    case "/action/magic-scan":
        presentedSheet = AIFoodScannerView().asAny
    // ... other cases
    }
}
```

### Adding New Deep Links

1. **Update RootView.swift**: Add new case to `handleURL()` switch statement
2. **Update AASA files**: Add path to both `association-prod.json` and `association-dev.json`
3. **Deploy backend**: AASA changes require backend redeployment
4. **Test**: Verify universal link works (`https://api.trybloom.app/path`)

### Widget Deep Linking Pattern
Widgets should use `.widgetURL()` with universal links for security and reliability:
```swift
.widgetURL(URL(string: "https://api.trybloom.app/today"))
.containerBackground(color.gradient, for: .widget)
```

Universal links provide secure domain validation and ensure only your app can handle the links.

## Common Utilities & Extensions

### Date Formatting
All date formatters are centralized in `BloomFoundation/Formatters/DateFormatter+Constants.swift` for consistency:

```swift
// Common formatters available throughout the app
static let dateTimeMediumWithTimeZone = DateFormatter().with {
    $0.dateFormat = "MMM d, yyyy h:mm a zzz"  // "Nov 28, 2025 3:45 PM PST"
}

static let justDateShort = DateFormatter().with {
    $0.dateStyle = .short
    $0.timeStyle = .none
}

static let relativeDateTimeMedium = DateFormatter().with {
    $0.dateStyle = .medium
    $0.timeStyle = .medium
    $0.doesRelativeDateFormatting = true  // Shows "Today", "Yesterday", etc.
}

// Duration formatters
static let timeIntervalHourMinuteSecondShort = DateComponentsFormatter().with {
    $0.unitsStyle = .short
    $0.allowedUnits = [.hour, .minute, .second]
}
```

### With Pattern
```swift
extension NSObject {
    func with(_ configure: (Self) -> Void) -> Self {
        configure(self)
        return self
    }
}
```

### Public Extension Pattern
When creating extensions for types that need to be accessed across modules, use `public extension` rather than making individual members public:

```swift
// Preferred: Make the entire extension public
public extension ReminderDTO {
    var nextNotificationDate: Date? { /* implementation */ }
    var color: Color { /* implementation */ }
    func someMethod() { /* implementation */ }
}

// Avoid: Making individual members public
extension ReminderDTO {
    public var nextNotificationDate: Date? { /* implementation */ }
    public var color: Color { /* implementation */ }
    public func someMethod() { /* implementation */ }
}
```

This pattern is cleaner, more maintainable, and makes the public interface intent clear at the extension level.

### Date and Calendar Helpers
Before implementing custom date manipulation:
1. **Check Calendar+Helpers.swift** in `BloomFoundation/Calendar/` for existing calendar utilities:
   - `startOfWeek(for:)`, `startOfMonth(for:)`, `startOfYear(for:)`
   - `endOfDay(for:)`, `startOfTomorrow(for:)`
   - `mondayMorning(for:)`, `timeOfDay(for:)`
   - `iterate(dateRange:by:iterator:)` for date iteration
   - Many other helpful date/time utilities

2. **Check DateRange.swift** in `BloomFoundation/Date/` for static date range helpers:
   - `DateRange.today()`, `DateRange.yesterday()`, `DateRange.tomorrow()`
   - `DateRange.startOfWeekToNow()`, `DateRange.startOfMonthToNow()`
   - `DateRange.trailingDaysFromNow(_:)`, `DateRange.trailingWeeksFromNow(_:)`
   - Many other pre-built date ranges

Using these existing utilities ensures consistency and prevents duplicate implementations.

### Collection Extensions
```swift
extension Collection {
    var isNotEmpty: Bool { !isEmpty }
    
    func average<T: BinaryFloatingPoint>(keyPath: KeyPath<Element, T>) -> T { }
}
```

### Throttling
```swift
final class Throttler {
    private var task: Task<Void, Never>?
    
    func throttle(seconds: TimeInterval, operation: @escaping () async -> Void) { }
}
```

## Testing Patterns

### Swift Testing Framework
```swift
import Testing

@Suite("Calorie Target Calculator")
struct CalorieTargetCalculatorTestSuite {
    @Test("BMR Calculation", arguments: CalorieTargetCalculatorSuiteArguments.bmr)
    func testBMR(args: CalorieTargetCalculatorSuiteArguments.BMRArguments) throws {
        let bmr = CalorieTargetCalculator.bmr(args.profile)
        #expect(bmr == args.expected)
    }
}
```

## Code Organization

### Module Structure
- `BloomFoundation` - Shared utilities and extensions
- `BloomUI` - Shared UI components and styling for app-widget code sharing (views, modifiers, settings models)
- `CoreHealth` - HealthKit abstractions
- `DataContainer` - SwiftData models and actors
- `BloomModel` - Shared network models
- `ScreenControl` - Family Controls APIs

**BloomUI Framework Details:**
Created to enable UI code sharing between the main app and widget extensions. Widgets cannot directly access the main app target's code, so shared UI components must live in a framework accessible to both targets.

Contents:
- **Views**: `TodayCardCell` - Card UI component used in app and widgets
- **Modifiers**: `CardContainer` - Consistent card styling with rounded corners and backgrounds
- **Settings**: `TimeMode`, `TodaySection`, `TodaySettings` - Time-based configuration shared between app and Today Insight widget

### Widgets & App Intents Organization
```
Apps/Bloom/
├── BloomWidgets/           # Widget extension target
│   ├── BloomWidgetsBundle.swift
│   ├── BloomWidgets.swift
│   └── BloomWidgetsControl.swift
└── SharedAppIntents/       # Shared App Intents (multi-target)
    └── [App Intent files]
```

**Key Patterns:**
- **Widgets**: All widget implementations live in `Apps/Bloom/BloomWidgets/`
- **App Intents**: Shared App Intents go in `Apps/Bloom/SharedAppIntents/`
- **Target Membership**: Files in `SharedAppIntents/` have dual target membership:
  - Main app target (`Bloom`)
  - Widget extension target (`BloomWidgets`)
- **Purpose**: This allows App Intents to be used by both the main app and widgets without code duplication
- **Widget Types**: Support for both standard widgets and Control Center widgets (ControlWidget)

**Implementation Notes:**
- A widget shows what it can read: Health data it fetches itself (Steps), or something the app left in the app group for it. The Biological Age widget is the second kind: the app saves each result with `BiologicalAgeWidgetCache` (BloomFoundation), which also has the widget drawn again. What is saved is `BiologicalAgeResult.widgetData`: the ages and the three factors that moved the age most, each as its metric's raw value, which the widget turns into a name in its own language. The widget can't work the age out itself.
- Use `AppIntentTimelineProvider` for widget timeline management
- Configure App Intents to be accessible from both targets in Xcode's target membership settings
- Follow WidgetKit best practices for timeline updates and relevance

### File Organization
```
UserInterface/
├── Chat/
│   ├── ChatView.swift
│   ├── ChatViewModel.swift
│   ├── Components/
│   └── Converters/
```

Keep views modular - extract reusable components into separate files in the Components/ folder rather than defining them inline. This improves reusability and keeps files focused.

## Naming Conventions

### ViewModels
- Suffix: `ViewModel`
- Example: `ChatViewModel`, `VitalsViewModel`

### Model Actors
- Suffix: `ModelActor`
- Example: `FoodItemLogModelActor`, `HabitModelActor`

### Network Models
- Protocol: `SendableNetworkModel`
- Nested types for organization

### View Extensions
- Pattern: `View+{Feature}.swift`
- Example: `View+FlippedVertically.swift`

### UI Component Naming
- **Cell**: Components used within a view (e.g., `ReminderEditCell`, `FoodItemCell`)
- **Card**: Modal views that don't cover the entire screen (e.g., `HealthGoalEditCard`, `NewGoalCard`)
- **View**: Full screens or complex components (e.g., `SettingsView`, `CreateEditReminderView`)

## Concurrency Patterns

### Task Management
```swift
private var typingStatusTask: Task<Void, Never>?

deinit {
    typingStatusTask?.cancel()
}
```

### MainActor Usage
```swift
@MainActor
func updateUI() async { }

await MainActor.run {
    self.property = newValue
}
```

## SwiftData Patterns

### Model Configuration
```swift
@Model
final class FoodItemLogDTO {
    @Attribute(.unique) var id: String
    @Relationship(deleteRule: .cascade) var foodItemServings: [FoodItemServing]
}
```

### Migration Strategy
```swift
enum DataContainerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [VersionedSchema.Type] = [
        DataContainerSchemaV1.self,
        DataContainerSchemaV2.self
    ]
    
    static var stages: [MigrationStage] = []
}
```

### Schema Evolution Pattern

**CRITICAL RULE**: Never modify shipped schema files! Once shipped, create new versions for changes.

#### When to Create New Schema Version:
- **Before shipping**: You can modify existing schemas freely
- **After shipping**: Must create new schema version for any changes

#### Schema Modification Process:
1. **Ask if shipped**: Confirm whether the current schema has been shipped to users
2. **If not shipped**: Modify existing schema files directly
3. **If shipped**: Follow versioning process:
   - Create new schema version (e.g., V19 → V20)
   - Copy affected model files to new version directory with version suffix
   - Modify models in new version only
   - Update typealias to point to new version
   - Create migration stage
   - Update migration plan

#### File Naming Convention:
SwiftData model files must include the version number in the filename:
```
V20/
├── ReminderV20.swift           # Correct: includes version
├── ReminderOccurrenceV20.swift
└── ReminderCompletionRecordV20.swift
```
This prevents naming conflicts and makes version tracking explicit.

#### Schema Version Declaration:
```swift
enum SchemaV20: VersionedSchema {
    static let models: [any PersistentModel.Type] = [
        SchemaV17.BowelMovement.self,  // Reference existing models from their version
        SchemaV15.ChatMessage.self,
        SchemaV20.Reminder.self,        // Updated models use new version
        SchemaV20.ReminderOccurrence.self,
        SchemaV20.ReminderCompletionRecord.self
    ]
}
```

#### Typealias Pattern:
Use typealias to avoid schema-specific code throughout the app:
```swift
// In ModelTypealiases.swift
public typealias ReminderCompletionRecord = SchemaV20.ReminderCompletionRecord

// In DTOs - use typealias, not specific schema version
extension ReminderCompletionRecord {
    public func asDTO() -> ReminderCompletionRecordDTO { }
}
```

#### Migration Types:
- **Lightweight**: For adding optional properties, simple changes
- **Custom**: For complex data transformations, relationship changes

This approach maintains clear version tracking while minimizing code duplication through typealias usage.

### Database Migration Organization Pattern
All migrations for a given model should be organized in the model's main migrations file, not in separate files:

```swift
// ✅ CORRECT: All migrations in one file
// FoodItemRecord+Migrations.swift
extension FoodItemRecord {
  struct Create: AsyncMigration { ... }
  struct AddNutrients: AsyncMigration { ... }
  struct FixNutritionFieldTypes: AsyncMigration { ... }
  struct AddDuplicateFields: AsyncMigration { ... }
}

// ❌ AVOID: Separate migration files
// FoodItemRecord+DuplicateFieldsMigration.swift
// FoodItemRecord+NutrientsMigration.swift
```

**Benefits of consolidated migrations:**
- **Single source of truth**: All schema changes for a model in one place
- **Better git history**: Related migrations are versioned together
- **Easier maintenance**: No need to search across multiple files for migration history
- **Consistent pattern**: Follows the same organization as other backend models

**When adding new migrations:**
1. Add the new migration struct to the existing `{Model}+Migrations.swift` file
2. Follow the existing naming pattern (`AddFeatureName`, `FixFieldTypes`, etc.)
3. Include both `prepare` and `revert` methods
4. Register in `AllMigrations.swift`
5. **Use FluentEnum pattern for enums**: Reference the actual enum type, not string literals

### FluentEnum Pattern for Database Migrations
When creating database enums in migrations, always use the FluentEnum pattern with the actual enum type:

**Prerequisites**: The enum must conform to `FluentEnum` protocol:
```swift
enum AdminStatus: String, Codable, CaseIterable, FluentEnum {
  static let schema = "admin_status"
  
  case pending
  case markedDistinct = "marked_distinct"
}
```

**Migration usage**:
```swift
// ✅ CORRECT: Use the enum type directly
let adminStatusEnum = try await database.enum(AdminStatus.self)
  .case(.pending)
  .case(.markedDistinct)
  .create()

// ❌ AVOID: String-based enum creation
let adminStatusEnum = try await database.enum("admin_status")
  .case("pending")
  .case("marked_distinct")
  .create()
```

**Benefits of FluentEnum pattern:**
- **Type safety**: Compile-time checking ensures enum cases match
- **Refactoring safety**: IDE can rename enum cases across codebase
- **Consistency**: Matches the established pattern used in existing migrations
- **Less error-prone**: No risk of typos in string literals

**In revert methods**, also use the enum type:
```swift
try await database.enum(AdminStatus.self).delete()
```

### Model Organization Pattern
SwiftData models are organized to separate core definitions from helper methods:
```
Schema/
├── V18/
│   ├── SchemaV18.swift         # Schema definition
│   └── Reminder.swift          # Core model definition (properties, relationships, init)
├── Extensions/
│   └── Models/
│       └── Reminder+Helpers.swift  # Extension methods, computed properties
└── DTOs/
    └── ReminderDTO.swift       # DTO with all properties and asDTO() extension
```

Keep model definitions lean with only stored properties, relationships, and initializers. Move all helper methods, computed properties, and business logic to extension files.

## Error Handling

### User-Facing Errors
```swift
.alert(error: $viewModel.error)
```

### Telemetry Integration
```swift
TelemetryDeck.signal("Event Name", parameters: ["key": "value"])
TelemetryDeck.errorOccurred(id: "Error ID", category: .thrownException)
```

**Events vs. user properties.** Signal names are Title Case and describe something the user *did*.
Anything that describes who the user *is* (health goal, cohort, persistent preference) belongs in
`defaultParameters` on the TelemetryDeck config in `BloomApp.init()`, not in a signal fired on
foreground:

```swift
telemetryConfiguration.defaultParameters = {
  ["healthGoal": HealthDefaults.shared.getFocus()]
}
```

Default parameters ride along with every signal, so any query can break down by them. A per-foreground
"property" signal duplicates `TelemetryDeck.Session.started` 1:1 and adds no information — the
`Health Goal` signal did exactly this and accounted for roughly half of all events sent.

Fire each event from exactly one place. If a value is worth attaching, add it as a parameter to the
existing signal rather than sending a second signal from the caller.

**Who is really using the app.** `TelemetryDeck.Session.started` is not it: Health's background
delivery and notifications launch the app with nobody looking, and each launch starts a session (in
December 2026, 106 of 176 "active" users had sent nothing else). `View Tab` is: `RootView` sends it,
with the tab's English name as `Tab`, when the tabs first show in the foreground, on each return to
the app, and on each switch of tab. Count people by it, and send it from nowhere else.

**Asking for a rating** goes through `RatingPromptTracker`, which keeps the prompts apart (three
months, and once per version for the moments below) and sends `Show App Rating Prompt` with its
`source`. Two kinds of moment: ten good events counted up (`recordEvent()`), and one the user is
plainly pleased at, which asks without the count: sharing a celebration, and a biological age below
their actual age (three seconds into its details screen, or after sharing it).

## Crash Reporting

Bloom reports its own crashes to the Bloom backend; there is no third-party crash SDK. Ported from AirChat's reporter, which reports into Northstar the same way.

**Client** (`BloomFoundation/CrashReporting/`):
- `CrashReporter.shared.install()` is the first line of every process's entry point - `BloomApp`, the watch app, both widget bundles and the Screen Time extensions. New extensions must call it too, and need `BLOOM_APP_GROUP_ID` in their Info.plist so they share the app group queue. (`ShieldConfigurationExtension` doesn't link BloomFoundation and isn't covered.)
- Three capture paths: a signal handler (async-signal-safe, writes addresses to a per-process file, parsed next launch; **not on watchOS** - watchOS 27 traps on `sigaction` for fatal signals and kills the app at launch), an uncaught `NSException` handler, and MetricKit (iOS app only - not on watchOS). The signal and exception paths share a dedupe key with MetricKit so one crash is filed once.
- Reports queue on disk in the app group (`PendingCrashStore`) with backoff. Only the iOS and watch apps upload (`drainPending()` on foreground); extensions just queue.
- The payload is deliberately **not** in BloomModel - a report written by one build may be sent by the next. `CrashReportPayload` and the backend's `SubmitCrashRequest` are the contract; dates are ISO8601.
- Privacy: the install ID is a local UUID, never the user's ID, and `NSException` reasons are truncated with `userInfo` dropped. The "Share Crash Reports" toggle (Settings -> AI & Privacy) is `.crashReportingEnabledKey` in the app group; turning it off discards the queue.

**Backend** (`CrashController`, `AdminCrashController`):
- `POST v1/apps/:app/crashes` (`app` is `bloom` or `bloom-watch`), gated by `X-Crash-Ingest-Key` (`CRASH_INGEST_KEY`, comma-separated to allow rotation). A bad key is a 404. The key ships in the binary - the rate limits are the real protection.
- Grouping keys on the first frame in one of the app's own images, and re-runs after symbolication. Group counts are computed, not stored.
- Admin endpoints under `v1/admin/apps/:app/` use `CRASH_ADMIN_SECRET` as a bearer token.

**Symbols and triage**:
- `ci_scripts/ci_post_xcodebuild.sh` zips every dSYM in a Bloom archive, uploads it to the S3 bucket under `dsyms/` via a presigned URL, and registers each binary's UUID. Needs `CRASH_ADMIN_SECRET` on the Xcode Cloud workflow.
- `Apps/Bloom/Scripts/symbolicate-crashes.sh` matches frames to dSYMs by UUID and resolves them with `atos -l`. Use `--local <DerivedData dir>` for a debug build.
- `.github/workflows/crash-triage.yml` runs daily in two jobs. `symbolicate` needs a Mac and is best effort: GitHub's hosted Macs are often not to be had (the job is given up on after 15 minutes), and this public repository can't use a self-hosted one. `triage` runs on Linux whether or not that worked (a run whose `symbolicate` found no Mac is marked failed all the same; read the `triage` job): Claude classifies the groups that saw activity, the result is written onto each group, and the summary goes to Telegram, which also says when the Claude call failed.

## Performance Patterns

### Lazy Loading
```swift
LazyVStack {
    ForEach(items) { item in
        ItemView(item: item)
    }
}
```

### View Update Optimization
```swift
// Only update if actually different
if self.models != newModels {
    self.models = newModels
}
```

### Memory Management
```swift
Task.detached { [weak self] in
    // Capture self weakly in long-running tasks
}
```

## Security & Privacy

### No Logging of Personal Data
```swift
// Never log health data values
print("Querying Health Data [\(query.dataType.rawValue)]")
// NOT: print("Heart rate: \(heartRate)")
```

### Secure Storage
```swift
// Use Keychain for sensitive data
// Use UserDefaults.group for app group data
```

## Best Practices

1. **Always use workspace**: `open Bloom.xcworkspace`
2. **Run SwiftLint**: `./Apps/Bloom/Scripts/swiftlint.sh`
3. **Strict Concurrency**: Swift 6 with complete checking enabled
4. **Preview Development**: 
   - Wrap previews in `PreviewEnvironment {}`
   - No need for `#if DEBUG` - previews are automatically excluded from release builds
   - Every view should have a preview for development
5. **ScrollView Usage**: Use `BloomScrollView` for consistent behavior
6. **List Cells**: Use `.cardContainer()` for consistent styling
7. **Create files only when necessary**: Prefer editing existing files
8. **Follow existing patterns**: Check similar features before implementing
9. **Code Indentation**: Use 2 spaces for indentation (not tabs)
10. **SF Symbols**: Always use SFSafeSymbols for type-safe symbol definitions instead of string literals
11. **SwiftData Models**: Never make SwiftData models conform to `Sendable`. Use DTOs for thread-safe data transfer and avoid `@preconcurrency import` or `nonisolated(unsafe)` with SwiftData models

## Custom JSON Encoding

### Date Encoding with Timezone (AI Chat Only)
**Note: This special timezone handling is specifically for sending user health data to the AI in chat contexts. Regular API communication uses standard JSON encoding.**

```swift
// Used in ChatHealthQueryPerformer.swift for AI context
private let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    encoder.dateEncodingStrategy = .custom { date, encoder in
        var container = encoder.singleValueContainer()
        // Formats as "Nov 28, 2025 3:45 PM PST" in user's timezone
        let dateString = DateFormatter.dateTimeMediumWithTimeZone.string(from: date)
        try container.encode(dateString)
    }
    return encoder
}()
```

For all other API communication, use the standard encoder:
```swift
JSONEncoder.bloomModel  // Standard encoding with ISO8601 dates
```

## Type Safety Patterns

### Sendable Conformance
```swift
protocol SendableNetworkModel: Codable, Equatable, Sendable { }
```

### Strong Typing with Enums
```swift
enum ChatCellType: Equatable {
    case message(ChatMessage)
    case inProgress(ChatController.InProgressMessage)
    case typingIndicator
    case statusText(String)
    case prompts
}
```

## AI Model Selection & Cost Control

Bloom is open source with limited funding, so model choice is a budget decision first. Pick the
cheapest tier that clears the quality bar for that endpoint, and justify anything more expensive.

### Model map

| Endpoint | Model | Rationale |
|---|---|---|
| Chat (`ChatService`) | `gpt-6-luna` | On 2026-12-27 the same ten messages (a question, logging a meal, a correction, a weight, a photo, web search, sleep data) passed every check on luna and on `gpt-6.1-terra`, at about 0.1 cents a message against 1 cent. Long threads were not compared: `gpt-6.1-terra` is the step up if recall there falls short |
| Today insights, monitor insight (`HealthReportService`) | `gpt-6-luna` | Single-shot summarization, not recall-heavy |
| Food estimation, nutrition label / packaging parse, magic scan (text + vision), workout plans | `gpt-6-luna` | High volume, short context |
| Conversation titles, web domain classifier | `gpt-6-luna` | No reasoning required |
| Goal-setter assistant (Assistants API) | `gpt-5.6-luna` | Left as it was: not tried on GPT-6 |

Per 1M tokens, in and out: `gpt-6-luna` $0.10/$0.50, `gpt-6.1-terra` $1/$5, `gpt-6.2-sol` $2/$10. Don't
move an endpoint up a tier without an eval showing the cheaper one fails. OpenAIKit has no constants
for GPT-6, so they are in `ModelID+Bloom.swift`.
The GPT-5 family (`gpt-5`, `-mini`, `-nano`) and `o3` are shut down as of 2026-12-11 — don't use them.

Keep `reasoning: .init(effort: .low, ...)` on Responses API calls — reasoning tokens bill as output.

Don't pass `temperature` or `topP`: `gpt-5.6-luna`, `gpt-6-luna` and `gpt-6.1-terra` take only the
default for each and answer 400 to anything else (checked 2026-12-27). The text food estimate
(`estimateCalories(textDescription:)`) sent both and failed every time until then.

### Cost-weighted usage limiting

`AIUsageLimiter` caps per-user spend in **micro-dollars (µ$)**, not tokens — the model map spans a
100x price range, so a token cap buys wildly different amounts of spend per endpoint. Rates live in
`ModelPricing.table`, keyed by `ModelID.id`.

When adding or switching a model:
1. Add its rates to `ModelPricing.table` (unpriced models fall back to the most expensive known rate).
2. Pass the model plus the input/output token split to `aiUsageLimiter.record(model:inputTokens:outputTokens:for:)`.
   Never record `totalTokens` — input and output rates differ by 6-10x.

Cached input isn't modelled (the API's usage payloads don't report cached counts), so recorded cost
over-estimates whenever prompt caching hits. That's the safe direction for a cap.

Limits are configured via `AI_COST_DAILY_LIMIT_MICRODOLLARS` (default $0.25) and
`AI_COST_MONTHLY_LIMIT_MICRODOLLARS` (default $2.00).

## AI Chat Integration Patterns

### Adding New AI Capabilities
When adding new capabilities for the AI assistant to create or manage data, follow this pattern:

#### 1. Create SocketMessage Models (BloomModel)
Define models in `Shared/BloomModel/Sources/BloomModel/Chat/SocketMessage/SocketMessage+{Feature}.swift`:

```swift
public extension SocketMessage {
  struct CreateReminder: Codable, Equatable, Sendable {
    public let title: String
    public let color: String
    public let occurrences: [ReminderOccurrence]
    
    public init(title: String, color: String, occurrences: [ReminderOccurrence]) {
      self.title = title
      self.color = color
      self.occurrences = occurrences
    }
  }
  
  // Use string-based enums for better AI comprehension
  enum CadenceType: String, Codable, CaseIterable, Sendable {
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"
    case yearly = "yearly"
  }
}
```

**Key principles:**
- Use string raw values for enums (better AI understanding)
- Include clear documentation in comments
- Follow existing SocketMessage naming patterns
- Make all types `Codable, Equatable, Sendable`

#### 2. Add Function Schema (Backend)
Define the JSON schema in `Backend/Bloom-Backend/Sources/App/Services/AI/Prompts/String+FunctionSchema.swift`:

```swift
static let createReminder: String = """
  Create Reminder: {
    "title": String,                     // Required. Short title using title case. Examples: "Take Vitamins", "Log Weight"
    "color": String,                     // Required. A hex color code (e.g., "#FF0000").
    "occurrences": [ReminderOccurrence] // Required. When the reminder should occur.
  }

  ReminderOccurrence: {
    "cadenceType": CadenceType,  // Required. How often the reminder repeats.
    "hour": Int,                 // Required. Hour in 24-hour format (0-23).
    "minute": Int,               // Required. Minute of the hour (0-59).
    "daysOfWeek": [Weekday]?     // Optional. Days for weekly reminders.
  }

  CadenceType: An enum with the following cases: \(SocketMessage.CadenceType.stringCaseList())
  
  Weekday: An enum with the following cases: \(SocketMessage.Weekday.stringCaseList())
  """
```

**Key principles:**
- Provide clear descriptions and examples
- Use comments to explain field purposes and constraints
- Reference enum cases dynamically using `stringCaseList()`
- Mark optional fields clearly

#### 3. Update Chat Assistant Prompt (Backend)
Add the new capability to `Backend/Bloom-Backend/Sources/App/Services/AI/Prompts/String+Prompts.swift`:

```swift
// In the chatAssistant prompt string:
If the user wants to set up a reminder for health-related activities (like taking medication, logging weight, drinking water, etc.), you can create reminders for them:
\(String.FunctionSchema.createReminder)
```

**Key principles:**
- Describe when to use the new capability
- Include relevant examples in the description
- Reference the function schema using string interpolation

#### 4. Backend Integration
Add parsing support in `Backend/Bloom-Backend/Sources/App/Services/Chat/ChatService.swift`:

**a) Add handler method:**
```swift
func handleCreateReminder(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
  if let content = try? decoder.decode(SocketMessage.CreateReminder.self, from: data) {
    return .createReminder(content)
  }
  return nil
}
```

**b) Update parseKind method:**
```swift
if let kind = handleCreateReminder(data: data) {
  return kind
}
```

**c) Add case to RichMessageResponse.Kind enum:**
```swift
case createReminder(SocketMessage.CreateReminder)
```

#### 5. Robust Parsing with Soft Defaults
Implement custom `init(from decoder:)` for AI-generated content to handle parsing errors gracefully:

```swift
public init(from decoder: any Decoder) throws {
  let container = try decoder.container(keyedBy: CodingKeys.self)
  
  // Title with fallback
  self.title = (try? container.decode(String.self, forKey: .title))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Reminder"
  
  // Color validation with fallback
  if let colorString = try? container.decode(String.self, forKey: .color),
     colorString.hasPrefix("#") && colorString.count >= 7 {
    self.color = colorString
  } else {
    self.color = "#007AFF" // Default blue
  }
  
  // Hour/minute validation with clamping
  let rawHour = (try? container.decode(Int.self, forKey: .hour)) ?? 9
  self.hour = max(0, min(23, rawHour))
}
```

**Key principles for soft parsing:**
- Always provide sensible defaults for critical fields
- Validate and clamp numeric values to acceptable ranges
- Trim whitespace from string inputs
- Handle empty arrays appropriately
- Use nil-coalescing (`??`) and optional try (`try?`) patterns
- Follow the patterns established in `SocketMessage.WorkoutPlan` and `SocketMessage.WorkoutSet`

#### 6. Client-Side Rich Content Display
Add support for displaying AI-generated content in the chat UI by updating `ChatRichContentWrapperCell`:

**a) Add state variable:**
```swift
@State private var createReminder: SocketMessage.CreateReminder?
```

**b) Add UI case in body:**
```swift
} else if let createReminder {
  ReminderCell(
    reminder: createReminder.asReminderDTO(),
    occurrence: createReminder.occurrences.first?.asReminderOccurrenceDTO(),
    isCompleted: false  // Hard-coded for display only
  )
  .padding(.leading)
```

**c) Add decoding logic in loadContent():**
```swift
} else if let createReminder = try? JSONDecoder.bloomModel.decode(SocketMessage.CreateReminder.self, from: data) {
  self.createReminder = createReminder
```

**d) Create conversion helpers** in separate extension file:
```swift
extension SocketMessage.CreateReminder {
  func asReminderDTO() -> ReminderDTO {
    // Convert SocketMessage data to DTO for existing UI components
  }
}
```

**Key principles for chat rich content:**
- Reuse existing UI components (like `ReminderCell`) when possible
- Create conversion methods to transform SocketMessage types to app DTOs
- Hard-code display-only properties (like `isCompleted: false`)
- Follow existing padding and layout patterns
- Handle the case in the same pattern as other rich content types

#### 7. Chat History Support
For AI-generated content to appear properly in chat history (after restart or refresh), update the chat history system:

**a) Update ProcessedRichContent enum** in `ChatCellModel.swift`:
```swift
enum ProcessedRichContent: Equatable {
  case goals([ProposedGoal])
  case detectedFood(name: String, meal: FoodItemLog.Meal, servings: [FoodItemServingAmount])
  case createReminder(SocketMessage.CreateReminder)  // Add new case
  // ... other cases
}
```

**b) Update ChatHistoryModifier** in `ChatHistoryModifier.swift`:
Add processing logic in the `processRichContent` method:
```swift
} else if let createReminder = try? JSONDecoder.bloomModel.decode(SocketMessage.CreateReminder.self, from: data) {
  return .createReminder(createReminder)
}
```

**c) Update ChatProcessedRichContentWrapperCell** in `ChatProcessedRichContentWrapperCell.swift`:
Add case to the switch statement:
```swift
case .createReminder(let createReminder):
  ReminderCell(
    reminder: createReminder.asReminderDTO(),
    occurrence: createReminder.occurrences.first?.asReminderOccurrenceDTO(),
    isCompleted: false
  )
```

**Key principles for chat history:**
- Process rich content data in ChatHistoryModifier to avoid async loading in UI
- Use ProcessedRichContent enum to represent pre-processed data
- Reuse the same UI components as live chat for consistency
- Follow the existing switch statement patterns

#### 8. Implementation Considerations
- **Client Integration**: Implement the client-side handling for the new data type
- **Validation**: Additional validation can be added on the client side if needed
- **User Experience**: Soft parsing ensures AI mistakes don't break the user experience
- **Logging**: Consider logging when defaults are used for debugging AI behavior
- **Chat History**: Always update the chat history system to ensure AI-generated content persists across app restarts

This pattern ensures consistent AI integration while maintaining type safety, graceful error handling, persistence across sessions, and clear documentation for the AI model.

#### Deprecated: AssistantSpec Files
**⚠️ IMPORTANT:** The `AssistantSpec+HealthCoach.swift` and `AssistantSpec+HealthGoalSetter.swift` files in the backend are **deprecated and no longer used**. These files were part of an older AI assistant configuration system that has been replaced.

The current AI system uses:
- Function schemas in `String+FunctionSchema.swift`
- Chat prompts in `String+Prompts.swift` 
- Direct function definitions in `Response.Function+Constants.swift`

**Do not update or reference the AssistantSpec files** - they are legacy code that should eventually be removed from the codebase.

This architecture emphasizes:
- **Consistency**: Follow existing patterns
- **Type Safety**: Leverage Swift's type system
- **Performance**: Optimize for smooth user experience
- **Privacy**: Respect user data
- **Maintainability**: Clear organization and naming

## TelemetryDeck A/B Testing & Experiments

Bloom uses TelemetryDeck for A/B testing and experiments. The experiment system provides a consistent pattern for testing feature variations with users.

### Experiment Architecture

The experiment system consists of:
- **ExperimentManager**: Determines which variant a user sees (control/treatment)
- **ExperimentIdentifier**: Type-safe experiment identifiers
- **Experiment**: Enum defining all experiments with display names
- **ExperimentVariant**: Control or treatment
- **ExperimentOverride**: Developer override system for testing

### Creating a New Experiment

#### 1. Define the Experiment
Add your experiment to `Experiments/Experiment.swift`:

```swift
enum Experiment: String, CaseIterable {
  case myNewExperiment = "my_new_experiment"  // New experiment

  var name: String {
    switch self {
    case .myNewExperiment:
      return "My New Experiment"  // Display name for developer settings
    }
  }

  var id: ExperimentIdentifier {
    ExperimentIdentifier(self.rawValue)
  }
}

extension ExperimentIdentifier {
  static let myNewExperiment = Experiment.myNewExperiment.id  // Convenience accessor
}
```

#### 2. Use ExperimentManager in Your View
```swift
struct MyFeatureView: View {
  @Environment(ExperimentManager.self) private var experimentManager

  var body: some View {
    // Your view code
  }
}
```

#### 3. Send Telemetry Signals
Send AB test signals when the experiment decision point is reached (typically when view appears):

```swift
.task {
  // Send AB test signals when view appears
  let variant = experimentManager.variant(for: .myNewExperiment)
  switch variant {
  case .control:
    TelemetryDeck.signal("AB: My Feature Control")
  case .treatment:
    TelemetryDeck.signal("AB: My Feature Treatment")
  }
}
```

#### 4. Implement Variant Logic
Check the variant and execute different code paths:

```swift
Button("Continue") {
  let variant = experimentManager.variant(for: .myNewExperiment)
  switch variant {
  case .treatment:
    // Show new feature for treatment group
    showNewFeature()
  case .control:
    // Keep existing behavior for control group
    showExistingFeature()
  }
}
```

#### 5. Add to Developer Settings
Allow developers to override the experiment variant for testing:

**a) Add to experimentsSection** in `DeveloperSettingsView.swift`:
```swift
var experimentsSection: some View {
  VStack {
    SectionTitleView("Experiments")
      .padding(.horizontal)

    SettingsSectionContainer {
      // Existing experiments...

      Divider()

      ExperimentOverrideView(
        experimentId: ExperimentIdentifier.myNewExperiment.value,
        experimentName: "My New Experiment"
      )
    }
  }
}
```

**b) Update clearAllExperimentOverrides()** in `DeveloperSettingsView.swift`:
```swift
private func clearAllExperimentOverrides() {
  // Add cleanup for your new experiment
  let myNewExperimentKey = String.ExperimentOverrideKey.key(for: ExperimentIdentifier.myNewExperiment.value)
  UserDefaults.standard.removeObject(forKey: myNewExperimentKey)

  // ... other experiments
}
```

This allows testing both variants via Settings > Developer > Experiments.

### Best Practices

**Signal Timing:**
- Send AB test signals when the view/feature appears (not when action is taken)
- This ensures accurate tracking even if users don't complete the action
- Signals should be sent once per session for each experiment decision

**Naming Convention:**
- Signal names: `"AB: [Feature] Control"` and `"AB: [Feature] Treatment"`
- Experiment IDs: Use snake_case (e.g., `my_new_experiment`)
- Display names: Use Title Case (e.g., "My New Experiment")

**Testing:**
- Use developer overrides in Settings > Developer > Experiments to test both variants in the app
  - Select "Control" or "Treatment" to force a specific variant
  - Select "Original" to use the default 50/50 split
- Create previews with both variants for quick visual testing:
  ```swift
  #Preview("Control") {
    PreviewEnvironment(variant: .control) {
      MyFeatureView()
    }
  }

  #Preview("Treatment") {
    PreviewEnvironment(variant: .treatment) {
      MyFeatureView()
    }
  }
  ```

### Ending an Experiment

When an experiment is complete and you want to promote the winning variant to production:

1. **Remove experiment logic** from the feature implementation - make the winning variant the default behavior
2. **Remove AB telemetry signals** - these were specifically for tracking the A/B test
3. **Remove the experiment definition** from `Experiment.swift`
4. **Update `clearAllExperimentOverrides()`** in `DeveloperSettingsView.swift` to remove the experiment cleanup
5. **Update documentation** to reflect the new default behavior

Example: The onboardingPaywall experiment was completed and the treatment variant (showing paywall after onboarding) was promoted to production. All users now see the paywall after completing onboarding.

## Magic Scanner (AI Food Scanning)

Magic Scanner is an async AI-powered food image analysis feature that uses OpenAI's Vision API to detect and log food items from photos.

### Overview
Unlike the traditional food scanner that provides suggestions, Magic Scanner gives its best guess of what's in the photo and processes it asynchronously in the background. The entire flow is designed for resilience with Redis + in-memory fallback, automatic cleanup, and silent push notifications.

### Client Flow
1. **Camera** - User takes a photo of their meal
2. **Review** - User can add optional context text describing the meal
3. **Upload** - Image is uploaded to backend S3 storage, job created in Redis
4. **Background Tracking** - Client tracks processing state (pending → processing → completed/failed)
5. **Status Checks** - Two mechanisms:
   - Silent push notification when processing completes
   - Bulk status check when app enters foreground (checks all pending items)
6. **Completion** - Results automatically populate SwiftData and sync to HealthKit

### Backend Flow
```
Upload → S3 Storage → Redis Job Queue → OpenAI Vision API → Results in Redis → Silent Push Notification
```

1. **Upload Endpoint** (`POST /v1/food/magic-scan-upload`)
   - Stores image to S3 (`magic-scanner/` path)
   - Creates job in Redis with 48-hour TTL
   - Triggers background processing task
   - Returns immediate response with `pending` status

2. **Background Processing** (`MagicScanJobManager.processJob`)
   - Updates status to `processing`
   - Retrieves image from S3
   - Calls OpenAI Vision API with simplified prompt (no suggestions, just best guess)
   - Stores results as JSON in Redis
   - Updates status to `completed` or `failed`
   - Sends silent push notification to user's device

3. **Status Check Endpoint** (`POST /v1/food/magic-scan-status`)
   - Accepts array of processing identifiers
   - Queries Redis for each job
   - Returns current status, servings (if completed), or error message

### Type Safety Pattern
```swift
// Shared enum in BloomModel
public enum MagicScanStatus: String, Codable, Sendable {
  case pending
  case processing
  case completed
  case failed
}
```

- **Client side**: Uses strongly-typed enum with exhaustive switch statements
- **Backend side**: Stores raw strings in Redis for flexibility, converts to enum at API boundaries
- **Benefits**: Compile-time checking, autocomplete, refactor-friendly

### Resilience Pattern (Redis + In-Memory Fallback)
`MagicScanJobManager` follows the same pattern as `ChatHistory`:

```swift
final actor MagicScanJobManager {
  private let redis: RedisClient
  private var fallbackJobs: [String: MagicScanJob] = [:]
  private var redisIsHealthy = true

  // Always write to both Redis and in-memory
  // Read from Redis if healthy, fallback to in-memory if not
  // Auto-sync when Redis recovers
}
```

### Data Retention & Cleanup
- **Redis Jobs**: 48-hour TTL set automatically on creation
- **S3 Images**: Daily cron job (runs at 2 AM) deletes images older than 48 hours
- **Cron Schedule**: `"0 2 * * *"` in `configure+Cron.swift`
- **Cleanup Method**: `ImageStorage.deleteOldImages(olderThan:path:)`

### Error Handling
- **Upload Failures**: Shows user-facing alert using `AlertDetails` pattern
- **Processing Failures**: Marks job as `failed` in Redis, sends push notification
- **Network Errors**: Handled gracefully with fallback to in-memory storage
- **S3 Retrieval Failures**: Logs error and marks job as failed

### Models & Files

**iOS:**
- `FoodItemLog.swift` - SwiftData model with processing state
- `MagicScannerReviewCardView.swift` - Review screen with upload logic
- `MagicScanStatusChecker.swift` - Handles push notifications and foreground checks
- `NutritionTrackingViewModel.swift` - Business logic (logMagicScan, completeMagicScan, failMagicScan)

**Shared (BloomModel):**
- `MagicScanStatus.swift` - Type-safe status enum
- `MagicScanUploadRequest.swift` / `MagicScanUploadResponse.swift`
- `MagicScanStatusRequest.swift` / `MagicScanStatusResponse.swift`

**Backend:**
- `MagicScanJobManager.swift` - Actor managing Redis jobs and processing
- `FoodController.swift` - API endpoints
- `OpenAIService.swift` - `estimateCaloriesMagicScan` method
- `ImageStorage.swift` - S3 operations including cleanup
- `configure+Cron.swift` - Daily cleanup job

### Key Differences from Traditional Scanner
- **No Suggestions**: Only returns best guess (uses `magicScanEstimate` schema vs `aiEstimate`)
- **Async Processing**: Processing happens in background, not blocking user
- **Push Notifications**: Silent notifications alert user when processing completes
- **Automatic Cleanup**: Images and jobs expire after 48 hours
- **Simplified UX**: Less user interaction required, more automated
## Admin API: replace, not patch

`PUT /v1/admin/food/replace` (`AdminFoodController.replaceFood`) **overwrites every field**, nil
included. Only `name`, `category` and `country` are guarded by `if let`; everything else is assigned
straight from the request, so any field the caller omits is written as NULL.

There is no partial update. Sending only the fields you changed erases the rest, and the call still
returns 200 - the damage is silent, and on `essential-1` there is no rollback to undo it with.

```swift
// Wrong: wipes calories, sugar, serving, brand and everything else not listed
{"foodItemRecord": {"id": {...}, "state": "verified", "sodium": 0}}

// Right: read the record, change what you mean to, send it all back
```

Gardener is safe only because its detail view always holds a complete record. Any new caller must do
the same: fetch first, mutate, send the whole thing.

`PATCH /v1/admin/food/update` is a deprecated alias with identical semantics, kept so Gardener builds
predating the rename keep working. Remove it once they have all been rebuilt.

Making this a genuine patch means distinguishing "absent" from "explicitly null" in the request,
which the current wire format cannot express.

## Onboarding

`OnboardingRootViewTreatment` steps through: warm opening, personalization, biological age intro, Health permission, personal details, biological age result, goals, notifications, other permissions, finish. The older screens still in use are in `Onboarding/Control/`, along with several nothing shows any more.

- **It leads with biological age.** The intro says what sharing Health data gets the user before the permission screen asks for it, and the result keeps that promise. The result comes after personal details because the calculation needs the birth year.
- **Nothing may trap the user.** No Health access and no data look the same to the app, so the result screen has a "not enough data yet" state, and offers Continue after 8 seconds even if it is still calculating.
- **`Step`'s raw value is stored** so people resume where they left off. A new step takes an unused number whatever its place in the order. 2 and 8 are retired.
- **Continuing from the Health screen is recorded as consent.** The line above the button asks for it. Keep it friendly, but keep it. Age isn't part of it: the next step checks that, from the birth year. The screen's text has to name every purpose, and that AI analysis leaves the device. Change what it says and raise `healthDataConsentScreenVersion`.
- **Funnel**: each step sends one "OB ..." signal when it appears. "OB Bio Age Outcome" says only `calculated` or `notEnoughData`.

## Optional Sign-In

An account is only asked for when someone uses something that needs one. `AuthTokenManager.shared.isAuthenticated` can be false anywhere in the app, for as long as the user likes, subscribed or not.

- **Every backend route except sign-in needs an account.** `URLSession.authenticatedBloomRequest` throws `SignInRequiredError` before anything is sent. That is the backstop: a feature asks first, so nobody meets it as an error.
- **Asking**: `SignedInAction(presentedSheet:reason:)` for something free that needs an account (food search, barcodes). `EntitledAction`, `AsyncEntitledAction` and `EntitledPresent` take a `signInReason` for something that also needs Bloom Plus: paywall, welcome screen, sign-in, then the action. Closing the sheet drops the action. A new feature that calls the backend goes through one of these, with its own `SignInReason`.
- **Never ask mid-typing or on appear.** Where content would be, show `SignInPromptCell` (Today and Monitor insights, food search results).
- **Background work** (push token, insights, sales, magic scan status, identify) returns early when signed out, without storing anything that says it succeeded.
- **Consent given while signed out is kept** by `ConsentManager` and sent first thing after sign-in. Recording it must not throw: the screen after subscribing waits for it.
- **Signing in** ends in `UserController.completeSignIn`, which catches up on all of it. Views that depend on it observe `AuthTokenManager`, not `UserController`.
- **Subscriptions belong to the app's own user ID**, not the account, so buying before signing in is fine.
- **Funnel**: "View Login" and "Did Log In", each with the `reason`.
- **Simulator**: Sign in with Apple can't finish there. With `simulator_sign_in_token` in the App Group's defaults, a debug build's sheet offers "Use Simulator Account".

## Age Assurance

Bloom is 18+. Two checks enforce it:

- **Birth year** (`OnboardingUserDetailsView`), for everyone. Skipped when Apple Health has an adult's birthday. It stays required because biological age and goals need it.
- **Apple's Declared Age Range** (`requiresAdultAgeRange()` on `RootView`), at each launch, only where `isEligibleForAgeFeatures` says the law requires it (Texas SB 2420, California AB 1043). Someone reported as under 18 gets `AgeRestrictedView` instead of the app, whatever birth year they entered. No answer means the birth year decides.

`AgeSignal` is never stored, logged, or sent to analytics, the backend or Bud: those laws limit what it may be used for. The API needs the `com.apple.developer.declared-age-range` entitlement. **It isn't in `Bloom.entitlements` yet**, because the Declared Age Range capability isn't enabled on the App IDs; until both are done the check never blocks anyone. It can only be tried on a device (Settings > Developer > Sandbox Apple Account > Manage > Age Assurance).

## Localization

The app localizes through **String Catalogs** (`Localizable.xcstrings`), one per target that owns
user-facing text: the iOS app, the watch app, both widget extensions, the Device Activity report and
Shield configuration extensions, and the CoreHealth, BloomUI and DataContainer frameworks. All
targets use synchronized folder groups, so a catalog dropped into the target's folder is picked up
automatically.

`SWIFT_EMIT_LOC_STRINGS = YES` is set in both xcconfigs, so the compiler extracts strings on every
build. Never hand-edit the English entries in a catalog — write the string in code and let the build
put it there.

### Which strings need work

| Code | Extracted automatically? | What to do |
|---|---|---|
| `Text("Log Water")`, `Button("Save")`, `.navigationTitle("Today")` | Yes — these take `LocalizedStringKey` | Nothing |
| `Text("You logged \(count) meals")` | Yes | Nothing |
| `Text(someString)` | **No** — this is the verbatim `StringProtocol` overload | Localize where the string is produced |
| `let title = "Log Water"` | **No** | `String(localized:)` |
| UIKit (`label.text`, `UIAlertAction(title:)`) | **No** | `String(localized:)` |
| App Intents `title:` / `LocalizedStringResource` | Yes | Nothing |

### Display names

Display text that isn't a SwiftUI literal is produced with `String(localized:comment:)`. The property
keeps its `String` type, so call sites don't change:

```swift
public var name: String {
  switch self {
  case .low: String(localized: "Low", comment: "Blood pressure category")
  case .normal: String(localized: "Normal", comment: "Blood pressure category")
  }
}
```

**From a framework, pass the bundle.** `String(localized:)` defaults to `Bundle.main`, which is the
host app — the framework's own catalog is a different bundle. Use the handles in each framework
(`Bundle.coreHealth`, `Bundle.bloomUI`, `Bundle.dataContainer`), spelled out rather than as `.coreHealth`:

```swift
String(localized: "Cross Training", bundle: Bundle.coreHealth)
```

### Never localize values that leave the device

A localized display name must not end up in analytics, backend payloads, persisted records or logs —
it would fragment the data by language. Where a name is needed for both, the type exposes two
properties: `name` (localized, for display) and `canonicalName` (stable English, for everything
else). `HKWorkoutActivityType` and `HKBiologicalSex` follow this pattern. If the type has a `String`
raw value, use `rawValue` at the wire/analytics site instead.

Before localizing a display property, grep its call sites for `TelemetryDeck.signal`, network request
bodies, chat/AI payloads and SwiftData writes.

### fr-CA does not fall back to fr

There are two different localization fallbacks and only one of them chains by language:

- **Picking which `.lproj` to use** does match a parent language. A device set to fr-CA with no
  `fr-CA.lproj` in the bundle resolves to `fr.lproj`.
- **Looking a key up inside the chosen table** does not chain. A missing key goes straight to
  `CFBundleDevelopmentRegion`, which is `en`.

So a partial fr-CA localization is strictly *worse* than none: declaring fr-CA opts the app out of
the fr match it would otherwise get for free, then serves English for every key fr-CA doesn't itself
define. There is no `CFBundleLocalizationFallback`-style setting; the chain is `fr-CA → en`, period.

fr-CA is not a cosmetic variant — fr addresses the user as **vous**, fr-CA as **tu** — so it can't
simply be deleted either. Both languages are kept, and `Scripts/sync-fr-ca.py` copies fr into fr-CA
for every string with no second-person address, leaving anything that says "vous" to be translated by
hand. Run it whenever French strings are added:

```bash
cd Apps/Bloom && python3 Scripts/sync-fr-ca.py
```

### CI gates

Four checks run on every push and PR to `main` and `develop` (`.github/workflows/localization.yml`).
They're plain JSON checks over the catalogs — no Xcode, no simulator:

| Script | Catches |
|---|---|
| `validate-localization.py` | Placeholder mismatches between a string and its translations (a `String(format:)` crash). Also runs as a build phase. |
| `check-unlocalized-literals.py` | A literal shown on screen that never reaches a catalog. |
| `check-localization-coverage.py` | A shipped string with no translation in de, es, fr, fr-CA or nl. |
| `sync-fr-ca.py --check` | French moved on and fr-CA wasn't re-synced. |

Coverage is absolute: there is no baseline of accepted gaps, so a new string ships with all five
translations or CI fails.

Coverage is deliberately not a build phase — failing a local build the moment someone types a new
`Text("...")` would be miserable.

### Strings that must not be "cleaned up" in translation

The WeatherKit attribution link (`WeatherTodayCell`) contains U+F8FF, the Apple logo glyph. Apple
requires that attribution, and it has to survive into every language - a translator who replaces it
with the word "Apple", or a copy/paste that drops the private-use character, breaks the requirement.
The French value is `Propulsé par  Météo`.

When adding a language, check that glyph is present:

```bash
python3 -c "import json; d=json.load(open('Apps/Bloom/Bloom/Localizable.xcstrings')); \
  print({k: v for k, v in d['strings']['Powered by  Weather']['localizations'].items()})"
```

### Known gaps

- `DrinkType`'s built-in names are stored `String` properties that are also persisted and sent as
  telemetry, so they're still English. They need a display/identifier split first.
- Interpolated string literals assigned to `String` (rather than passed to `Text`) are not all
  converted yet — `String(localized: "Reading \(list)...")` is the pattern to follow.
- Plurals still read as `"\(count) meals"` in places. Those want a plural variation in the catalog
  (edit the entry in Xcode's String Catalog editor), not a hand-rolled `if count == 1` branch.
- Dates, measurements and numbers should go through `Date.FormatStyle` / `Measurement` formatters
  rather than interpolated strings, so they follow the reader's locale.
