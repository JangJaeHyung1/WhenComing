//
//  MainDIContainer.swift
//  WhenComing
//
//  Created by jh on 5/25/26.
//

import Foundation

final class MainDIContainer {
    // MARK: - UseCases

    private func makeObserveFavoriteBusListUseCase() -> ObserveFavoriteBusListUseCase {
        DefaultObserveFavoriteBusListUseCase(repo: AppDependencies.favoriteBuses)
    }

    private func makeGetSpecificBusArrivalUseCase() -> GetSpecificBusArrivalUseCase {
        DefaultSpecificBusArrivalUseCase(repository: AppDependencies.busArrivalRepository)
    }

    private func makeToggleFavoriteBusUseCase() -> ToggleFavoriteBusUseCase {
        DefaultToggleFavoriteBusUseCase(repo: AppDependencies.favoriteBuses)
    }

    // MARK: - ViewModel

    func makeViewModel() -> MainViewModel {
        MainViewModel(
            observeFavoriteBusListUseCase: makeObserveFavoriteBusListUseCase(),
            getBusArrivalInfoUseCase: AppDependencies.stationArrivals,
            getSpecificBusArrivalUseCase: makeGetSpecificBusArrivalUseCase(),
            toggleFavoriteBusUseCase: makeToggleFavoriteBusUseCase()
        )
    }
}
