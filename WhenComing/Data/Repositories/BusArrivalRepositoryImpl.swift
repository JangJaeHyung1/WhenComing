//
//  DefaultBusArrivalRepository.swift
//  WhenComing
//
//  Created by jh on 2/26/25.
//

import Foundation

final class DefaultBusArrivalRepository: BusArrivalRepositoryProtocol {
    private let remoteDataSource: BusArrivalRemoteDataSource
    private let seoul: SeoulBusRemoteDataSource

    init(remoteDataSource: BusArrivalRemoteDataSource, seoul: SeoulBusRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
        self.seoul = seoul
    }

    func fetchSpecificBusArrival(pageNo: Int, cityCode: String, stationId: String, routeId: String) async throws -> [SpecificBusArrivalEntity] {
        if cityCode == String(BusCityCodeEntity.seoul.code) {
            guard pageNo == 1 else { return [] }
            return try await seoul.arrivals(stationID: stationId, routeID: routeId).map { $0.toEntity() }
        }
        return try await remoteDataSource.getSpecificBusArrival(pageNo: pageNo, cityCode: cityCode, stationId: stationId, routeId: routeId).map { $0.toEntity() }
    }
    
    func fetchArrivalInfoList(cityCode: String, nodeId: String) async throws -> [BusStationArrivalInfoEntity] {
        if cityCode == String(BusCityCodeEntity.seoul.code) {
            return try await seoul.arrivals(at: nodeId).map { $0.toEntity() }
        }
        return try await remoteDataSource.getArrivalInfoList(cityCode: cityCode, nodeId: nodeId).map { $0.toEntity() }
    }
}
