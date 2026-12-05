//
//  NetworkConfig.swift
//  WhenComing
//
//  Created by jh on 2/26/25.
//

import Foundation

enum ServiceType {
    case busStationInfo
    case busArrivalInfo
    case busRouteInfo
}

enum APIProvider {
    case national
    case seoul
}

struct NetworkConfig {
    static func serviceKey(for provider: APIProvider) throws -> String? {
        guard provider == .seoul else {
            let key = Bundle.main.object(forInfoDictionaryKey: "API_KEY") as? String
            return (key ?? "api key not found").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
        }

        let configuredKeys = ["SEOUL_BUS_API_KEY", "API_KEY"].compactMap {
            (Bundle.main.object(forInfoDictionaryKey: $0) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let configuredKey = configuredKeys.first(where: { !$0.isEmpty }),
              let key = configuredKey.removingPercentEncoding else {
            throw APIError.requestFailed("서울 버스 API 인증키를 확인해 주세요.")
        }
        return key
    }

    static func validateStatusCode(_ statusCode: Int, for provider: APIProvider) throws {
        if provider == .seoul {
            if statusCode == 401 || statusCode == 403 {
                throw APIError.requestFailed("서울 버스 API 인증에 실패했습니다. 인증키와 서비스 이용 권한을 확인해 주세요.")
            }
            guard (200..<300).contains(statusCode) else { throw APIError.serverError(statusCode) }
        } else {
            guard statusCode == 200 else { throw APIError.serverError(statusCode) }
        }
    }

    static func baseURL(for service: ServiceType, provider: APIProvider) -> String {
        if provider == .seoul {
            return APIPath.seoulBus
        }

        switch service {
        case .busStationInfo:
            return APIPath.busSttnInfoInqireService
        case .busArrivalInfo:
            return APIPath.busArvlInfoInqireService
        case .busRouteInfo:
            return APIPath.busRouteInfoInqireService
        }
    }
}
