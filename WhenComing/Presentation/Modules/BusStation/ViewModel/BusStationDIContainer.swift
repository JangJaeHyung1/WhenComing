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

    private lazy var busArrivalRemoteDataSource: BusArrivalRemoteDataSource = {
        DefaultBusArrivalRemoteDataSource(networkService: networkService)
    }()

    private lazy var favoriteBusLocalDataSource: FavoriteBusLocalDataSource = {
       DefaultFavoriteBusLocalDataSource()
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

    private lazy var busArrivalRepository: BusArrivalRepositoryProtocol = {
        DefaultBusArrivalRepository(
            remoteDataSource: busArrivalRemoteDataSource,
            seoul: seoulBusRemoteDataSource
        )
    }()


    private lazy var favoriteBusRepository: FavoriteBusRepositoryProtocol = {
        DefaultFavoriteBusRepository(localDataSource: favoriteBusLocalDataSource)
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

    private func makeGetBusArrivalInfoUseCase() -> GetBusArrivalInfoUseCase {
        DefaultGetBusArrivalInfoUseCase(repository: busArrivalRepository)
    }

    private func makeToggleFavoriteBusUseCase() -> ToggleFavoriteBusUseCase {
        DefaultToggleFavoriteBusUseCase(repo: favoriteBusRepository)
    }

    private func makeObserveFavoriteBusIdSetUseCase() -> ObserveFavoriteBusIdSetUseCase {
        DefaultObserveFavoriteBusIdSetUseCase(repo: favoriteBusRepository)
    }


    // MARK: - ViewModel

    func makeViewModel(isGoToWork: Bool) -> BusStationViewModel {
        BusStationViewModel(
            isGoToWork: isGoToWork,
            loadSaveCityCodeUseCase: makeLoadSaveCityCodeUseCase(), getNearbyStationListUseCase: makeGetNearbyStationUseCase(),
            getStationThrghBusListUseCase: makeGetStationThrghBusUseCase(), getBusArrivalInfoUseCase: makeGetBusArrivalInfoUseCase(),
            toggleFavoriteBusUseCase: makeToggleFavoriteBusUseCase(),
            observeFavoriteBusIdSetUseCase: makeObserveFavoriteBusIdSetUseCase(),
            )
    }

}
