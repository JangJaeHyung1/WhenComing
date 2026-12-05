//
//  DefaultBusArrivalRepository.swift
//  WhenComing
//
//  Created by jh on 2/26/25.
//

import Foundation

final class DefaultBusArrivalRepository: BusArrivalRepositoryProtocol {
    private let remoteDataSource: BusArrivalRemoteDataSource
    private let seoul = SeoulBusService()

    init(remoteDataSource: BusArrivalRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
    }

    func fetchSpecificBusArrival(pageNo: Int, cityCode: String, stationId: String, routeId: String) async throws -> [SpecificBusArrivalEntity] {
        if cityCode == SeoulBusService.cityCode {
            guard pageNo == 1 else { return [] }
            return try await seoul.arrivals(stationID: stationId, routeID: routeId)
        }
        return try await remoteDataSource.getSpecificBusArrival(pageNo: pageNo, cityCode: cityCode, stationId: stationId, routeId: routeId).map { $0.toEntity() }
    }
    
    func fetchArrivalInfoList(cityCode: String, nodeId: String) async throws -> [BusStationArrivalInfoEntity] {
        if cityCode == SeoulBusService.cityCode {
            return try await seoul.arrivals(at: nodeId)
        }
        return try await remoteDataSource.getArrivalInfoList(cityCode: cityCode, nodeId: nodeId).map { $0.toEntity() }
    }
}
