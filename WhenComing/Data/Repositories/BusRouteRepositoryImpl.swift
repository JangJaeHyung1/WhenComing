//
//  BusRouteRepositoryImpl.swift
//  WhenComing
//
//  Created by jh on 9/16/25.
//

final class DefaultBusRouteRepository: BusRouteRepositoryProtocol {
    
    private let remoteDataSource: BusRouteRemoteDataSource
    private let seoul = SeoulBusService()

    init(remoteDataSource: BusRouteRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
    }

    func fetchBusRouteInfo(pageNo: Int, cityCode: String, routeId: String) async throws -> [BusRouteInfoEntity] {
        if cityCode == SeoulBusService.cityCode {
            return try await seoul.stops(routeID: routeId, page: pageNo)
        }
        return try await remoteDataSource.getBusRouteInfoList(pageNo: pageNo, cityCode: cityCode, routeId: routeId).map { $0.toEntity() }
    }
    
    func fetchBusRoute(cityCode: String, routeNo: String) async throws -> [BusRouteEntity] {
        if cityCode == SeoulBusService.cityCode {
            return try await seoul.routes(number: routeNo)
        }
        return try await remoteDataSource.getBusRouteList(cityCode: cityCode, routeNo: routeNo).map { $0.toEntity() }
    }
    
}
