//
//  BusAPIService.swift
//  WhenComing
//
//  Created by jh on 3/18/25.
//

import Foundation

protocol BusArrivalRemoteDataSource {
    func getSpecificBusArrival(pageNo: Int, cityCode: String, stationId: String, routeId: String) async throws -> [SpecificBusArrivalDTO]
    func getArrivalInfoList(cityCode: String, nodeId: String) async throws -> [BusStationArrivalInfoDTO]
}

final class DefaultBusArrivalRemoteDataSource: BusArrivalRemoteDataSource {
    private let networkService: NetworkServiceProtocol

    init(networkService: NetworkServiceProtocol) {
        self.networkService = networkService
    }
    
    func getSpecificBusArrival(pageNo: Int, cityCode: String, stationId: String, routeId: String) async throws -> [SpecificBusArrivalDTO] {
        try await networkService.request(.getSpecificBusArrival(pageNo: pageNo, cityCode: cityCode, stationId: stationId, routeId: routeId), type: SpecificBusArrivalResponseDTO.self).response.body.items.item
    }
    
    func getArrivalInfoList(cityCode: String, nodeId: String) async throws -> [BusStationArrivalInfoDTO] {
        var arrivals: [BusStationArrivalInfoDTO] = []
        var pageNo = 1

        while true {
            let response = try await networkService.request(
                .getArrivalInfoList(pageNo: pageNo, cityCode: cityCode, nodeId: nodeId),
                type: BusStationArrivalInfoListResponseDTO.self
            ).response
            guard response.header.resultCode == "00" else {
                throw APIError.requestFailed(response.header.resultMsg)
            }
            let page = response.body
            arrivals.append(contentsOf: page.items)

            guard !page.items.isEmpty, page.numOfRows > 0,
                  pageNo * page.numOfRows < page.totalCount else { return arrivals }
            pageNo += 1
        }
    }
}
