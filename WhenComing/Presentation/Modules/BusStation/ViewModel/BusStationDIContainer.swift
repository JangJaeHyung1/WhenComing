//
//  BusStationDIContainer.swift
//  WhenComing
//
//  Created by jh on 12/1/25.
//

import Foundation

final class BusStationDIContainer {

    // MARK: - Dependencies

    private lazy var networkService: NetworkServiceProtocol = {
        NetworkService.shared
    }()

    // MARK: - DataSource
    private lazy var seoulBusRemoteDataSource: SeoulBusRemoteDataSource = {
        DefaultSeoulBusRemoteDataSource(networkService: networkService)
    }()

    private lazy var busCityCodeLocalDataSource: BusCityCodeLocalDataSource = {
        DefaultBusCityCodeLocalDataSource()
    }()

    private lazy var busStationDataSource: BusStationRemoteDataSource = {
        DefaultBusStationRemoteDataSource(networkService: networkService)
    }()

    // MARK: - Repository

    private lazy var busCityCodeRepository: BusCityCodeRepositoryProtocol = {
        DefaultBusCityCodeRepository(localDataSource: busCityCodeLocalDataSource)
    }()

    private lazy var busStationRepository: BusStationRepositoryProtocol = {
        DefaultBusStationRepository(
            remoteDataSource: busStationDataSource,
            seoul: seoulBusRemoteDataSource
        )
    }()


    // MARK: - UseCases

    private func makeLoadSaveCityCodeUseCase() -> LoadSavedCityCodeUseCase {
        DefaultLoadSavedCityCodeUseCase(repository: busCityCodeRepository)
    }

    private func makeGetNearbyStationUseCase() -> GetNearbyStationListUseCase {
        DefaultGetNearbyStationListUseCase(repository: busStationRepository)
    }

    private func makeGetStationThrghBusUseCase() -> GetStationThrghBusListUseCase {
        DefaultGetStationThrghBusListUseCase(repository: busStationRepository)
    }

    private func makeToggleFavoriteBusUseCase() -> ToggleFavoriteBusUseCase {
        DefaultToggleFavoriteBusUseCase(repo: AppDependencies.favoriteBuses)
    }

    private func makeObserveFavoriteBusIdSetUseCase() -> ObserveFavoriteBusIdSetUseCase {
        DefaultObserveFavoriteBusIdSetUseCase(repo: AppDependencies.favoriteBuses)
    }


    // MARK: - ViewModel

    func makeViewModel(isGoToWork: Bool, cityCode: String? = nil) -> BusStationViewModel {
        BusStationViewModel(
            isGoToWork: isGoToWork,
            cityCode: cityCode ?? String(makeLoadSaveCityCodeUseCase().load() ?? 0),
            getNearbyStationListUseCase: makeGetNearbyStationUseCase(),
            searchStationByNameUseCase: DefaultSearchStationByNameUseCase(repository: busStationRepository),
            getStationThrghBusListUseCase: makeGetStationThrghBusUseCase(),
            getBusArrivalInfoUseCase: AppDependencies.stationArrivals,
            toggleFavoriteBusUseCase: makeToggleFavoriteBusUseCase(),
            observeFavoriteBusIdSetUseCase: makeObserveFavoriteBusIdSetUseCase(),
            )
    }

}
