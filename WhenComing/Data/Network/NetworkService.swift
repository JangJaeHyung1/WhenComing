//
//  NetworkService.swift
//  WhenComing
//
//  Created by jh on 2/26/25.
//

import Foundation

protocol NetworkServiceProtocol {
    func request<T: Decodable>(_ endpoint: APIEndpoint, type: T.Type) async throws -> T
}

final class NetworkService: NetworkServiceProtocol {
    static let shared = NetworkService()
    
    private init() {}
    
    func request<T: Decodable>(_ endpoint: APIEndpoint, type: T.Type) async throws -> T {
        let request = try endpoint.makeURLRequest()
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        try NetworkConfig.validateStatusCode(httpResponse.statusCode, for: endpoint.provider)
        
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.failToDecode(error.localizedDescription)
        }
    }
}
