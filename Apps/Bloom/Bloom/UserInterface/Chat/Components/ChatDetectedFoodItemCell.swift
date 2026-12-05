//
//  ChatDetectedFoodItemCell.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-04-17.
//

import SwiftUI
import BloomModel
import CoreHealth

struct ChatDetectedFoodItemCell: View {
  let foodItemServing: FoodItemServingAmount

  var body: some View {
    HStack {
      foodDetailsContentView

      Spacer()

      caloriesView
    }
  }
}

private extension ChatDetectedFoodItemCell {

  var food: FoodItem {
    foodItemServing.foodItem
  }

  var foodDetailsContentView: some View {
    VStack(alignment: .leading) {
      Text(food.name)
        .bold()

      Group {
        if let servingDescription {
          Text(verbatim: servingDescription)
        }
        // Not shown for one serving: the description above already says "1 slice", and "1 servings"
        // was wrong. A catalog plural can't fix it, because the count is a formatted decimal string.
        if foodItemServing.serving != 1 {
          Text("\(servingCountText) servings")
        }
      }
      .foregroundStyle(.secondary)
      .font(.caption)
    }
    .selectable()
  }

  /// Nutrients are per serving, so the headline is the total eaten: the same number the Nutrition
  /// screen shows once it's logged. When there's more (or less) than one serving, the per-serving
  /// value is shown under it as "72 × 3" so the math is visible.
  @ViewBuilder
  var caloriesView: some View {
    if let calories = food.calories?.value {
      VStack(alignment: .trailing, spacing: 0) {
        Text(verbatim: "\((calories * foodItemServing.serving).format())")
          .bold()
          .font(.title2)
          .foregroundStyle(.tint)
        Text("cal")
          .font(.caption)
          .foregroundStyle(.secondary)
        if foodItemServing.serving != 1 {
          Text(verbatim: "\(calories.format()) × \(servingCountText)")
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
      }
      .fontDesign(.rounded)
    }
  }

  /// "1 large egg (50 g)". Shown whenever there's a serving name, so the user can see what one serving
  /// is, even when its mass is unknown.
  var servingDescription: String? {
    guard let servingName = food.servingName, servingName.isNotEmpty else { return nil }
    guard let servingQuantity = food.servingQuantity else { return servingName }
    return "\(servingName) (\(servingQuantity.value.format()) \(servingQuantity.unit))"
  }

  /// Keeps fractions ("1.5", "0.5") instead of rounding them to a whole number.
  var servingCountText: String {
    foodItemServing.serving.formatted(.number.precision(.fractionLength(0...2)))
  }
}

#Preview {
  PreviewEnvironment {
    VStack {
      ChatDetectedFoodItemCell(
        foodItemServing: FoodItemServingAmount(
          serving: 2,
          foodItem: .Preview.ritzCrackers
        )
      )
      ChatDetectedFoodItemCell(
        foodItemServing: FoodItemServingAmount(
          serving: 1,
          foodItem: .Preview.ritzCrackers
        )
      )
    }
    .padding()
  }
}
