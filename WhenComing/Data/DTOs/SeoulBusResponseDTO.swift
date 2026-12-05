import Foundation

struct SeoulBusResponseDTO: Decodable {
    private let msgHeader: SeoulBusRowDTO
    private let msgBody: Body?

    var statusCode: String? { msgHeader["headerCd"] }
    var message: String? { msgHeader["headerMsg"] }
    var rows: [SeoulBusRowDTO] { msgBody?.rows ?? [] }

    private struct Body: Decodable {
        let rows: [SeoulBusRowDTO]

        enum CodingKeys: String, CodingKey { case itemList }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let items = try? container.decode([SeoulBusRowDTO].self, forKey: .itemList) {
                rows = items
            } else {
                rows = try container.decodeIfPresent(SeoulBusRowDTO.self, forKey: .itemList).map { [$0] } ?? []
            }
        }
    }
}

struct SeoulBusRowDTO: Decodable {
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

    fileprivate subscript(key: String) -> String? { values[key] }
    private func int(_ key: String) -> Int? { self[key].flatMap { Int($0) } }
    private func double(_ key: String) -> Double? { self[key].flatMap { Double($0) } }

    private var nextArrival: (seconds: Int, stops: Int, isLowFloor: Bool)? {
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

    var isTurnaround: Bool { self["transYn"] == "Y" }
    var stopOrder: Int? { int("seq") }

    func toStationDTO() -> BusStationDTO? {
        guard let id = self["stId"], let name = self["stNm"],
              let latitude = double("gpsY") ?? double("tmY"),
              let longitude = double("gpsX") ?? double("tmX"),
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }

        return BusStationDTO(
            gpslati: latitude, gpslong: longitude, nodeid: id, nodenm: name, nodeno: self["arsId"]
        )
    }

    func toRouteDTO() -> BusRouteDTO? {
        guard let id = self["busRouteId"], let number = self["busRouteNm"] else { return nil }

        return BusRouteDTO(
            routeId: id, routeNo: number, routeType: routeType(for: "routeType"),
            startNodeName: self["stStationNm"] ?? "", endNodeName: self["edStationNm"] ?? "",
            startVehicleTime: self["firstBusTm"] ?? "", endVehicleTime: self["lastBusTm"] ?? ""
        )
    }

    func toRouteStopDTO(routeID: String, turnaroundOrder: Int?) -> BusRouteInfoDTO? {
        guard let id = self["station"], let name = self["stationNm"], let order = stopOrder,
              let latitude = double("gpsY"), let longitude = double("gpsX") else { return nil }
        let arsID = self["arsId"] ?? self["stationNo"]

        return BusRouteInfoDTO(
            gpsLati: latitude, gpsLong: longitude, nodeId: id, nodeNm: name,
            nodeNo: Int(arsID ?? "") ?? 0, nodeOrd: order, routeId: routeID,
            upDownCd: turnaroundOrder.map { order > $0 ? 1 : 0 } ?? 0, stationNumber: arsID
        )
    }

    func toStationRouteDTO() -> StationThrghBusDTO? {
        guard let id = self["busRouteId"], let number = self["busRouteNm"] else { return nil }

        return StationThrghBusDTO(
            endNodeName: self["stEnd"] ?? "", routeId: id, routeNo: number,
            routeType: routeType(for: "busRouteType"), startNodeName: self["stBegin"] ?? ""
        )
    }

    func toStationArrivalDTO() -> BusStationArrivalInfoDTO? {
        guard let routeID = self["busRouteId"], let arrival = nextArrival else { return nil }

        return BusStationArrivalInfoDTO(
            arrPrevStationCount: arrival.stops, arrTime: arrival.seconds,
            nodeId: self["stId"] ?? "", nodeName: self["stNm"] ?? "",
            routeId: routeID, routeNo: self["rtNm"] ?? "", routeType: routeType(for: "routeType"),
            vehicleType: arrival.isLowFloor ? "저상버스" : "일반버스"
        )
    }

    func toSpecificArrivalDTO(stationID: String, routeID: String) -> SpecificBusArrivalDTO? {
        guard self["stId"] == stationID, let arrival = nextArrival else { return nil }

        return SpecificBusArrivalDTO(
            arrPrevStationCnt: arrival.stops, arrTime: arrival.seconds,
            nodeId: stationID, nodeNm: self["stNm"] ?? "", routeId: routeID,
            routeNo: self["busRouteAbrv"] ?? self["rtNm"] ?? "", routeTp: routeType(for: "routeType"),
            vehicleTp: arrival.isLowFloor ? "저상버스" : "일반버스"
        )
    }

    private func routeType(for key: String) -> String {
        switch self[key] {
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

    private struct Field: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(intValue: Int) { return nil }
        init(stringValue: String) { self.stringValue = stringValue }
    }
}
