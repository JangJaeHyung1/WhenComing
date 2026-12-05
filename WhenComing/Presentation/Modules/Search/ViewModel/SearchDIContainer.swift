//
//  SearchDIContainer.swift
//  WhenComing
//
//  Created by jh on 8/19/25.
//

import Foundation

final class SearchDIContainer {

    // MARK: - Dependencies

    private lazy var networkService: NetworkServiceProtocol = {
        NetworkService.shared
    }()

    // MARK: - DataSource
    private lazy var seoulBusRemoteDataSource: SeoulBusRemoteDataSource = {
        DefaultSeoulBusRemoteDataSource(networkService: networkService)
    }()

    private lazy var busStationRemoteDataSource: BusStationRemoteDataSource = {
        DefaultBusStationRemoteDataSource(networkService: networkService)
    }()
    private lazy var busCityCodeLocalDataSource: BusCityCodeLocalDataSource = {
        DefaultBusCityCodeLocalDataSource()
    }()
    private lazy var busRouteRemoteDataSource: BusRouteRemoteDataSource = {
        DefaultBusRouteRemoteDataSource(networkService: networkService)
    }()

    // MARK: - Repository

    private lazy var busStationRepository: BusStationRepositoryProtocol = {
        DefaultBusStationRepository(
            remoteDataSource: busStationRemoteDataSource,
            seoul: seoulBusRemoteDataSource
        )
    }()
    private lazy var busCityCodeRepository: BusCityCodeRepositoryProtocol = {
        DefaultBusCityCodeRepository(localDataSource: busCityCodeLocalDataSource)
    }()
    private lazy var busRouteRepository: BusRouteRepositoryProtocol = {
        DefaultBusRouteRepository(
            remoteDataSource: busRouteRemoteDataSource,
            seoul: seoulBusRemoteDataSource
        )
    }()
    
    // MARK: - UseCases
    
    private func makeGetbusStationUseCase() -> SearchStationByNameUseCase {
        DefaultSearchStationByNameUseCase(repository: busStationRepository)
    }
    
    private func makeLoadSaveCityCodeUseCase() -> LoadSavedCityCodeUseCase {
        DefaultLoadSavedCityCodeUseCase(repository: busCityCodeRepository)
    }

    private func makeGetBusRouteUseCase() -> GetBusRouteListUseCase {
        DefaultGetBusRouteListUseCase(repository: busRouteRepository)
    }
    // MARK: - ViewModel
    
    func makeSearchViewModel() -> SearchViewModel {
        SearchViewModel(loadSaveCityCodeUseCase: makeLoadSaveCityCodeUseCase(),
                        searchStationByNameUseCase: makeGetbusStationUseCase(),
                        getRouteUseCase: makeGetBusRouteUseCase()
        )
    }
    
}
