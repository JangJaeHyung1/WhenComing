protocol SeoulBusRemoteDataSource {
    func stations(named name: String, page: Int) async throws -> [BusStationDTO]
    func routes(number: String) async throws -> [BusRouteDTO]
    func stops(routeID: String, page: Int) async throws -> [BusRouteInfoDTO]
    func routes(at arsID: String) async throws -> [StationThrghBusDTO]
    func arrivals(at arsID: String) async throws -> [BusStationArrivalInfoDTO]
    func arrivals(stationID: String, routeID: String) async throws -> [SpecificBusArrivalDTO]
}

final class DefaultSeoulBusRemoteDataSource: SeoulBusRemoteDataSource {
    private let networkService: NetworkServiceProtocol
    private static let pageSize = 20

    init(networkService: NetworkServiceProtocol) {
        self.networkService = networkService
    }

    func stations(named name: String, page: Int) async throws -> [BusStationDTO] {
        let rows = try await request(.stationList(name: name))
        let stations = rows.compactMap { $0.toStationDTO() }
        let offset = max(0, page - 1) * Self.pageSize
        return Array(stations.dropFirst(offset).prefix(Self.pageSize))
    }

    func routes(number: String) async throws -> [BusRouteDTO] {
        let rows = try await request(.routeList(number: number))
        return rows.compactMap { $0.toRouteDTO() }
    }

    func stops(routeID: String, page: Int) async throws -> [BusRouteInfoDTO] {
        // Seoul returns the whole route in one response.
        guard page == 1 else { return [] }
        let rows = try await request(.routeStops(routeID: routeID))
        let turnaround = rows.first(where: { $0.isTurnaround })?.stopOrder
        return rows.compactMap { $0.toRouteStopDTO(routeID: routeID, turnaroundOrder: turnaround) }
    }

    func routes(at arsID: String) async throws -> [StationThrghBusDTO] {
        guard Self.hasARSNumber(arsID) else {
            throw APIError.requestFailed("이 정류장의 ARS 번호를 확인할 수 없습니다.")
        }
        let rows = try await request(.routesAtStation(arsID: arsID))
        return rows.compactMap { $0.toStationRouteDTO() }
    }

    func arrivals(at arsID: String) async throws -> [BusStationArrivalInfoDTO] {
        guard Self.hasARSNumber(arsID) else { return [] }
        let rows = try await request(.stationArrivals(arsID: arsID))
        var arrivals: [String: BusStationArrivalInfoDTO] = [:]
        for row in rows {
            guard let arrival = row.toStationArrivalDTO(),
                  arrivals[arrival.routeId].map({ arrival.arrTime < $0.arrTime }) ?? true else { continue }
            arrivals[arrival.routeId] = arrival
        }
        return Array(arrivals.values)
    }

    func arrivals(stationID: String, routeID: String) async throws -> [SpecificBusArrivalDTO] {
        // The route-wide endpoint can match a saved favorite by stId and busRouteId.
        let rows = try await request(.routeArrivals(routeID: routeID))
        return rows.compactMap { $0.toSpecificArrivalDTO(stationID: stationID, routeID: routeID) }
    }

    private func request(_ endpoint: APIEndpoint.SeoulEndpoint) async throws -> [SeoulBusRowDTO] {
        let result = try await networkService.request(.seoul(endpoint), type: SeoulBusResponseDTO.self)
        switch result.statusCode {
        case "0": return result.rows
        case "4": return []
        default: throw APIError.requestFailed(result.message ?? "서울시 버스 조회에 실패했습니다.")
        }
    }

    private static func hasARSNumber(_ number: String) -> Bool {
        number.count == 5 && (Int(number) ?? 0) > 0
    }
}
