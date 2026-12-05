//
//  BusRouteRepositoryImpl.swift
//  WhenComing
//
//  Created by jh on 9/16/25.
//

final class DefaultBusRouteRepository: BusRouteRepositoryProtocol {
    
    private let remoteDataSource: BusRouteRemoteDataSource
    private let seoul: SeoulBusRemoteDataSource

    init(remoteDataSource: BusRouteRemoteDataSource, seoul: SeoulBusRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
        self.seoul = seoul
    }

    func fetchBusRouteInfo(pageNo: Int, cityCode: String, routeId: String) async throws -> [BusRouteInfoEntity] {
        if cityCode == String(BusCityCodeEntity.seoul.code) {
            return try await seoul.stops(routeID: routeId, page: pageNo).map { $0.toEntity() }
        }
        return try await remoteDataSource.getBusRouteInfoList(pageNo: pageNo, cityCode: cityCode, routeId: routeId).map { $0.toEntity() }
    }
    
    func fetchBusRoute(cityCode: String, routeNo: String) async throws -> [BusRouteEntity] {
        if cityCode == String(BusCityCodeEntity.seoul.code) {
            return try await seoul.routes(number: routeNo).map { $0.toEntity() }
        }
        return try await remoteDataSource.getBusRouteList(cityCode: cityCode, routeNo: routeNo).map { $0.toEntity() }
    }
    
}
