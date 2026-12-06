//
//  GetBusArrivalInfoUseCase.swift
//  WhenComing
//
//  Created by jh on 12/7/25.
//

import Foundation

struct BusArrivalEstimate: Sendable {
    let seconds: Int
    let remainingStops: Int
}

struct BusStationArrivalSnapshot: Sendable {
    let receivedAt: Date
    let byRoute: [String: BusArrivalEstimate]

    func arrival(for routeId: String, at now: Date) -> BusArrivalEstimate? {
        guard let arrival = byRoute[routeId] else { return nil }
        let elapsed = Int(max(0, now.timeIntervalSince(receivedAt)))
        return BusArrivalEstimate(
            seconds: max(0, arrival.seconds - elapsed),
            remainingStops: arrival.remainingStops
        )
    }
}

protocol GetBusArrivalInfoUseCase {
    func execute(cityCode: String, nodeId: String, forceRefresh: Bool) async throws -> BusStationArrivalSnapshot
}

actor DefaultGetBusArrivalInfoUseCase: GetBusArrivalInfoUseCase {
    private struct StationKey: Hashable {
        let cityCode: String
        let nodeId: String
    }

    private let repository: BusArrivalRepositoryProtocol
    private let maxSnapshotAge: TimeInterval = 60
    private var snapshots: [StationKey: BusStationArrivalSnapshot] = [:]
    private var inFlight: [StationKey: Task<BusStationArrivalSnapshot, Error>] = [:]

    init(repository: BusArrivalRepositoryProtocol) {
        self.repository = repository
    }

    func execute(cityCode: String, nodeId: String, forceRefresh: Bool) async throws -> BusStationArrivalSnapshot {
        let key = StationKey(cityCode: cityCode, nodeId: nodeId)
        if let request = inFlight[key] { return try await request.value }
        if !forceRefresh, let snapshot = snapshots[key],
           Date().timeIntervalSince(snapshot.receivedAt) < maxSnapshotAge {
            return snapshot
        }

        let request = Task {
            defer { inFlight[key] = nil }
            let arrivals = try await repository.fetchArrivalInfoList(cityCode: cityCode, nodeId: nodeId)
            let receivedAt = Date()
            let byRoute = Dictionary(arrivals.map { arrival in
                (arrival.routeId, BusArrivalEstimate(seconds: arrival.remainSeconds, remainingStops: arrival.remainStationCount))
            }, uniquingKeysWith: { first, second in
                first.seconds <= second.seconds ? first : second
            })
            let snapshot = BusStationArrivalSnapshot(receivedAt: receivedAt, byRoute: byRoute)
            snapshots = snapshots.filter { receivedAt.timeIntervalSince($0.value.receivedAt) < maxSnapshotAge }
            snapshots[key] = snapshot
            return snapshot
        }

        inFlight[key] = request
        return try await request.value
    }
}
