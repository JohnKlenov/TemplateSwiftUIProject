//
//  Untitled.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 16.12.2026.
//




import Foundation

// =================================================
// MARK: - Data Refresh State Store
// =================================================

actor DataRefreshStateStoreBefore {

    private var lastUpdated: Date?
    private var revision: Int = 0

    // =================================================
    // MARK: - Update
    // =================================================

    func markUpdated() {
        lastUpdated = Date()
        revision += 1
    }

    func reset() {
        lastUpdated = nil
    }

    // =================================================
    // MARK: - Last Updated
    // =================================================

    func currentLastUpdated() -> Date? {
        lastUpdated
    }

    // =================================================
    // MARK: - Revision
    // =================================================

    func currentRevision() -> Int {
        revision
    }
}




import Foundation

actor PagesCacheBefore {

    private var temporaryCache: [String: LowerSectionPage] = [:]
    private var permanentCache: [String: LowerSectionPage] = [:]

    // Защита от параллельной пагинации одного списка.
    private var loadingKeys: Set<String> = []

    // MARK: - Get

    func get(
        _ key: some PageCacheKey
    ) -> LowerSectionPage? {
        if key.isPermanentCache {
            return permanentCache[key.cacheKey]
        }

        return temporaryCache[key.cacheKey]
    }


    // MARK: - Set

    
    func set(
        _ key: some PageCacheKey,
        page: LowerSectionPage
    ) {
        if key.isPermanentCache {
            permanentCache[key.cacheKey] = page
        } else {
            temporaryCache[key.cacheKey] = page
        }
    }

    // MARK: - Remove

    func remove(
        _ key: some PageCacheKey
    ) {
        temporaryCache.removeValue(forKey: key.cacheKey)
        permanentCache.removeValue(forKey: key.cacheKey)
    }

    // MARK: - Reset

    /// Очищает временный кэш.
    /// Постоянный кэш экранов деталей сохраняется.
    func reset() {
        temporaryCache.removeAll()
    }

    /// Полностью очищает оба хранилища.
    func resetAll() {
        temporaryCache.removeAll()
        permanentCache.removeAll()
        loadingKeys.removeAll()
    }

    // MARK: - Contains

    func contains(
        _ key: some PageCacheKey
    ) -> Bool {
        if key.isPermanentCache {
            return permanentCache[key.cacheKey] != nil
        }

        return temporaryCache[key.cacheKey] != nil
    }

    // MARK: - Pagination Lock

    func beginLoading(
        _ key: some PageCacheKey
    ) -> Bool {
        guard !loadingKeys.contains(key.cacheKey) else {
            return false
        }

        loadingKeys.insert(key.cacheKey)
        return true
    }

    func endLoading(
        _ key: some PageCacheKey
    ) {
        loadingKeys.remove(key.cacheKey)
    }
}




import Combine
import Foundation

//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//// ================================================================
//// MARK: - DropeState
//// ================================================================
//
//extension DropeState {
//
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//
//        default:
//            return false
//        }
//    }
//}

// ================================================================
// MARK: - DroplistViewModel
// ================================================================


@MainActor
final class DroplistViewModelBefore: ObservableObject {

    // ============================================================
    // MARK: - Published
    // ============================================================

    @Published var viewState: DropeState = .loading

    // ============================================================
    // MARK: - Dependencies
    // ============================================================

    private let sessionManager: AppSessionManager
    private let dropListDataSource: DropListDataSource
    private let playlistUser: PlaylistUser

    // ============================================================
    // MARK: - Internal State
    // ============================================================

    private var cancellables = Set<AnyCancellable>()

    private var isDropListLoaded = false
    private var isRefreshing = false

    private var currentRequestID = UUID()
    private var currentPaginationTask: Task<Void, Never>?

    // 2 часа. (нужно сделать дольше так как в состоянии Suspended - в памяти 5 минут, 5 часов или 5 дней)
    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60

    // ============================================================
    // MARK: - Init
    // ============================================================

    init(
        sessionManager: AppSessionManager,
        dropListDataSource: DropListDataSource,
        playlistUser: PlaylistUser
    ) {
        self.sessionManager = sessionManager
        self.dropListDataSource = dropListDataSource
        self.playlistUser = playlistUser

        sessionManager.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                print("sessionManager.statePublisher")
                self?.handleHomeManagerState(state)
            }
            .store(in: &cancellables)
    }

    deinit {
        print("deinit DroplistViewModel")
    }

    // ============================================================
    // MARK: - Setup
    // ============================================================

    func setupViewModel() {
        viewState = .loading

        sessionManager.start()
        sessionManager.observe()
    }

    func setRetryHandler(_ handler: GlobalRetryHandler) {
        sessionManager.setRetryHandler(handler)
    }

    // ============================================================
    // MARK: - Retry
    // ============================================================

    func retry() {
        currentRequestID = UUID()

        currentPaginationTask?.cancel()
        currentPaginationTask = nil

//        dropListDataSource.resetCache()

        Task {
            await dropListDataSource.resetDataRefreshState()
        }

        // Пользовательские треки больше не считаем актуальными.
        playlistUser.reset()

        isDropListLoaded = false
        isRefreshing = false

        viewState = .loading

        sessionManager.retry()
    }

    // ============================================================
    // MARK: - Initial Load
    // ============================================================

    func fetchDataDroplist() async {
        print("func fetchDataDroplist()")
        guard !isDropListLoaded else {
            return
        }

        isDropListLoaded = true

        let requestID = UUID()
        currentRequestID = requestID

        let result = await dropListDataSource.loadInitialDropList()

        guard requestID == currentRequestID else {
            return
        }

        guard !viewState.isError else {
            return
        }

        switch result {

        case .success(let dropData):

            // Первая успешная загрузка Droplist.
            //
            // PlaylistUser уже был заполнен из .myTracks
            // в handleHomeManagerState.
            //
            // Здесь фиксируем актуальность общего состояния данных.
            await dropListDataSource.markDataUpdated()

            viewState = .contentList(dropData)

        case .failure(let userError):

            // Initial load не удался.
            // Состояние актуальности сбрасываем.
            await dropListDataSource.resetDataRefreshState()

            viewState = .errorList(userError.message)
        }
    }

    // ============================================================
    // MARK: - Retry Initial Load
    // ============================================================

    func retryFetchDataDroplist() {
        viewState = .loading
        isDropListLoaded = false

        Task {
            await fetchDataDroplist()
        }
    }

    // ============================================================
    // MARK: - Soft Refresh
    // ============================================================

    func refreshDropList() async {

        guard !isRefreshing else {
            return
        }

        isRefreshing = true

        defer {
            isRefreshing = false
        }

        let requestID = UUID()
        currentRequestID = requestID

        // Pagination больше не должна продолжать работать
        // со старым состоянием после начала refresh.
        currentPaginationTask?.cancel()
        currentPaginationTask = nil

        if let newData = await dropListDataSource.refreshAll() {

            guard requestID == currentRequestID else {
                return
            }

            guard !viewState.isError else {
                return
            }

            // Refresh успешно завершён.
            // Обновляем timestamp/revision общего состояния.
            await dropListDataSource.markDataUpdated()

            print("Soft refresh success — UI changed")

            viewState = .contentList(newData)

        } else {

            // Soft refresh failed.
            //
            // Старый UI НЕ удаляем.
            // Пользователь продолжает видеть текущий Droplist.
            //
            // Состояние актуальности также НЕ сбрасываем:
            // неудачный refresh не означает, что уже загруженные
            // данные внезапно стали невалидными.

            print("Soft refresh failed — UI unchanged")
        }
    }

    // ============================================================
    // MARK: - Auto Refresh
    // ============================================================

    func checkAndRefreshIfNeeded() async {

        guard let lastUpdated = await dropListDataSource.lastUpdated() else {
            return
        }

        let elapsed = Date().timeIntervalSince(lastUpdated)

        guard elapsed > autoRefreshThreshold else {
            return
        }

        await refreshDropList()
    }

    // ============================================================
    // MARK: - Pagination
    // ============================================================

    func loadNextPage(for item: CarouselItemType) async {

        guard case .contentList(let currentDropData) = viewState else {
            return
        }

        guard currentDropData.initialLowerSection.hasMore else {
            return
        }

        let requestID = UUID()
        currentRequestID = requestID

        currentPaginationTask?.cancel()

        guard requestID == currentRequestID else {
            return
        }

        guard !viewState.isError else {
            return
        }

        viewState = .contentList(
            DropData(
                topSection: currentDropData.topSection,
                initialLowerSection: currentDropData.initialLowerSection,
                footerState: .loading
            )
        )

        currentPaginationTask = Task { @MainActor in

            do {
                let result = try await dropListDataSource.loadNextPageIfNeeded(
                    for: item
                )

                guard requestID == currentRequestID else {
                    return
                }

                guard case .contentList(let latestDropData) = viewState else {
                    return
                }

                guard !viewState.isError else {
                    return
                }

                switch result {

                case .loaded(let mergedPage):

                    viewState = .contentList(
                        DropData(
                            topSection: latestDropData.topSection,
                            initialLowerSection: mergedPage,
                            footerState: .idle
                        )
                    )

                case .noMore:

                    let cached = await dropListDataSource.cachedPage(
                        for: item
                    ) ?? latestDropData.initialLowerSection

                    viewState = .contentList(
                        DropData(
                            topSection: latestDropData.topSection,
                            initialLowerSection: cached,
                            footerState: .idle
                        )
                    )

                case .invalidState:

                    viewState = .contentList(
                        DropData(
                            topSection: latestDropData.topSection,
                            initialLowerSection: latestDropData.initialLowerSection,
                            footerState: .idle
                        )
                    )
                }

            } catch {

                guard requestID == currentRequestID else {
                    return
                }

                guard case .contentList(let latestDropData) = viewState else {
                    return
                }

                guard !viewState.isError else {
                    return
                }

                viewState = .contentList(
                    DropData(
                        topSection: latestDropData.topSection,
                        initialLowerSection: latestDropData.initialLowerSection,
                        footerState: .error(Localized.Droplist.CompositView.failedToLoadData)
                    )
                )
            }

            currentPaginationTask = nil
        }
    }

    // ============================================================
    // MARK: - AppSessionManager State
    // ============================================================

    private func handleHomeManagerState(_ state: DropeState) {

        switch state {

        case .loading:

            viewState = .loading

        case .error(let message):

            // Глобальная ошибка сессии.
            //
            // Пользовательские данные больше не считаем актуальными.
            playlistUser.reset()

            Task {
                await dropListDataSource.resetDataRefreshState()
            }

            viewState = .error(message)

        case .myTracks(let tracks):
            print(" case .myTracks(let tracks) - \(tracks.count)")

            // ====================================================
            // PlaylistUser — единый источник истины
            // ====================================================
            //
            // AppSessionManager получил актуальные myTracks.
            // Передаём их в общий PlaylistUser.
            //
            // После этого любой экран, которому передан тот же
            // PlaylistUser, может проверить:
            //
            // playlistUser.contains(videoId:)
            //
            // и понять, находится ли трек уже у пользователя.
            // ====================================================

            playlistUser.setTracks(tracks)

            Task {
                await fetchDataDroplist()
            }

        case .contentList, .errorList:

            break
        }
    }
}









//final class DropListDataSourceB {
//
//    // MARK: - Dependencies
//
//    private let firestoreService: DropListFirestoreServiceProtocol
//    private let errorHandler: ErrorDiagnosticsProtocol
//    private let alertManager: AlertManager
//    private let pageSize: Int
//
//    // MARK: - Cached State
//
//    private let pagesCache = PagesCache()
//    
//
//    // MARK: - Data Refresh State
//
//    private let dataRefreshStateStore = DataRefreshStateStore()
//
//    private let userProvider: CurrentUserProvider
//    
//    private let dropTopPageSize = 30
//    
//    // MARK: - Init
//
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        errorHandler: ErrorDiagnosticsProtocol,
//        alertManager: AlertManager = .shared,
//        userProvider: CurrentUserProvider,
//        pageSize: Int = 15
//    ) {
//        self.firestoreService = firestoreService
//        self.errorHandler = errorHandler
//        self.alertManager = alertManager
//        self.userProvider = userProvider
//        self.pageSize = pageSize
//    }
//
//    // MARK: - Cache
//
//    func resetCache() {
//        Task {
//            await pagesCache.reset()
//        }
//    }
//
//    func resetCacheAsync() async {
//        await pagesCache.reset()
//    }
//
//    func cachedPage(
//        for item: CarouselItemType
//    ) async -> LowerSectionPage? {
//
//        await pagesCache.get(item)
//    }
//
//    // MARK: - Data Refresh State
//
//    /// Вызывается после успешного initial load / refresh.
//    /// записывает lastUpdated.
//    func markDataUpdated() async {
//
//        await dataRefreshStateStore.markUpdated()
//    }
//
//    /// Сбрасывает lastUpdated
//    /// Используется при ошибке / полном retry.
//    func resetDataRefreshState() async {
//
//        await dataRefreshStateStore.reset()
//    }
//
//    func lastUpdated() async -> Date? {
//
//        await dataRefreshStateStore.currentLastUpdated()
//    }
//    
//    func currentDataRevision() async -> Int {
//        await dataRefreshStateStore.currentRevision()
//    }
//
//    // MARK: - Initial Load
//
//    func loadInitialDropList(
//        defaultSelectedIndex: Int = 0
//    ) async -> Result<DropData, DropListUserFacingError> {
//
//        do {
//
//            async let topTask: TopSectionModel =
//                firestoreService.fetchTopSection()
//
//            let topSection = try await topTask
//
//            let firstPage =
//                try await firestoreService.fetchInitialLowerPage(
//                    for: .droplist,
//                    pageSize: pageSize
//                )
//
//            await pagesCache.set(
//                CarouselItemType.droplist,
//                page: firstPage
//            )
//
//            let dropData = DropData(
//                topSection: topSection,
//                initialLowerSection: firstPage,
//                footerState: .idle
//            )
//
//            return .success(dropData)
//
//        } catch {
//
//            let message = handleError(error)
//
//            return .failure(
//                DropListUserFacingError(
//                    message: message
//                )
//            )
//        }
//    }
//
//    // MARK: - Tracklist Initial Load
//
//    func fetchTracksForTag(
//        _ item: CarouselItemType
//    ) async throws -> LowerSectionPage {
//
//        let firstPage =
//            try await firestoreService.fetchInitialLowerPage(
//                for: item,
//                pageSize: pageSize
//            )
//
//        await pagesCache.set(
//            item,
//            page: firstPage
//        )
//
//        return firstPage
//    }
//
//    // MARK: - Pagination
//    
//    // Защищаем пагинацию от одновременных запросов для одного списка.
//    // beginLoading() атомарно проверяет и устанавливает блокировку по ключу списка.
//    // Если загрузка уже выполняется, повторный запрос отклоняется.
//    // После завершения загрузки или возникновения ошибки endLoading() снимает блокировку,
//    // позволяя при следующем вызове загрузить новую страницу.
//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        // Не допускаем параллельную загрузку одного списка.
//        let canStart = await pagesCache.beginLoading(item)
//
//        guard canStart else {
//            return .invalidState
//        }
//
//        do {
//            // Получаем актуальное состояние списка после блокировки.
//            // Получаем текущее состояние конкретного списка.
//            // Для droplistDetails / topDropDetails cacheKey содержит
//            // playlistId, поэтому каждый playlist имеет свой cache.
//            guard let currentPage = await pagesCache.get(item) else {
//                await pagesCache.endLoading(item)
//                return .invalidState
//            }
//
//            // Проверяем наличие следующей страницы.
//            guard currentPage.hasMore,
//                  let lastSnapshot = currentPage.lastDocumentSnapshot
//            else {
//                await pagesCache.endLoading(item)
//                return .noMore
//            }
//
//            // Загружаем следующую страницу.
//            let nextPage =
//                try await firestoreService.fetchNextLowerPage(
//                    for: item,
//                    after: lastSnapshot,
//                    pageSize: pageSize
//                )
//
//            // Пустая страница означает конец списка.
//            if nextPage.items.isEmpty {
//
//                let mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//
//                await pagesCache.set(
//                    item,
//                    page: mergedPage
//                )
//
//                await pagesCache.endLoading(item)
//
//                return .noMore
//            }
//
//            // Объединяем старые и новые элементы.
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items + nextPage.items,
//                lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                hasMore: nextPage.hasMore
//            )
//
//            await pagesCache.set(
//                item,
//                page: mergedPage
//            )
//
//            await pagesCache.endLoading(item)
//
//            return .loaded(page: mergedPage)
//
//        } catch {
//            // Освобождаем блокировку даже при ошибке Firestore.
//            await pagesCache.endLoading(item)
//            throw error
//        }
//    }
//
//
//    // MARK: - Soft Refresh
//
//    func refreshAll() async -> DropData? {
//
//        do {
//
//            async let topTask: TopSectionModel =
//                firestoreService.fetchTopSection()
//
//            let topSection = try await topTask
//
//            let firstPage =
//                try await firestoreService.fetchInitialLowerPage(
//                    for: .droplist,
//                    pageSize: pageSize
//                )
//
//            await resetCacheAsync()
//
//            await pagesCache.set(
//                CarouselItemType.droplist,
//                page: firstPage
//            )
//
//            return DropData(
//                topSection: topSection,
//                initialLowerSection: firstPage,
//                footerState: .idle
//            )
//
//        } catch {
//
//            let _ = errorHandler.handle(
//                error: error,
//                context:
//                    ErrorContext
//                    .DropListDataSource_loadInitialDropList_DropListFirestoreService
//                    .rawValue
//            )
//
//            return nil
//        }
//    }
//
//    // MARK: - Error Handling
//
//    func handleError(
//        _ error: Error
//    ) -> String {
//
//        if let serviceError =
//            error as? FirestoreGetServiceError {
//
//            let combinedContext =
//                "\(serviceError.context.rawValue) | " +
//                "\(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
//
//            return errorHandler.handle(
//                error: serviceError.underlying,
//                context: combinedContext
//            )
//
//        } else {
//
//            return errorHandler.handle(
//                error: error,
//                context:
//                    ErrorContext
//                    .DropListDataSource_loadInitialDropList_DropListFirestoreService
//                    .rawValue
//            )
//        }
//    }
//    
//    // MARK: - Playlist
//
//    func addTrackToPlaylist(
//        _ track: MyTrackCloud
//    ) async throws {
//        guard let userId = userProvider.currentUser()?.uid else {
//            let error = AppInternalError.notSignedIn
//            
//            let _ = errorHandler.handle(
//                error: error,
//                context: ErrorContext
//                    .DropListDataSource_addTrackToPlaylist_notSignedIn
//                    .rawValue
//            )
//            
//            throw error
//        }
//        
//        try await firestoreService.addTrackToPlaylist(
//            userId: userId,
//            track: track
//        )
//    }
//}
//
//
//// =================================================
//// MARK: - DropTop — Cache
//// =================================================
//
//extension DropListDataSource {
//
//    func cachedDropTopPage(
//        for tag: DropTopTag
//    ) async -> LowerSectionPage? {
//        await pagesCache.get(tag)
//    }
//}
//
//// =================================================
//// MARK: - DropTop — Initial Fetch
//// =================================================
//
//extension DropListDataSource {
//
//    func fetchDropTopPage(
//        for tag: DropTopTag
//    ) async throws -> LowerSectionPage {
//        let page = try await firestoreService.fetchInitialDropTopPage(
//            for: tag,
//            pageSize: dropTopPageSize
//        )
//
//        // DropTop сохраняется во временный кэш.
//        await pagesCache.set(
//            tag,
//            page: page
//        )
//
//        return page
//    }
//}
//
//// =================================================
//// MARK: - DropTop — Pagination
//// =================================================
//
//extension DropListDataSource {
//
//    func loadNextDropTopPageIfNeeded(
//        for tag: DropTopTag
//    ) async throws -> NextPageResult {
//        // Получаем текущую страницу из общего кэша.
//        guard let currentPage = await pagesCache.get(tag) else {
//            return .invalidState
//        }
//
//        // Если данные закончились, запрос не нужен.
//        guard currentPage.hasMore else {
//            return .noMore
//        }
//
//        // Для следующей страницы нужен последний snapshot.
//        guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            return .invalidState
//        }
//
//        // Не допускаем параллельную загрузку одного тега.
//        let canStart = await pagesCache.beginLoading(tag)
//
//        guard canStart else {
//            return .invalidState
//        }
//
//        do {
//            let nextPage = try await firestoreService.fetchNextDropTopPage(
//                for: tag,
//                after: lastSnapshot,
//                pageSize: dropTopPageSize
//            )
//
//            let mergedPage: LowerSectionPage
//
//            // Пустая страница означает конец списка.
//            if nextPage.items.isEmpty {
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//            } else {
//                // Объединяем старые и новые элементы.
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items + nextPage.items,
//                    lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                    hasMore: nextPage.hasMore
//                )
//            }
//
//            await pagesCache.set(
//                tag,
//                page: mergedPage
//            )
//
//            await pagesCache.endLoading(tag)
//
//            if nextPage.items.isEmpty {
//                return .noMore
//            }
//
//            return .loaded(page: mergedPage)
//
//        } catch {
//            // Освобождаем блокировку даже при ошибке Firestore.
//            await pagesCache.endLoading(tag)
//            throw error
//        }
//    }
//}
//
//// =================================================
//// MARK: - Artists
//// =================================================
//
//extension DropListDataSource {
//
//    // MARK: - Initial Loading
//
//    func loadInitialArtists() async throws -> LowerSectionPage {
//        let item = CarouselItemType.artists
//
//        if let cachedPage = await pagesCache.get(item) {
//            return cachedPage
//        }
//
//        let page = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(item, page: page)
//
//        return page
//    }
//
//
//    // MARK: - Pagination
//
//    func loadNextArtistsPage() async throws -> ArtistsPaginationResult {
//        let item = CarouselItemType.artists
//
//        guard let currentPage = await pagesCache.get(item) else {
//            return .cacheMissing
//        }
//
//        guard currentPage.hasMore else {
//            return .noMore
//        }
//
//        guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            // Страница сообщает о наличии продолжения,
//            // но курсор для следующего запроса отсутствует.
//            return .cacheMissing
//        }
//
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        let updatedPage = LowerSectionPage(
//            items: currentPage.items + nextPage.items,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(item, page: updatedPage)
//
//        return .loaded(updatedPage)
//    }
//}
