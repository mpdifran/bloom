//
//  BioAgeFactorDetailsView.swift
//  Bloom
//

import SwiftUI
import AppUI
import SFSafeSymbols
import CoreHealth

/// One factor of the biological age: what it does to it, how that comes about, and how it went over time.
struct BioAgeFactorDetailsView: View {
  @State private var viewModel: BioAgeFactorViewModel
  @State private var period: StatTimePeriod = .threeMonths
  @State private var presentedNavigationDestination: AnyView?

  init(metric: BiologicalAgeMetric, result: BiologicalAgeResult) {
    self.init(viewModel: BioAgeFactorViewModel(metric: metric, result: result))
  }

  init(viewModel: BioAgeFactorViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    BloomScrollView {
      BioAgeFactorHeroView(viewModel: viewModel)

      if viewModel.hasHistory {
        BioAgeFactorHistoryView(viewModel: viewModel, period: $period)
      }

      BioAgeFactorScaleView(viewModel: viewModel)

      BioAgeFactorMathView(viewModel: viewModel)

      explanation

      BioAgeFactorComparisonView(viewModel: viewModel)

      moreButton

      MedicalDisclaimerFooterView()
    }
    .navigationTitle(viewModel.metric.displayName)
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination($presentedNavigationDestination)
    .task(id: period) {
      await viewModel.load(period)
    }
  }
}

private extension BioAgeFactorDetailsView {

  var explanation: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Why It Matters")
        .font(.title3)
        .bold()
        .fontDesign(.rounded)
      Text(viewModel.metric.aboutText)

      Text("What Helps")
        .font(.title3)
        .bold()
        .fontDesign(.rounded)
        .padding(.top, 8)
      Text(viewModel.metric.improvementText)
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardContainer()
  }

  var moreButton: some View {
    Button {
      presentedNavigationDestination = viewModel.metric.detailsDestination
    } label: {
      HStack {
        Text("See More Data")
          .bold()
          .fontDesign(.rounded)
        Spacer()
        DisclosureIndicator()
      }
      .cardContainer()
    }
    .buttonStyle(.plain)
  }
}

#Preview("Younger") {
  PreviewEnvironment {
    NavigationStack {
      BioAgeFactorDetailsView(viewModel: .preview(.vo2Max))
    }
  }
}

#Preview("Older") {
  PreviewEnvironment {
    NavigationStack {
      BioAgeFactorDetailsView(viewModel: .preview(.restingHeartRate))
    }
  }
}

#Preview("No Data") {
  PreviewEnvironment {
    NavigationStack {
      BioAgeFactorDetailsView(viewModel: .preview(.stairClimbSpeed))
    }
  }
}
