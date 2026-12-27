//
//  DetectedFoodParsingTests.swift
//  Bloom-Backend
//
//  Created by Mark DiFranco on 2025-05-23.
//

@testable import App
import XCTVapor
import Testing
import BloomModel

@Suite("DetectedFoodParsingTests")
struct DetectedFoodParsingTests {

  private let decoder = JSONDecoder.bloomModel

  @Test(arguments: [
    (String.AIJSON.turkeySandwich, 4)
  ])
  func parsingJSONFromAI(
    inputJSON: String,
    expectedNumberOfFoodItems: Int
  ) async throws {
    let data = inputJSON.data(using: .utf8)!

    let sut = try decoder.decode(DetectedFood.self, from: data)

    #expect(sut.foodItems.count == expectedNumberOfFoodItems)
  }

  @Test func replacesPreviousIsOptionalAndDecoded() throws {
    let food = #"{"name": "Toast", "meal": "lunch", "foodItems": []}"#
    let correction = #"{"name": "Toast", "meal": "lunch", "foodItems": [], "replacesPrevious": true}"#

    #expect(try decoder.decode(DetectedFood.self, from: Data(food.utf8)).replacesPrevious == nil)
    #expect(try decoder.decode(DetectedFood.self, from: Data(correction.utf8)).replacesPrevious == true)
  }

  /// Older apps log every food as a new entry, so the field may only be described to apps that
  /// replace one, and the base prompt (sent to every app) must not mention it.
  @Test func onlyTheReplacingPromptDescribesReplacesPrevious() {
    #expect(!String.Prompt.chatAssistant.contains("replacesPrevious"))
    #expect(!String.Prompt.foodCorrectionInApp.contains("replacesPrevious"))
    #expect(String.Prompt.foodCorrectionByReplacing.contains(#""replacesPrevious": true"#))
  }

  /// Reported as "I can see the thinking process of the AI".
  @Test func theBasePromptForbidsNarratingReasoning() {
    #expect(String.Prompt.chatAssistant.contains("Never show your reasoning or planning"))
  }

  /// A model with no price is charged at the dearest rate, which would cut users off early.
  @Test func theModelsInUseArePriced() {
    #expect(ModelPricing.cost(model: .GPT6.terra, inputTokens: 1_000_000, outputTokens: 1_000_000) == 6_000_000)
    #expect(ModelPricing.cost(model: .GPT6.luna, inputTokens: 1_000_000, outputTokens: 1_000_000) == 600_000)
  }

  /// Clients already in the wild declare 1 and must keep getting search.
  @Test func capabilityThresholdsDontMoveWithTheCurrentVersion() {
    #expect(SocketMessage.sourcesProtocolVersion == 1)
    #expect(SocketMessage.foodReplacementProtocolVersion == 2)
    #expect(SocketMessage.currentProtocolVersion >= SocketMessage.foodReplacementProtocolVersion)
  }

  @Test func perServingValuesAreKept() throws {
    let item = try decodeItem(servingCount: 3, calories: 72, totalCalories: 216, protein: 6.3)

    #expect(!item.reportedTotalsAsPerServing)
    let serving = item.asServing()
    #expect(serving.servings == 3)
    #expect(serving.item.calories?.value == 72)
    #expect(serving.item.protein?.value == 6.3)
  }

  /// Tori's three-egg omelette: 216 kcal is the total, but it arrived in the per-serving field with
  /// servingCount 3, so the app logged 648.
  @Test func totalsSentAsPerServingAreDivided() throws {
    let item = try decodeItem(servingCount: 3, calories: 216, totalCalories: 216, protein: 18.9)

    #expect(item.reportedTotalsAsPerServing)
    let serving = item.asServing()
    #expect(serving.servings == 3)
    #expect(abs((serving.item.calories?.value ?? 0) - 72) < 0.001)
    #expect(abs((serving.item.protein?.value ?? 0) - 6.3) < 0.001)
  }

  @Test func fractionalServingTotalsAreScaledUp() throws {
    // Half a bagel at 140 kcal, sent as the per-serving value: one serving (a whole bagel) is 280.
    let item = try decodeItem(servingCount: 0.5, calories: 140, totalCalories: 140)

    #expect(item.reportedTotalsAsPerServing)
    #expect(abs((item.asServing().item.calories?.value ?? 0) - 280) < 0.001)
  }

  @Test(arguments: [
    (1.0, 216.0, 216.0 as Double?),
    (3.0, 216.0, nil as Double?),
    (3.0, 216.0, 648.0 as Double?)
  ])
  func valuesAreLeftAloneWithoutEvidenceOfTotals(
    servingCount: Double,
    calories: Double,
    totalCalories: Double?
  ) throws {
    let item = try decodeItem(servingCount: servingCount, calories: calories, totalCalories: totalCalories)

    #expect(!item.reportedTotalsAsPerServing)
    #expect(item.asServing().item.calories?.value == calories)
  }

  @Test func missingCaloriesThrowsInsteadOfCrashing() throws {
    let json = #"{"name": "Eggs", "servingName": "1 large egg (50 g)", "servingCount": 3}"#

    #expect(throws: DecodingError.self) {
      try decoder.decode(DetectedFood.FoodItem.self, from: Data(json.utf8))
    }
  }

  @Test(arguments: [
    ("1 large egg (50 g)", "1 large egg", 50.0 as Double?, "g" as String?),
    ("1 cup (240 ml)", "1 cup", 240.0 as Double?, "mL" as String?),
    ("1 slice (35.5 grams)", "1 slice", 35.5 as Double?, "g" as String?),
    ("1 bar", "1 bar", nil as Double?, nil as String?),
    ("(50 g)", "(50 g)", nil as Double?, nil as String?)
  ])
  func servingNameMassIsParsed(
    servingName: String,
    expectedName: String,
    expectedValue: Double?,
    expectedUnit: String?
  ) throws {
    let item = try decodeItem(servingName: servingName, servingCount: 1, calories: 100, totalCalories: 100)

    let foodItem = item.asFoodItem()
    #expect(foodItem.servingName == expectedName)
    #expect(foodItem.servingQuantity?.value == expectedValue)
    #expect(foodItem.servingQuantity?.unit == expectedUnit)
  }

  @Test func flavourIsKeptSeparateFromBrand() throws {
    let json = """
      {"name": "Yogurt", "brandName": "Oikos", "flavour": "Vanilla",
       "servingName": "1 cup (150 g)", "servingCount": 1, "calories": 120, "totalCalories": 120}
      """
    let item = try decoder.decode(DetectedFood.FoodItem.self, from: Data(json.utf8))

    let foodItem = item.asFoodItem()
    #expect(foodItem.brandName == "Oikos")
    #expect(foodItem.flavour == "Vanilla")
  }

  private func decodeItem(
    servingName: String = "1 large egg (50 g)",
    servingCount: Double,
    calories: Double,
    totalCalories: Double?,
    protein: Double? = nil
  ) throws -> DetectedFood.FoodItem {
    var object: [String: Any] = [
      "name": "Eggs",
      "servingName": servingName,
      "servingCount": servingCount,
      "calories": calories
    ]
    object["totalCalories"] = totalCalories
    object["protein"] = protein
    let data = try JSONSerialization.data(withJSONObject: object)
    return try decoder.decode(DetectedFood.FoodItem.self, from: data)
  }
}

private extension String {
  enum AIJSON { }
}

private extension String.AIJSON {
  static let turkeySandwich: String = """
    {
      "meal": "lunch",
      "name": "Turkey Sandwich on Whole Wheat Bread",
      "foodItems": [
        {
          "name": "Whole Wheat Bread",
          "servingCount": 2,
          "servingName": "1 slice (35 g)",
          "calories": 70,
          "totalCalories": 140,
          "protein": 3,
          "fat": 1,
          "carbohydrates": 12,
          "fiber": 2,
          "sugar": 1,
          "sodium": 150
        },
        {
          "name": "Turkey",
          "servingCount": 4,
          "servingName": "1 oz (28 g)",
          "calories": 30,
          "totalCalories": 120,
          "protein": 7,
          "fat": 0.4,
          "carbohydrates": 0,
          "fiber": 0,
          "sugar": 0,
          "sodium": 600
        },
        {
          "name": "Lettuce",
          "servingCount": 1,
          "servingName": "1 leaf (10 g)",
          "calories": 1,
          "totalCalories": 1,
          "protein": 0.1,
          "fat": 0,
          "carbohydrates": 0.2,
          "fiber": 0.1,
          "sugar": 0,
          "sodium": 1
        },
        {
          "name": "Tomato",
          "servingCount": 2,
          "servingName": "1 slice (20 g)",
          "calories": 2.5,
          "totalCalories": 5,
          "protein": 0.25,
          "fat": 0,
          "carbohydrates": 0.5,
          "fiber": 0.1,
          "sugar": 0.25,
          "sodium": 0.5
        }
      ]
    }
    """
}
