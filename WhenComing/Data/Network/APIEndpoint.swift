//
//  APIEndpoint.swift
//  WhenComing
//
//  Created by jh on 2/26/25.
//

import Foundation

enum APIEndpoint {
    
    var pageSize: Int {
        return 20
    }
    
    // 버스 정류소 정보
    case getCityCodeList                    // 서비스 가능 지역 검색
    case getStationList(pageNo: Int, cityCode: String, stationName: String)  // 정류소번호 목록조회: 정류장 이름 검색 결과 가져오기
    case getAroundStationList(pageNo: Int, lat: Double, lng: Double) // 좌표기반근접정류소 목록조회: 주변 정류장 뭐뭐 있는지
    case getSttnThrghRouteList(cityCode: String, nodeId: String) // 정류소별경유노선 목록조회: 무슨무슨 버스 오는지
    
    // 버스 도착 정보
    case getArrivalInfoList(cityCode: String, nodeId: String) // 정류소별 전체 도착 정보: 정류장을 즐겨찾기 할 경우 해당 정류장에 오는 버스들 시간 띄워줌
    case getSpecificBusArrival(pageNo: Int, cityCode: String, stationId: String, routeId: String) // 특정 노선 도착 정보
    
    // 버스 노선 정보
    case getBusRouteInfoList(pageNo: Int, cityCode: String, routeId: String) // 노선별경유정류소목록 조회: 해당 버스의 경유 노선으로 어디어디 가는지
    case getBusRouteList(cityCode: String, routeNo: String)
    
    case seoul(SeoulEndpoint)

    enum SeoulEndpoint {
        case stationList(name: String)
        case routesAtStation(arsID: String)
        case stationArrivals(arsID: String)
        case routeArrivals(routeID: String)
        case routeList(number: String)
        case routeStops(routeID: String)
    }

    var provider: APIProvider {
        if case .seoul = self { return .seoul }
        return .national
    }

    var serviceType: ServiceType {
        switch self {
        case .getCityCodeList, .getStationList, .getAroundStationList, .getSttnThrghRouteList,
             .seoul(.stationList), .seoul(.routesAtStation):
            return .busStationInfo
        case .getArrivalInfoList, .getSpecificBusArrival,
             .seoul(.stationArrivals), .seoul(.routeArrivals):
            return .busArrivalInfo
        case .getBusRouteInfoList, .getBusRouteList,
             .seoul(.routeList), .seoul(.routeStops):
            return .busRouteInfo
        }
    }


    var baseURL: String {
        NetworkConfig.baseURL(for: serviceType, provider: provider)
    }
    
    var path: String {
        switch self {
        case .getCityCodeList:
            return "/getCtyCodeList"
        case .getStationList:
            return "/getSttnNoList"
        case .getAroundStationList:
            return "/getCrdntPrxmtSttnList"
        case .getSttnThrghRouteList:
            return "/getSttnThrghRouteList"
            
        case .getArrivalInfoList:
            return "/getSttnAcctoArvlPrearngeInfoList"
        case .getSpecificBusArrival:
            return "/getSttnAcctoSpcifyRouteBusArvlPrearngeInfoList"
            
        case .getBusRouteInfoList:
            return "/getRouteAcctoThrghSttnList"
        case .getBusRouteList:
            return "/getRouteNoList"
        case .seoul(.stationList):
            return "/stationinfo/getStationByName"
        case .seoul(.routeList):
            return "/busRouteInfo/getBusRouteList"
        case .seoul(.routeStops):
            return "/busRouteInfo/getStaionByRoute"
        case .seoul(.routesAtStation):
            return "/stationinfo/getRouteByStation"
        case .seoul(.stationArrivals):
            return "/stationinfo/getStationByUid"
        case .seoul(.routeArrivals):
            return "/arrive/getArrInfoByRouteAll"
        }
        
    }

    var method: String {
        return "GET"
    }

    var headers: [String: String] {
        ["Content-Type": "application/json"]
    }
    
    func makeURLRequest() throws -> URLRequest {
        guard var components = URLComponents(string: baseURL + path) else {
            throw APIError.urlError
        }

        let formatParameter = provider == .seoul ? "resultType" : "_type"
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "serviceKey", value: try NetworkConfig.serviceKey(for: provider)),
            URLQueryItem(name: formatParameter, value: "json")
        ]
        switch self {
        case .getCityCodeList:
            break
        case .getStationList(pageNo: let pageNo,cityCode: let cityCode, stationName: let stationName):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(pageNo)"),
                URLQueryItem(name: "numOfRows", value: "\(pageSize)"),
                URLQueryItem(name: "cityCode", value: cityCode),
                URLQueryItem(name: "nodeNm", value: stationName),
            ]
        case .getAroundStationList(pageNo: let pageNo, lat: let lat, lng: let lng):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(pageNo)"),
                URLQueryItem(name: "numOfRows", value: "\(pageSize)"),
                URLQueryItem(name: "gpsLati", value: "\(lat)"),
                URLQueryItem(name: "gpsLong", value: "\(lng)"),
            ]
        case .getSttnThrghRouteList(cityCode: let cityCode, nodeId: let nodeId):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(1)"),
                URLQueryItem(name: "numOfRows", value: "\(60)"),
                URLQueryItem(name: "cityCode", value: cityCode),
                URLQueryItem(name: "nodeid", value: "\(nodeId)"),
            ]
        case .getArrivalInfoList(cityCode: let cityCode, nodeId: let nodeId):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(1)"),
                URLQueryItem(name: "numOfRows", value: "\(60)"),
                URLQueryItem(name: "cityCode", value: "\(cityCode)"),
                URLQueryItem(name: "nodeId", value: "\(nodeId)"),
            ]
        case .getSpecificBusArrival(pageNo: let pageNo, cityCode: let cityCode, stationId: let stationId, routeId: let routeId):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(pageNo)"),
                URLQueryItem(name: "numOfRows", value: "\(pageSize)"),
                URLQueryItem(name: "cityCode", value: cityCode),
                URLQueryItem(name: "nodeId", value: "\(stationId)"),
                URLQueryItem(name: "routeId", value: "\(routeId)"),
            ]
        case .getBusRouteInfoList(pageNo: let pageNo, cityCode: let cityCode, routeId: let routeId):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(pageNo)"),
                URLQueryItem(name: "numOfRows", value: "\(pageSize)"),
                URLQueryItem(name: "cityCode", value: cityCode),
                URLQueryItem(name: "routeId", value: routeId),
            ]
        case .getBusRouteList(cityCode: let cityCode, routeNo: let routeNo):
            queryItems += [
                URLQueryItem(name: "pageNo", value: "\(1)"),
                URLQueryItem(name: "numOfRows", value: "\(pageSize)"),
                URLQueryItem(name: "cityCode", value: cityCode),
                URLQueryItem(name: "routeNo", value: routeNo),
            ]
        case .seoul(.stationList(let name)):
            queryItems.append(URLQueryItem(name: "stSrch", value: name))
        case .seoul(.routeList(let number)):
            queryItems.append(URLQueryItem(name: "strSrch", value: number))
        case .seoul(.routeStops(let routeID)), .seoul(.routeArrivals(let routeID)):
            queryItems.append(URLQueryItem(name: "busRouteId", value: routeID))
        case .seoul(.routesAtStation(let arsID)), .seoul(.stationArrivals(let arsID)):
            queryItems.append(URLQueryItem(name: "arsId", value: arsID))
        }

        components.queryItems = queryItems
        components.percentEncodedQuery = components.percentEncodedQuery?
                    .replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw APIError.urlError }
        
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.allHTTPHeaderFields = headers
        return request
        
    }
}
