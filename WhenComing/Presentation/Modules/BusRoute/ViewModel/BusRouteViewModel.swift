//
//  BusRouteViewModel.swift
//  WhenComing
//

import Foundation
import RxSwift
import RxCocoa

final class BusRouteViewModel {
    struct Output {
        let stations: Driver<[BusRouteInfoEntity]>
        let route: Driver<BusRouteEntity>
        let isLoading: Driver<Bool>
        let error: Signal<Error>
    }

    let output: Output

    private let stationsRelay = BehaviorRelay<[BusRouteInfoEntity]>(value: [])
    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorRelay = PublishRelay<Error>()

    private let route: BusRouteEntity
    private let routeRelay: BehaviorRelay<BusRouteEntity>
    private let cityCode: String
    private let getBusRouteInfoListUseCase: GetBusRouteInfoListUseCase
    private let getBusRouteListUseCase: GetBusRouteListUseCase?
    private var fetchTask: Task<Void, Never>?
    private var summaryTask: Task<Void, Never>?
    private let pageSize = 20

    init(
        route: BusRouteEntity,
        cityCode: String,
        getBusRouteInfoListUseCase: GetBusRouteInfoListUseCase,
        getBusRouteListUseCase: GetBusRouteListUseCase?
    ) {
        self.route = route
        self.routeRelay = BehaviorRelay(value: route)
        self.cityCode = cityCode
        self.getBusRouteInfoListUseCase = getBusRouteInfoListUseCase
        self.getBusRouteListUseCase = getBusRouteListUseCase

        self.output = Output(
            stations: stationsRelay.asDriver(),
            route: routeRelay.asDriver(),
            isLoading: isLoadingRelay.asDriver(),
            error: errorRelay.asSignal()
        )
    }

    func fetchRouteSummary() {
        guard let getBusRouteListUseCase else { return }
        summaryTask?.cancel()
        summaryTask = Task { @MainActor [weak self, route, cityCode] in
            let matches = try? await getBusRouteListUseCase.execute(cityCode: cityCode, routeNo: route.routeNo)
            guard !Task.isCancelled, let match = matches?.first(where: { $0.routeId == route.routeId }) else { return }
            self?.routeRelay.accept(match)
        }
    }

    func fetchAllStations() {
        fetchTask?.cancel()
        isLoadingRelay.accept(true)

        fetchTask = Task { [weak self] in
            guard let self else { return }

            var pageNo = 1
            var allStations: [BusRouteInfoEntity] = []
            var stationIds = Set<String>()

            do {
                while !Task.isCancelled {
                    let page = try await self.getBusRouteInfoListUseCase.execute(
                        pageNo: pageNo,
                        cityCode: self.cityCode,
                        routeId: self.route.routeId
                    )

                    let previousCount = allStations.count
                    for station in page {
                        let id = "\(station.upDownCd)|\(station.nodeId)|\(station.nodeOrd)"
                        if stationIds.insert(id).inserted {
                            allStations.append(station)
                        }
                    }

                    if page.count < self.pageSize || allStations.count == previousCount {
                        break
                    }
                    pageNo += 1
                }

                guard !Task.isCancelled else { return }

                let sortedStations = allStations.sorted {
                    if $0.upDownCd == $1.upDownCd {
                        return $0.nodeOrd < $1.nodeOrd
                    }
                    return $0.upDownCd < $1.upDownCd
                }

                await MainActor.run {
                    self.stationsRelay.accept(sortedStations)
                    self.isLoadingRelay.accept(false)
                }
            } catch {
                guard !Task.isCancelled else { return }
                let sortedStations = allStations.sorted {
                    if $0.upDownCd == $1.upDownCd {
                        return $0.nodeOrd < $1.nodeOrd
                    }
                    return $0.upDownCd < $1.upDownCd
                }
                await MainActor.run {
                    if !sortedStations.isEmpty {
                        self.stationsRelay.accept(sortedStations)
                    }
                    self.errorRelay.accept(error)
                    self.isLoadingRelay.accept(false)
                }
            }
        }
    }

    deinit {
        fetchTask?.cancel()
        summaryTask?.cancel()
    }
}
