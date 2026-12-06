//
//  BusRouteDIContainer.swift
//  WhenComing
//

import Foundation

final class BusRouteDIContainer {
    private lazy var networkService: NetworkServiceProtocol = {
        NetworkService.shared
    }()

    private lazy var busRouteRemoteDataSource: BusRouteRemoteDataSource = {
        DefaultBusRouteRemoteDataSource(networkService: networkService)
    }()

    private lazy var busCityCodeLocalDataSource: BusCityCodeLocalDataSource = {
        DefaultBusCityCodeLocalDataSource()
    }()

    private lazy var busRouteRepository: BusRouteRepositoryProtocol = {
        DefaultBusRouteRepository(
            remoteDataSource: busRouteRemoteDataSource,
            seoul: DefaultSeoulBusRemoteDataSource(networkService: networkService)
        )
    }()

    private lazy var busCityCodeRepository: BusCityCodeRepositoryProtocol = {
        DefaultBusCityCodeRepository(localDataSource: busCityCodeLocalDataSource)
    }()

    private func makeGetBusRouteInfoListUseCase() -> GetBusRouteInfoListUseCase {
        DefaultGetBusRouteInfoListUseCase(repository: busRouteRepository)
    }

    private func makeLoadSavedCityCodeUseCase() -> LoadSavedCityCodeUseCase {
        DefaultLoadSavedCityCodeUseCase(repository: busCityCodeRepository)
    }

    func makeViewController(
        route: BusRouteEntity,
        isGoToWork: Bool
    ) -> BusRouteViewController {
        makeViewController(
            route: route,
            isGoToWork: isGoToWork,
            cityCode: String(makeLoadSavedCityCodeUseCase().load() ?? 0)
        )
    }

    func makeViewController(favorite: FavoriteBusEntity) -> BusRouteViewController {
        let route = BusRouteEntity(
            routeId: favorite.routeId,
            routeNo: favorite.routeNo,
            routeType: favorite.routeType,
            startNodeName: "",
            endNodeName: "",
            startVehicleTime: "",
            endVehicleTime: ""
        )
        return makeViewController(
            route: route,
            isGoToWork: favorite.isGoToWork,
            cityCode: favorite.cityCode,
            getBusRouteListUseCase: DefaultGetBusRouteListUseCase(repository: busRouteRepository)
        )
    }

    private func makeViewController(
        route: BusRouteEntity,
        isGoToWork: Bool,
        cityCode: String,
        getBusRouteListUseCase: GetBusRouteListUseCase? = nil
    ) -> BusRouteViewController {
        let viewModel = BusRouteViewModel(
            route: route,
            cityCode: cityCode,
            getBusRouteInfoListUseCase: makeGetBusRouteInfoListUseCase(),
            getBusRouteListUseCase: getBusRouteListUseCase
        )
        return BusRouteViewController(
            route: route,
            isGoToWork: isGoToWork,
            cityCode: cityCode,
            viewModel: viewModel
        )
    }
}
