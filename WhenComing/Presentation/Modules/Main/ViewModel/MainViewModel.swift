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
    let arrival: SpecificBusArrivalEntity?
    let isLoading: Bool
}

struct MainFavoriteBusSection {
    let stationId: String
    let stationName: String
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
    private struct CachedArrival {
        let arrival: SpecificBusArrivalEntity
        let receivedAt: Date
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
    private var cachedArrivals: [String: CachedArrival] = [:]
    private var fetchTask: Task<Void, Never>?

    private let observeFavoriteBusListUseCase: ObserveFavoriteBusListUseCase
    private let getSpecificBusArrivalUseCase: GetSpecificBusArrivalUseCase
    private let toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase

    init(
        observeFavoriteBusListUseCase: ObserveFavoriteBusListUseCase,
        getSpecificBusArrivalUseCase: GetSpecificBusArrivalUseCase,
        toggleFavoriteBusUseCase: ToggleFavoriteBusUseCase
    ) {
        self.observeFavoriteBusListUseCase = observeFavoriteBusListUseCase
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
                let favoriteIds = Set(favorites.map(\.id))
                self.cachedArrivals = self.cachedArrivals.filter { favoriteIds.contains($0.key) }
                let filtered = favorites.filter { $0.isGoToWork == isGoToWork }
                self.fetchRows(favorites: filtered)
            })
            .disposed(by: disposeBag)

        input.refreshTrigger
            .subscribe(onNext: { [weak self] in
                self?.observeFavoriteBusListUseCase.reload()
            })
            .disposed(by: disposeBag)

        Observable
            .combineLatest(visibleFavoritesRelay, input.currentLocation, countdownTick.startWith(()))
            .map { [weak self] visible, currentLocation, _ in
                guard let self else { return [] }
                let now = Date()
                let rows = visible.favorites.map { favorite in
                    let cached = self.cachedArrivals[favorite.id]
                    return MainFavoriteBusRow(
                        favorite: favorite,
                        arrival: cached.map { self.adjustedArrival($0, now: now) },
                        isLoading: visible.isLoading && cached == nil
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

    private func fetchRows(favorites: [FavoriteBusEntity]) {
        fetchTask?.cancel()
        fetchTask = nil
        visibleFavoritesRelay.accept((favorites, !favorites.isEmpty))
        guard !favorites.isEmpty else { return }

        fetchTask = Task { @MainActor [weak self, getSpecificBusArrivalUseCase] in
            let updates = await withTaskGroup(of: (String, CachedArrival?)?.self) { group in
                for favorite in favorites {
                    _ = group.addTaskUnlessCancelled {
                        do {
                            let arrival = try await getSpecificBusArrivalUseCase.executeOne(
                                pageNo: 1,
                                cityCode: favorite.cityCode,
                                stationId: favorite.stationId,
                                routeId: favorite.routeId
                            )
                            let cached = arrival.map { CachedArrival(arrival: $0, receivedAt: Date()) }
                            return (favorite.id, cached)
                        } catch {
                            return nil
                        }
                    }
                }

                var result: [(String, CachedArrival?)] = []
                for await update in group {
                    if let update {
                        result.append(update)
                    }
                }
                return result
            }

            guard let self, !Task.isCancelled else { return }
            let visibleFavorites = self.visibleFavoritesRelay.value.favorites
            let visibleIds = Set(visibleFavorites.map(\.id))
            for (favoriteId, arrival) in updates where visibleIds.contains(favoriteId) {
                self.cachedArrivals[favoriteId] = arrival
            }
            self.visibleFavoritesRelay.accept((visibleFavorites, false))
        }
    }

    private func makeSections(
        rows: [MainFavoriteBusRow],
        currentLocation: CLLocation?
    ) -> [MainFavoriteBusSection] {
        Dictionary(grouping: rows, by: { $0.favorite.stationId })
            .map { stationId, rows in
                let first = rows[0].favorite
                let stationLocation = CLLocation(
                    latitude: first.latitude,
                    longitude: first.longitude
                )
                let distance = currentLocation?.distance(from: stationLocation)
                let sortedRows = rows.sorted {
                    let leftTime = $0.arrival?.arrivalTime ?? Int.max
                    let rightTime = $1.arrival?.arrivalTime ?? Int.max
                    return leftTime == rightTime
                        ? $0.favorite.routeNo < $1.favorite.routeNo
                        : leftTime < rightTime
                }

                return MainFavoriteBusSection(
                    stationId: stationId,
                    stationName: first.stationName,
                    distance: distance,
                    rows: sortedRows
                )
            }
            .sorted {
                let leftDistance = $0.distance ?? Double.greatestFiniteMagnitude
                let rightDistance = $1.distance ?? Double.greatestFiniteMagnitude
                return leftDistance == rightDistance
                    ? $0.stationName < $1.stationName
                    : leftDistance < rightDistance
            }
    }

    private func adjustedArrival(_ cached: CachedArrival, now: Date) -> SpecificBusArrivalEntity {
        let arrival = cached.arrival
        let elapsedSeconds = Int(max(0, now.timeIntervalSince(cached.receivedAt)))
        return SpecificBusArrivalEntity(
            nodeId: arrival.nodeId,
            nodeName: arrival.nodeName,
            routeId: arrival.routeId,
            routeNo: arrival.routeNo,
            arrivalTime: max(0, arrival.arrivalTime - elapsedSeconds),
            arrivalAtStationCount: arrival.arrivalAtStationCount
        )
    }

    func advanceArrivalCountdown() {
        countdownTick.accept(())
    }

    func reloadFavorites() {
        observeFavoriteBusListUseCase.reload()
    }

    func removeFavorite(_ favorite: FavoriteBusEntity) {
        cachedArrivals[favorite.id] = nil
        let visible = visibleFavoritesRelay.value
        visibleFavoritesRelay.accept((visible.favorites.filter { $0.id != favorite.id }, visible.isLoading))
        toggleFavoriteBusUseCase.execute(item: favorite)
    }

    deinit {
        fetchTask?.cancel()
    }
}
