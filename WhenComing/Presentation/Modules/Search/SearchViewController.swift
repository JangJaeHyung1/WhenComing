//
//  SearchViewController.swift
//  WhenComing
//
//  Created by jh on 10/30/25.
//

import UIKit
import RxSwift
import RxCocoa
import SnapKit

class SearchViewController: UIViewController {
    private let disposeBag = DisposeBag()
    private let vm = SearchDIContainer().makeSearchViewModel()

    private var tableView: UITableView!

    private let searchBar: UISearchBar = {
        let sb = UISearchBar()
        sb.placeholder = "역 이름 또는 버스 번호 검색"
        sb.searchBarStyle = .minimal
        sb.searchTextField.backgroundColor = .tertiarySystemFill
        sb.searchTextField.layer.cornerRadius = 18
        sb.searchTextField.clearButtonMode = .whileEditing
        return sb
    }()

    private var hasFocusedSearchOnEntry = false
    private var isEditingSearch = false

    private let loadingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.hidesWhenStopped = true
        indicator.translatesAutoresizingMaskIntoConstraints = false
        return indicator
    }()

    private let placeholderLbl: UILabel = {
        let lbl = UILabel()
        lbl.numberOfLines = 0
        lbl.text = "검색 결과가 없습니다"
        lbl.textAlignment = .center
        lbl.textColor = .secondaryLabel
        lbl.isHidden = true
        return lbl
    }()

    var isGoToWork: Bool
    init(isGoToWork: Bool) {
        self.isGoToWork = isGoToWork
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setUp()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !hasFocusedSearchOnEntry {
            hasFocusedSearchOnEntry = searchBar.searchTextField.becomeFirstResponder()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard let transitionCoordinator, transitionCoordinator.isInteractive,
              isEditingSearch else { return }

        transitionCoordinator.animate(alongsideTransition: nil) { [weak self] context in
            if context.isCancelled {
                self?.searchBar.searchTextField.becomeFirstResponder()
            }
        }
    }
}

extension SearchViewController {
    private func setUp() {
        configure()
        setTableView()
        addViews()
        setConstraints()
        bind()
        fetch()
    }

    private func configure() {
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
        navigationItem.titleView = searchBar
    }

    private func setTableView() {
        tableView = UITableView()
        tableView.showsVerticalScrollIndicator = false
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.backgroundColor = .systemBackground
        tableView.keyboardDismissMode = .onDrag
    }

    private func addViews() {
        view.addSubview(tableView)
        view.addSubview(placeholderLbl)
        view.addSubview(loadingIndicator)
    }

    private func setConstraints() {
        tableView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }

        placeholderLbl.snp.makeConstraints { make in
            make.center.equalTo(tableView)
            make.leading.trailing.equalTo(tableView).inset(24)
        }

        loadingIndicator.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
    }

    private func bind() {
        // MARK: - input
        searchBar.rx.textDidBeginEditing
            .bind(onNext: { [weak self] in
                self?.isEditingSearch = true
            })
            .disposed(by: disposeBag)

        searchBar.rx.textDidEndEditing
            // UIKit can resign the field before viewWillDisappear during a pop.
            .observe(on: MainScheduler.asyncInstance)
            .bind(onNext: { [weak self] in
                guard let self else { return }
                self.isEditingSearch = self.searchBar.searchTextField.isFirstResponder
            })
            .disposed(by: disposeBag)

        // 검색어 변경 → 뷰모델로 전달
        searchBar.rx.text.orEmpty
            .debounce(.milliseconds(500), scheduler: MainScheduler.instance)
            .distinctUntilChanged()
            .observe(on: MainScheduler.asyncInstance)
            .bind(onNext: { [weak self] text in
                guard let self else { return }
                if text.count > 0 {
                    self.vm.input.searchQuery.accept(text)
                }
            })
            .disposed(by: disposeBag)

        searchBar.rx.searchButtonClicked
            .bind(onNext: { [weak self] in
                self?.searchBar.resignFirstResponder()
            })
            .disposed(by: disposeBag)

        // MARK: - output
        vm.output.isLoading
            .drive(loadingIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        Driver.combineLatest(vm.output.items, vm.output.isLoading)
            .skip(1)
            .map { items, isLoading in
                isLoading || !items.isEmpty
            }
            .drive(placeholderLbl.rx.isHidden)
            .disposed(by: disposeBag)

        vm.output.isFetchMore
            .drive(onNext: { [weak self] isLoadingMore in
                guard let self else { return }
                if isLoadingMore {
                    let footer = UIActivityIndicatorView()
                    footer.startAnimating()
                    footer.frame = CGRect(x: 0, y: 0, width: self.tableView.bounds.width, height: 44)
                    self.tableView.tableFooterView = footer
                } else {
                    self.tableView.tableFooterView = nil
                }
            })
            .disposed(by: disposeBag)

        vm.output.items
            .drive(
                tableView.rx.items(
                    cellIdentifier: "cell",
                    cellType: UITableViewCell.self
                )
            ) { row, item, cell in

                switch item {
                case .route(let route):
                    cell.textLabel?.text = "\(route.routeNo) \(route.routeType)"
                case .station(let station):
                    if let stationNum = station.stationNumber {
                        cell.textLabel?.text = "\(station.name) (\(stationNum)) 버스역"
                    } else {
                        cell.textLabel?.text = "\(station.name) 버스역"
                    }

                }
            }
            .disposed(by: disposeBag)

        // 마지막 셀 기준으로 3개 전 셀이 화면에 보일 때 트리거 (throttled)
        tableView.rx.willDisplayCell
//            .throttle(.milliseconds(800), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] (_, indexPath) in
                guard let self else { return }
                let totalRows = self.tableView.numberOfRows(inSection: indexPath.section)
                if indexPath.row == totalRows - 5 {
                    self.vm.loadNextStationsPage()
                }
            })
            .disposed(by: disposeBag)

        tableView.rx.modelSelected(SearchItem.self)
            .subscribe(onNext:{ [weak self] item in
                guard let self else { return }
                switch item {
                case .route(let route):
                    let viewController = BusRouteDIContainer().makeViewController(
                        route: route,
                        isGoToWork: self.isGoToWork
                    )
                    self.navigationController?.pushViewController(viewController, animated: true)
                case .station(let station):
                    self.nextVC(busStation: station)
                }
            })
            .disposed(by: disposeBag)
    }

    private func fetch() {
        // 화면 진입 시 필요한 초기 요청 넣을 자리
    }
}


// MARK: - nextVC

extension SearchViewController {
    func nextVC(busStation: BusStationEntity) {
        let nextVC = BusStationViewController(busStation: busStation, isGoToWork: self.isGoToWork)
        self.navigationController?.pushViewController(nextVC, animated: true)
    }
}
