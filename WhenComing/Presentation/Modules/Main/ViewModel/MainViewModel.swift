//
//  MainViewModel.swift
//  WhenComing
//
//  Created by jh on 5/25/26.
//


import Foundation
import CoreLocation
import RxSwift
import RxCocoa

struct MainFavoriteBusRow {
    let favorite: FavoriteBusEntity
    let arrivalTime: Int?
    let remainingStops: Int?
    let receivedAt: Date?
    let isLoading: Bool
}

struct MainFavoriteBusSection {
    let station: BusStationEntity
    let cityCode: String
    let isGoToWork: Bool
    let distance: CLLocationDistance?
    let rows: [MainFavoriteBusRow]
}

extension Array where Element == MainFavoriteBusSection {
    var itemIds: [[String]] {
        map { section in
            section.rows.map(\.favorite.id)
        }
    }
}

final class MainViewModel {
    private struct StationKey: Hashable {
        let cityCode: String
        let stationId: String
    }

    private enum ArrivalRequest: Hashable {
        case station(cityCode: String, nodeId: String)
        case seoulRoute(stationId: String, routeId: String)

        init(favorite: FavoriteBusEntity) {
            if favorite.cityCode == String(BusCityCodeEntity.seoul.code) {
                if let stationNumber = favorite.stationNumber, !stationNumber.isEmpty {
                    self = .station(cityCode: favorite.cityCode, nodeId: stationNumber)
                } else {
                    // Older Seoul favorites were saved with the internal station ID only.
                    self = .seoulRoute(stationId: favorite.stationId, routeId: favorite.routeId)
                }
            } else {
                self = .station(cityCode: favorite.cityCode, nodeId: favorite.stationId)
            }
        }
    }

    struct Input {
        let isGoToWork: BehaviorRelay<Bool>
        let refreshTrigger: PublishRelay<Void>
        let currentLocation: BehaviorRelay<CLLocation?>
    }

    struct Output {
        let sections: Driver<[MainFavoriteBusSection]>
        let isLoading: Driver<Bool>
        let error: Signal<Error>
    }

    let input: Input
    let output: Output

    private let disposeBag = DisposeBag()
    private let visibleFavoritesRelay = BehaviorRelay<(favorites: [FavoriteBusEntity], isLoading: Bool)>(
        value: ([], false)
    )
    private let sectionsRelay = BehaviorRelay<[MainFavoriteBusSection]>(value: [])
    private let countdownTick = PublishRelay<Void>()
    private let errorRelay = PublishRelay<Error>()
    private var cachedArrivals: [ArrivalRequest: BusStationArrivalSnapshot] = [:]
    private var fetchTask: Task<Void, Never>?

    private let observeFavoriteBusListUseCase: ObserveFavoriteBusListUseCase
    private let getBusArrivalInfoUseCase: GetBusArrivalInfoUseCase
    private let getSpecificBusArrivalUseCase: GetSpecificBusArrivalUseCase
    private let toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase

    init(
        observeFavoriteBusListUseCase: ObserveFavoriteBusListUseCase,
        getBusArrivalInfoUseCase: GetBusArrivalInfoUseCase,
        getSpecificBusArrivalUseCase: GetSpecificBusArrivalUseCase,
        toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase
    ) {
        self.observeFavoriteBusListUseCase = observeFavoriteBusListUseCase
        self.getBusArrivalInfoUseCase = getBusArrivalInfoUseCase
        self.getSpecificBusArrivalUseCase = getSpecificBusArrivalUseCase
        self.toggleFavoriteBusUseCase = toggleFavoriteBusUseCase

        self.input = Input(
            isGoToWork: BehaviorRelay<Bool>(value: true),
            refreshTrigger: PublishRelay<Void>(),
            currentLocation: BehaviorRelay<CLLocation?>(value: nil)
        )

        self.output = Output(
            sections: sectionsRelay.asDriver(),
            isLoading: visibleFavoritesRelay.asDriver().map { $0.isLoading },
            error: errorRelay.asSignal()
        )

        bind()
    }

    private func bind() {
        let favorites = observeFavoriteBusListUseCase.execute()

        Observable
            .combineLatest(favorites, input.isGoToWork.distinctUntilChanged())
            .subscribe(onNext: { [weak self] favorites, isGoToWork in
                guard let self else { return }
                let requests = Set(favorites.map(ArrivalRequest.init(favorite:)))
                self.cachedArrivals = self.cachedArrivals.filter { requests.contains($0.key) }
                let filtered = favorites.filter { $0.isGoToWork == isGoToWork }
                self.fetchRows(favorites: filtered)
            })
            .disposed(by: disposeBag)

        input.refreshTrigger
            .subscribe(onNext: { [weak self] in
                guard let self else { return }
                self.fetchRows(favorites: self.visibleFavoritesRelay.value.favorites, forceRefresh: true)
            })
            .disposed(by: disposeBag)

        Observable
            .combineLatest(visibleFavoritesRelay, input.currentLocation, countdownTick.startWith(()))
            .map { [weak self] visible, currentLocation, _ in
                guard let self else { return [] }
                let now = Date()
                let rows = visible.favorites.map { favorite in
                    let snapshot = self.cachedArrivals[ArrivalRequest(favorite: favorite)]
                    let arrival = snapshot?.arrival(for: favorite.routeId, at: now)
                    return MainFavoriteBusRow(
                        favorite: favorite,
                        arrivalTime: arrival?.seconds,
                        remainingStops: arrival?.remainingStops,
                        receivedAt: snapshot?.receivedAt,
                        isLoading: visible.isLoading && snapshot == nil
                    )
                }
                return self.makeSections(
                    rows: rows,
                    currentLocation: currentLocation
                )
            }
            .bind(to: sectionsRelay)
            .disposed(by: disposeBag)
    }

    private func fetchRows(favorites: [FavoriteBusEntity], forceRefresh: Bool = false) {
        fetchTask?.cancel()
        fetchTask = nil
        visibleFavoritesRelay.accept((favorites, !favorites.isEmpty))
        guard !favorites.isEmpty else { return }

        let requests = Set(favorites.map(ArrivalRequest.init(favorite:)))
        fetchTask = Task { @MainActor [weak self, getBusArrivalInfoUseCase, getSpecificBusArrivalUseCase] in
            await withTaskGroup(of: (ArrivalRequest, BusStationArrivalSnapshot)?.self) { group in
                for request in requests {
                    _ = group.addTaskUnlessCancelled {
                        do {
                            let snapshot: BusStationArrivalSnapshot
                            switch request {
                            case let .station(cityCode, nodeId):
                                snapshot = try await getBusArrivalInfoUseCase.execute(
                                    cityCode: cityCode, nodeId: nodeId, forceRefresh: forceRefresh
                                )
                            case let .seoulRoute(stationId, routeId):
                                let arrival = try await getSpecificBusArrivalUseCase.executeOne(
                                    pageNo: 1,
                                    cityCode: String(BusCityCodeEntity.seoul.code),
                                    stationId: stationId,
                                    routeId: routeId
                                )
                                let byRoute: [String: BusArrivalEstimate]
                                if let arrival {
                                    byRoute = [routeId: BusArrivalEstimate(seconds: arrival.arrivalTime, remainingStops: arrival.arrivalAtStationCount)]
                                } else {
                                    byRoute = [:]
                                }
                                snapshot = BusStationArrivalSnapshot(receivedAt: Date(), byRoute: byRoute)
                            }
                            return (request, snapshot)
                        } catch {
                            return nil
                        }
                    }
                }

                for await update in group {
                    guard let self, !Task.isCancelled, let (request, snapshot) = update else { continue }
                    self.cachedArrivals[request] = snapshot
                    self.advanceArrivalCountdown()
                }
            }

            guard let self, !Task.isCancelled else { return }
            self.visibleFavoritesRelay.accept((self.visibleFavoritesRelay.value.favorites, false))
        }
    }

    private func makeSections(
        rows: [MainFavoriteBusRow],
        currentLocation: CLLocation?
    ) -> [MainFavoriteBusSection] {
        Dictionary(grouping: rows) { StationKey(cityCode: $0.favorite.cityCode, stationId: $0.favorite.stationId) }
            .values.map { rows in
                let first = rows.first(where: { $0.favorite.stationNumber != nil })?.favorite ?? rows[0].favorite
                let stationLocation = CLLocation(
                    latitude: first.latitude,
                    longitude: first.longitude
                )
                let distance = currentLocation?.distance(from: stationLocation)
                let sortedRows = rows.sorted {
                    let leftTime = $0.arrivalTime ?? Int.max
                    let rightTime = $1.arrivalTime ?? Int.max
                    return leftTime == rightTime
                        ? $0.favorite.routeNo < $1.favorite.routeNo
                        : leftTime < rightTime
                }

                return MainFavoriteBusSection(
                    station: first.station,
                    cityCode: first.cityCode,
                    isGoToWork: first.isGoToWork,
                    distance: distance,
                    rows: sortedRows
                )
            }
            .sorted {
                let leftDistance = $0.distance ?? Double.greatestFiniteMagnitude
                let rightDistance = $1.distance ?? Double.greatestFiniteMagnitude
                return (leftDistance, $0.station.name, $0.cityCode, $0.station.id)
                    < (rightDistance, $1.station.name, $1.cityCode, $1.station.id)
            }
    }

    func advanceArrivalCountdown() {
        countdownTick.accept(())
    }

    func reloadFavorites() {
        observeFavoriteBusListUseCase.reload()
    }

    func removeFavorite(_ favorite: FavoriteBusEntity) {
        let visible = visibleFavoritesRelay.value
        visibleFavoritesRelay.accept((visible.favorites.filter { $0.id != favorite.id }, visible.isLoading))
        toggleFavoriteBusUseCase.execute(item: favorite)
    }

    deinit {
        fetchTask?.cancel()
    }
}
