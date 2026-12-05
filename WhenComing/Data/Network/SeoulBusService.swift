import Foundation

struct SeoulBusService {
    static let cityCode = String(BusCityCodeEntity.seoul.code)
    private static let pageSize = 20

    func stations(named name: String, page: Int) async throws -> [BusStationEntity] {
        let rows = try await request("stationinfo/getStationByName", parameter: "stSrch", value: name)
        let stations = rows.compactMap { row -> BusStationEntity? in
            guard let id = row["stId"], let name = row["stNm"],
                  let latitude = row.double("gpsY") ?? row.double("tmY"),
                  let longitude = row.double("gpsX") ?? row.double("tmX"),
                  (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
            return BusStationEntity(id: id, name: name, latitude: latitude, longitude: longitude,
                                    stationNumber: row["arsId"])
        }
        return Self.page(stations, number: page)
    }

    func routes(number: String) async throws -> [BusRouteEntity] {
        let rows = try await request("busRouteInfo/getBusRouteList", parameter: "strSrch", value: number)
        return rows.compactMap { row in
            guard let id = row["busRouteId"], let name = row["busRouteNm"] else { return nil }
            return BusRouteEntity(routeId: id, routeNo: name, routeType: Self.routeType(row["routeType"]),
                                  startNodeName: row["stStationNm"] ?? "", endNodeName: row["edStationNm"] ?? "",
                                  startVehicleTime: row["firstBusTm"] ?? "", endVehicleTime: row["lastBusTm"] ?? "")
        }
    }

    func stops(routeID: String, page: Int) async throws -> [BusRouteInfoEntity] {
        // Seoul returns the whole route in one response.
        guard page == 1 else { return [] }
        let rows = try await request("busRouteInfo/getStaionByRoute", parameter: "busRouteId", value: routeID)
        let turn = rows.first { $0["transYn"] == "Y" }?.int("seq")
        return rows.compactMap { row in
            guard let id = row["station"], let name = row["stationNm"], let order = row.int("seq"),
                  let latitude = row.double("gpsY"), let longitude = row.double("gpsX") else { return nil }
            let arsID = row["arsId"] ?? row["stationNo"]
            return BusRouteInfoEntity(lat: latitude, lng: longitude, nodeId: id, nodeNm: name,
                                      nodeNo: Int(arsID ?? "") ?? 0, nodeOrd: order, routeId: routeID,
                                      upDownCd: turn.map { order > $0 ? 1 : 0 } ?? 0, stationNumber: arsID)
        }
    }

    func routes(at arsID: String) async throws -> [StationThrghBusEntity] {
        guard Self.hasARSNumber(arsID) else { return [] }
        let rows = try await request("stationinfo/getRouteByStation", parameter: "arsId", value: arsID)
        return rows.compactMap { row in
            guard let id = row["busRouteId"], let name = row["busRouteNm"] else { return nil }
            return StationThrghBusEntity(routeId: id, routeNo: name,
                                        routeType: Self.routeType(row["busRouteType"]),
                                        startNodeName: row["stBegin"] ?? "", endNodeName: row["stEnd"] ?? "")
        }
    }

    func arrivals(at arsID: String) async throws -> [BusStationArrivalInfoEntity] {
        guard Self.hasARSNumber(arsID) else { return [] }
        let rows = try await request("stationinfo/getStationByUid", parameter: "arsId", value: arsID)
        var arrivals: [String: BusStationArrivalInfoEntity] = [:]
        for row in rows {
            guard let routeID = row["busRouteId"], let arrival = row.nextArrival,
                  arrivals[routeID].map({ arrival.seconds < $0.remainSeconds }) ?? true else { continue }
            arrivals[routeID] = BusStationArrivalInfoEntity(
                routeId: routeID, routeNo: row["rtNm"] ?? "", routeType: Self.routeType(row["routeType"]),
                vehicleType: arrival.isLowFloor ? "저상버스" : "일반버스",
                stationId: row["stId"] ?? "", stationName: row["stNm"] ?? "",
                remainStationCount: arrival.stops, remainSeconds: arrival.seconds
            )
        }
        return Array(arrivals.values)
    }

    func arrivals(stationID: String, routeID: String) async throws -> [SpecificBusArrivalEntity] {
        // The route-wide endpoint can match a saved favorite by stId and busRouteId.
        let rows = try await request("arrive/getArrInfoByRouteAll", parameter: "busRouteId", value: routeID)
        return rows.compactMap { row in
            guard row["stId"] == stationID, let arrival = row.nextArrival else { return nil }
            return SpecificBusArrivalEntity(
                nodeId: stationID, nodeName: row["stNm"] ?? "", routeId: routeID,
                routeNo: row["busRouteAbrv"] ?? row["rtNm"] ?? "",
                arrivalTime: arrival.seconds, arrivalAtStationCount: arrival.stops
            )
        }
    }

    private func request(_ path: String, parameter: String, value: String) async throws -> [SeoulBusRow] {
        guard let configuredKey = Bundle.main.object(forInfoDictionaryKey: "API_KEY") as? String,
              !configuredKey.isEmpty, let key = configuredKey.removingPercentEncoding else {
            throw APIError.requestFailed("버스 API 인증키가 설정되지 않았습니다.")
        }
        var components = URLComponents()
        components.scheme = "http"
        components.host = "ws.bus.go.kr"
        components.path = "/api/rest/" + path
        components.queryItems = [
            URLQueryItem(name: "serviceKey", value: key),
            URLQueryItem(name: "resultType", value: "json"),
            URLQueryItem(name: parameter, value: value)
        ]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw APIError.urlError }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw APIError.serverError(response.statusCode)
        }
        let result = try JSONDecoder().decode(SeoulBusResponse.self, from: data)
        switch result.msgHeader["headerCd"] {
        case "0": return result.msgBody?.rows ?? []
        case "4": return []
        default: throw APIError.requestFailed(result.msgHeader["headerMsg"] ?? "서울시 버스 조회에 실패했습니다.")
        }
    }

    private static func page<T>(_ items: [T], number: Int) -> [T] {
        Array(items.dropFirst(max(0, number - 1) * pageSize).prefix(pageSize))
    }

    private static func hasARSNumber(_ number: String) -> Bool {
        number.count == 5 && (Int(number) ?? 0) > 0
    }

    private static func routeType(_ code: String?) -> String {
        switch code {
        case "1": return "공항버스"
        case "2": return "마을버스"
        case "3": return "간선버스"
        case "4": return "지선버스"
        case "5": return "순환버스"
        case "6": return "광역버스"
        case "7": return "인천버스"
        case "8": return "경기버스"
        default: return "버스"
        }
    }
}

private struct SeoulBusResponse: Decodable {
    let msgHeader: SeoulBusRow
    let msgBody: Body?

    struct Body: Decodable {
        let rows: [SeoulBusRow]

        enum CodingKeys: String, CodingKey { case itemList }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let items = try? container.decode([SeoulBusRow].self, forKey: .itemList) {
                rows = items
            } else {
                rows = try container.decodeIfPresent(SeoulBusRow.self, forKey: .itemList).map { [$0] } ?? []
            }
        }
    }
}

private struct SeoulBusRow: Decodable {
    private let values: [String: String]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Field.self)
        var values: [String: String] = [:]
        for key in container.allKeys {
            if let value = try? container.decode(String.self, forKey: key), !value.isEmpty {
                values[key.stringValue] = value
            } else if let value = try? container.decode(Double.self, forKey: key) {
                values[key.stringValue] = (Int(exactly: value).map { String($0) }) ?? String(value)
            }
        }
        self.values = values
    }

    subscript(key: String) -> String? { values[key] }
    func int(_ key: String) -> Int? { self[key].flatMap { Int($0) } }
    func double(_ key: String) -> Double? { self[key].flatMap { Double($0) } }

    var nextArrival: (seconds: Int, stops: Int, isLowFloor: Bool)? {
        let arrivals = (1...2).compactMap { index -> (seconds: Int, stops: Int, isLowFloor: Bool)? in
            let message = self["arrmsg\(index)"] ?? ""
            let time = int("traTime\(index)") ?? 0
            let isArriving = self["isArrive\(index)"] == "1" || message.contains("곧 도착")
            guard time > 0 || isArriving else { return nil }

            let remainingStops: Int
            if let order = int("staOrd"), let section = int("sectOrd\(index)"), section > 0 {
                remainingStops = max(0, order - section)
            } else {
                let stopCount = message.split(separator: "[", maxSplits: 1).dropFirst().first?
                    .prefix(while: { $0.isNumber })
                remainingStops = stopCount.flatMap { Int($0) } ?? 0
            }
            return (isArriving ? 0 : time, remainingStops, self["busType\(index)"] == "1")
        }
        return arrivals.min { $0.seconds < $1.seconds }
    }

    private struct Field: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(intValue: Int) { return nil }
        init(stringValue: String) { self.stringValue = stringValue }
    }
}
