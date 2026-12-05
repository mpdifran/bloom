//
//  DetectedFood+Helpers.swift
//  Bloom-Backend
//
//  Created by Mark DiFranco on 2025-05-23.
//

import Foundation
import BloomModel

extension DetectedFood.FoodItem {

  /// True when the model put the totals eaten into the per-serving nutrient fields. The app multiplies
  /// nutrients by `servingCount`, so these would be counted twice (3 eggs at 216 kcal logs 648).
  /// The model reports `totalCalories` as well: if `calories` already equals it while more (or less) than
  /// one serving was eaten, the nutrients are totals.
  var reportedTotalsAsPerServing: Bool {
    guard abs(servingCount - 1) > 0.1, servingCount > 0,
          let totalCalories, totalCalories > 0 else {
      return false
    }
    let tolerance = totalCalories * 0.1
    let caloriesMatchTotal = abs(calories.value - totalCalories) <= tolerance
    let multipliedMatchesTotal = abs(calories.value * servingCount - totalCalories) <= tolerance
    return caloriesMatchTotal && !multipliedMatchesTotal
  }

  /// What every nutrient is multiplied by to make it per serving.
  private var perServingScale: Double {
    reportedTotalsAsPerServing ? 1 / servingCount : 1
  }

  func asServing() -> EstimateFoodCaloriesResponse.Serving {
    .init(
      servings: servingCount,
      item: asFoodItem()
    )
  }

  func asFoodItem() -> BloomModel.FoodItem {
    BloomModel.FoodItem(
      id: FoodItemIdentifier(UUID().uuidString),
      name: name,
      brandName: brandName,
      flavour: flavour,
      country: nil,
      calories: perServing(calories),
      protein: protein.map(perServing),
      carbohydrates: carbohydrates.map(perServing),
      fat: fat.map(perServing),
      saturatedFat: saturatedFat.map(perServing),
      transFat: transFat.map(perServing),
      polyunsaturatedFat: polyunsaturatedFat.map(perServing),
      monounsaturatedFat: monounsaturatedFat.map(perServing),
      fiber: fiber.map(perServing),
      sugar: sugar.map(perServing),
      cholesterol: cholesterol.map(perServing),
      sodium: sodium.map(perServing),
      calcium: calcium.map(perServing),
      iron: iron.map(perServing),
      potassium: potassium.map(perServing),
      magnesium: magnesium.map(perServing),
      zinc: zinc.map(perServing),
      vitaminA: vitaminA.map(perServing),
      vitaminB6: vitaminB6.map(perServing),
      vitaminB12: vitaminB12.map(perServing),
      vitaminC: vitaminC.map(perServing),
      vitaminD: vitaminD.map(perServing),
      vitaminE: vitaminE.map(perServing),
      servingName: parsedServing.name,
      servingQuantity: parsedServing.quantity,
      ingredients: nil,
      category: .aiGenerated,
      isVerified: false
    )
  }

  private func perServing(_ quantity: DetectedFood.Quantity) -> BloomModel.FoodItem.Quantity {
    .init(value: quantity.value * perServingScale, unit: quantity.unit)
  }

  /// Splits a serving name like "1 large egg (50 g)" into "1 large egg" and 50 g, so the app can show
  /// the serving's mass. Names without a recognised mass in brackets at the end are kept whole.
  var parsedServing: (name: String, quantity: BloomModel.FoodItem.Quantity?) {
    let pattern = #"^(.*?)\s*\(\s*(\d+(?:\.\d+)?)\s*(g|grams?|ml|mL|oz)\s*\)\s*$"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
          let match = regex.firstMatch(
            in: servingName,
            range: NSRange(servingName.startIndex..., in: servingName)
          ),
          let nameRange = Range(match.range(at: 1), in: servingName),
          let valueRange = Range(match.range(at: 2), in: servingName),
          let unitRange = Range(match.range(at: 3), in: servingName),
          let value = Double(servingName[valueRange]) else {
      return (servingName, nil)
    }

    let name = String(servingName[nameRange])
    guard !name.isEmpty else {
      return (servingName, nil)
    }

    let unit: String
    switch servingName[unitRange].lowercased() {
    case "ml": unit = "mL"
    case "oz": unit = "oz"
    default: unit = "g"
    }
    return (name, .init(value: value, unit: unit))
  }
}
