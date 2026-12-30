//
//  BiologicalAgeMetric+Explanation.swift
//  Bloom
//

import SwiftUI
import AppUI
import CoreHealth

extension BiologicalAgeMetric {

  /// What the factor is, and why it says something about aging.
  var aboutText: LocalizedStringKey {
    switch self {
    case .vo2Max: "VO₂ max is how much oxygen your body can use when you work hard. It usually falls with age, and a higher level is strongly linked to a longer, healthier life, so it counts for more than any other factor. Bloom compares yours to the cardio fitness levels for your age."
    case .restingHeartRate: "A lower resting heart rate usually means your heart moves more blood with each beat. Bloom compares yours to what's typical at different ages."
    case .heartRateRecovery: "This is how far your heart rate drops in the first minute after a workout. A faster drop is a sign of a fit heart and a nervous system that settles quickly."
    case .hrvTrend: "Heart rate variability differs a lot from person to person, so Bloom compares you to yourself: your last 7 days against your last 30. A rising trend suggests you're recovering well."
    case .heartRateReserve: "This is the gap between your highest heart rate and your resting heart rate. It tends to shrink with age, and a wide gap means your heart has more to give when you need it. A week without a hard effort makes it look smaller than it is."
    case .zoneMinutes: "Zone minutes add up the time your workouts keep your heart rate up, with harder effort counting for more. Around 75 a week is neutral here, and the benefit grows up to 300."
    case .activityLevel: "This compares all the energy you burn in a day to what you'd burn at rest. It captures everything you do, not only workouts."
    case .walkingSpeed: "Walking takes your heart, lungs, muscles, and balance working together. That's why everyday walking speed is one of the simplest signs of how well a body is aging."
    case .stairClimbSpeed: "Climbing stairs takes leg power, which fades faster with age than strength does. Bloom compares how quickly you climb to what's typical at different ages."
    case .sleepScore: "Your sleep score sums up how long and how well you slept. Regularly sleeping well supports your heart, metabolism, and memory."
    case .sleepDurationVariability: "This is how much your sleep changes from one night to the next. Steady sleep is linked to better heart and metabolic health, even when the average stays the same."
    case .bedtimeConsistency: "This is how much your bedtime moves around. A regular bedtime keeps your body clock in step, which helps you fall asleep and sleep deeply."
    case .sleepHeartRate: "Your heart rate is at its calmest while you sleep. A lower one usually means good fitness and recovery, while alcohol, late meals, stress, or illness can push it up."
    case .sleepRespiratoryRate: "This is how many breaths you take each minute while asleep. It's normally very steady, so a lasting rise can be a sign of illness or strain."
    case .bodyFatPercentage: "Carrying more body fat than your body needs is linked to heart disease and diabetes. Bloom looks at body fat rather than weight, because muscle is good for you."
    case .bloodPressure: "High blood pressure wears on your heart, brain, and kidneys, often without symptoms. Bloom scores the category your systolic and diastolic readings fall in. A normal reading adds nothing, so this factor can only add years."
    case .smoking: "Smoking ages almost every part of the body. After quitting, the effect on your biological age fades year by year. Never having smoked adds nothing, so this factor can only add years."
    case .alcohol: "Bloom looks at your drinks over the last 7 days, and days with a lot of drinks count the most. A light week adds nothing, so this factor can only add years."
    @unknown default: LocalizedStringKey(rawValue)
    }
  }

  /// What moves the factor the right way.
  var improvementText: LocalizedStringKey {
    switch self {
    case .vo2Max: "Mix longer easy sessions with one or two hard interval workouts a week. Expect changes over months, not days. An outdoor walk, run, or hike with your Apple Watch gives it a new reading."
    case .restingHeartRate: "Regular cardio, good sleep, and less alcohol all help bring it down over a few weeks."
    case .heartRateRecovery: "Build your cardio fitness, and add a few harder intervals each week. Keep your watch on after a workout ends so it can take the reading."
    case .hrvTrend: "Give yourself easy days after hard ones, keep a regular bedtime, and go easy on alcohol. Dips after hard training or a bad night are normal."
    case .heartRateReserve: "Cardio lowers your resting heart rate, and an occasional hard effort lets your watch see how high your heart rate can go."
    case .zoneMinutes: "Spread a few workouts through the week. Brisk walks count too, as long as your heart rate comes up."
    case .activityLevel: "Small things add up: walk short trips, take the stairs, and break up long stretches of sitting."
    case .walkingSpeed: "Walk often, and pick up the pace for a few minutes at a time. Strength training for your legs helps too."
    case .stairClimbSpeed: "Take the stairs when you can, and add squats, lunges, or step-ups to build leg power."
    case .sleepScore: "Aim for 7 to 9 hours in a cool, dark room, and wind down away from screens."
    case .sleepDurationVariability: "Protect the same sleep window every night, weekends included, rather than catching up later."
    case .bedtimeConsistency: "Pick a bedtime you can keep and stay within about 30 minutes of it, weekends included."
    case .sleepHeartRate: "Finish meals, alcohol, and hard workouts a few hours before bed, and keep your bedroom cool."
    case .sleepRespiratoryRate: "Cardio fitness and a healthy weight both help. If it stays higher than usual for you, talk to your doctor."
    case .bodyFatPercentage: "Combine strength training with enough protein, and make changes you can keep up. Slow progress lasts longer."
    case .bloodPressure: "Less salt, more movement, good sleep, and less alcohol can all help. If your readings stay high, talk to your doctor."
    case .smoking: "Quitting helps at any age, and the benefits start within days. Your doctor can help you find the way that suits you."
    case .alcohol: "Plan a few days without alcohol each week, and avoid having several drinks in one day."
    @unknown default: LocalizedStringKey(rawValue)
    }
  }

  /// The screen with everything else Bloom shows about the factor.
  @MainActor var detailsDestination: AnyView? {
    switch self {
    case .vo2Max: VO2MaxDetailsView().asAny
    case .restingHeartRate, .heartRateRecovery, .heartRateReserve: HeartHealthDetailsView().asAny
    case .hrvTrend: HRVDetailsView().asAny
    case .zoneMinutes: ExerciseEffectivenessView().asAny
    case .activityLevel: ActivityLevelDetailsView().asAny
    case .walkingSpeed, .stairClimbSpeed: MobilityDetailsView().asAny
    case .sleepScore: SleepScoreHistoryView().asAny
    case .sleepDurationVariability, .bedtimeConsistency: BedtimeSleepDurationDetailsView().asAny
    case .sleepHeartRate, .sleepRespiratoryRate: SleepMetricsDetailsView().asAny
    case .bodyFatPercentage: BodyCompositionDetailsView().asAny
    case .bloodPressure: BloodPressureDetailsView().asAny
    case .smoking: SmokingDetailsView().asAny
    case .alcohol: AlcoholDetailsView().asAny
    @unknown default: nil
    }
  }
}
