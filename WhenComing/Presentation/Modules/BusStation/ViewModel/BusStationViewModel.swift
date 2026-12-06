//
//  BusStationViewModel.swift
//  WhenComing
//
//  Created by jh on 12/1/25.
//


import Foundation
import RxSwift
import RxCocoa

final class BusStationViewModel {
    // TODO: 네트워크 상황에 따른 view 상태값 개선
//    enum ViewState { idle, loading, loadingMore, empty, error(String) }
//    단일 상태로 합쳐면 유지보수

    private let favoriteIdsRelay = BehaviorRelay<Set<String>>(value: [])
    private let currentStationIdRelay = BehaviorRelay<String>(value: "")

    private let disposeBag = DisposeBag()
    private let busListRelay = BehaviorRelay<[StationThrghBusEntity]>(value: [])
    private let arrivalsRelay = BehaviorRelay<BusStationArrivalSnapshot?>(value: nil)
    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let isRefetchLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorRelay = PublishRelay<Error>()
    private let cityCode: String
    private let isGoToWork: Bool
    private var resolvedStationNumber: String?
    private var refreshTask: Task<Void, Never>?

    struct StationBusRow {
        let bus: StationThrghBusEntity
        let arrival: BusArrivalEstimate?
        let isFavorite: Bool
    }

    // MARK: - Input/Output
    struct Input {

    }
    struct Output {
        let isRefetchLoading: Driver<Bool>
        let isLoading: Driver<Bool>
        let error: Signal<Error>
        let busStationList: Driver<[StationBusRow]>
    }

    let input: Input
    let output: Output

    // MARK: - Dependencies
    private let getNearbyStationListUseCase: GetNearbyStationListUseCase
    private let searchStationByNameUseCase: SearchStationByNameUseCase
    private let getStationThrghBusListUseCase: GetStationThrghBusListUseCase
    private let getBusArrivalInfoUseCase: GetBusArrivalInfoUseCase


    // favorite
    private let toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase
    private let observeFavoriteBusIdSetUseCase: ObserveFavoriteBusIdSetUseCase


    // MARK: - Init
    init(
        isGoToWork: Bool,
        cityCode: String,
        getNearbyStationListUseCase: GetNearbyStationListUseCase,
        searchStationByNameUseCase: SearchStationByNameUseCase,
        getStationThrghBusListUseCase: GetStationThrghBusListUseCase,
        getBusArrivalInfoUseCase: GetBusArrivalInfoUseCase,
        toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase,
        observeFavoriteBusIdSetUseCase: ObserveFavoriteBusIdSetUseCase,
    ) {
        self.isGoToWork = isGoToWork
        self.cityCode = cityCode
        self.getNearbyStationListUseCase = getNearbyStationListUseCase
        self.searchStationByNameUseCase = searchStationByNameUseCase
        self.getStationThrghBusListUseCase = getStationThrghBusListUseCase
        self.getBusArrivalInfoUseCase = getBusArrivalInfoUseCase

        self.toggleFavoriteBusUseCase = toggleFavoriteBusUseCase
        self.observeFavoriteBusIdSetUseCase = observeFavoriteBusIdSetUseCase

        self.input = Input()

        let countdown = Observable<Int>.interval(.seconds(1), scheduler: MainScheduler.instance).startWith(0)
        let rows: Driver<[StationBusRow]> = Observable.combineLatest(
            busListRelay, arrivalsRelay, favoriteIdsRelay, countdown, currentStationIdRelay
        )
            .map { buses, snapshot, favoriteIds, _, stationId in
                let now = Date()
                return buses.map { bus in
                    let favoriteId = "\(isGoToWork)|\(cityCode)|\(stationId)|\(bus.routeId)"
                    let arrival = snapshot?.arrival(for: bus.routeId, at: now)
                    return StationBusRow(bus: bus, arrival: arrival, isFavorite: favoriteIds.contains(favoriteId))
                }
            }
            .asDriver(onErrorJustReturn: [])


        // MARK: - transform

        self.output = Output(
            isRefetchLoading: isRefetchLoadingRelay.asDriver(),
            isLoading: isLoadingRelay.asDriver(),
            error: errorRelay.asSignal(),
            busStationList: rows
        )

        bind()
    }

    private func bind() {

        observeFavoriteBusIdSetUseCase.execute()
            .bind(to: favoriteIdsRelay)
            .disposed(by: disposeBag)

    }

    /*
     주변의 정류장 보여주는건 일단 보류
    func fetchNearbyStationList(lat: Double, lng: Double) async throws {
        let _ = try await getNearbyStationListUseCase.execute(pageNo: 1, lat: lat, lng: lng)
    }
    */


    func fetchFirstPage(station: BusStationEntity) {
        currentStationIdRelay.accept(station.id)
        fetch(station: station, loadsRoutes: true, forceRefresh: false)
    }

    func refetch(station: BusStationEntity, showsRefreshControl: Bool = true) {
        if showsRefreshControl {
            isRefetchLoadingRelay.accept(true)
        }
        fetch(station: station, loadsRoutes: showsRefreshControl && busListRelay.value.isEmpty, forceRefresh: true)
    }

    private func fetch(station: BusStationEntity, loadsRoutes: Bool, forceRefresh: Bool) {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled { self.isRefetchLoadingRelay.accept(false) }
            }

            let nodeId: String
            do {
                nodeId = try await self.stationLookupID(for: station)
                try Task.checkCancellation()
            } catch {
                if !Task.isCancelled { self.errorRelay.accept(error) }
                return
            }

            if loadsRoutes { self.getStationThrghBusList(nodeId: nodeId) }

            do {
                let snapshot = try await self.getBusArrivalInfoUseCase.execute(
                    cityCode: self.cityCode, nodeId: nodeId, forceRefresh: forceRefresh
                )
                try Task.checkCancellation()
                self.arrivalsRelay.accept(snapshot)
            } catch {
                if !Task.isCancelled { print("getStationArrivalInfo error: \(error)") }
            }
        }
    }

    @MainActor
    private func stationLookupID(for station: BusStationEntity) async throws -> String {
        guard cityCode == String(BusCityCodeEntity.seoul.code) else { return station.id }
        if let number = station.stationNumber, !number.isEmpty { return number }
        if let resolvedStationNumber { return resolvedStationNumber }

        // Favorites saved before the ARS number was persisted still have the internal ID.
        var pageNo = 1
        while true {
            try Task.checkCancellation()
            let matches = try await searchStationByNameUseCase.execute(
                pageNo: pageNo, cityCode: cityCode, stationName: station.name
            )
            if let number = matches.first(where: { $0.id == station.id })?.stationNumber, !number.isEmpty {
                resolvedStationNumber = number
                return number
            }
            if matches.isEmpty { break }
            pageNo += 1
        }
        throw APIError.requestFailed("이 정류장의 ARS 번호를 확인할 수 없습니다.")
    }

    private func getStationThrghBusList(nodeId: String) {
        guard !isLoadingRelay.value else { return }
        isLoadingRelay.accept(true)

        Task { @MainActor [weak self] in
            guard let self else { return }

            defer {
                self.isLoadingRelay.accept(false)
            }
            do {
                let items = try await getStationThrghBusListUseCase.execute(cityCode: self.cityCode, nodeId: nodeId)
                self.busListRelay.accept(items)

            } catch {
                print("getStationThrghBusList error: \(error)")
                self.errorRelay.accept(error)
            }
        }
    }


    func toggleFavorite(
        bus: StationThrghBusEntity,
        station: BusStationEntity
    ) {
        let item = FavoriteBusEntity(
            isGoToWork: isGoToWork,
            cityCode: cityCode,
            stationId: station.id,
            routeId: bus.routeId,
            stationName: station.name,
            routeNo: bus.routeNo,
            routeType: bus.routeType,
            latitude: station.latitude,
            longitude: station.longitude,
            stationNumber: station.stationNumber ?? resolvedStationNumber
        )

        toggleFavoriteBusUseCase.execute(item: item)
    }

}
