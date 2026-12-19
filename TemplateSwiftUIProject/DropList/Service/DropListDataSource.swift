//
//  DropListDataSource.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 15.05.26.
//



//  func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData - не возвращает ошибки
// при первичной загрузки если хотябы один из асинхронных запросов возвращает ошибку loadInitialDropList failad

// func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage  - если вернет ошибку в firestoreService.fetchInitialLowerPage то как реагировать на UI ?

// func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? - если вернет ошибку в firestoreService.fetchNextLowerPage то как реагировать (сейчас он похоже вернет [] при ошибки и в сумме на экране все будет без изменений в нижней секции так как let mergedItems = currentPage.items + nextPage.items?)

//  func refreshCurrentItem() async throws -> LowerSectionPage - Мягкий refresh (pull‑to‑refresh) от хедера экрана подразумевает в моем случае обновление всего экрана и если где то в трех асинхронных запросах (firestoreService.fetchTopSections() +  firestoreService.fetchCarouselItems() + firestoreService.fetchInitialLowerPage) приходит ошибка мы оставляем наш DropView без изменения и не заменяем DropView плэйсхолдером с кнопкой retry как при первом старте (func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData )
// мы можем показать когда спинер прокрутится какой нибудь элемент на мгновения вместа спинера что операция не удалась



/// Явный контракт для результата пагинации
//enum NextPageResult {
//    case loaded(itemId: String, page: LowerSectionPage)
//    case noMore(itemId: String)
//    case alreadyLoading(itemId: String)
//    case invalidState(itemId: String?)
//}

//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//    case alreadyLoading
//}



import Foundation
import FirebaseFirestore

// MARK: - DropListDataSource

enum NextPageResult {
    case loaded(page: LowerSectionPage)
    case noMore
    case invalidState
}

struct DropListUserFacingError: Error {
    let message: String
}

final class DropListDataSource {

    // MARK: - Dependencies

    private let firestoreService: DropListFirestoreServiceProtocol
    private let errorHandler: ErrorDiagnosticsProtocol
    private let alertManager: AlertManager
    private let pageSize: Int

    // MARK: - Cached State

    private let pagesCache = PagesCache()

    // MARK: - Data Refresh State

    private let dataRefreshStateStore = DataRefreshStateStore()

    private let userProvider: CurrentUserProvider

    private let dropTopPageSize = 30

    // MARK: - Init

    init(
        firestoreService: DropListFirestoreServiceProtocol,
        errorHandler: ErrorDiagnosticsProtocol,
        alertManager: AlertManager = .shared,
        userProvider: CurrentUserProvider,
        pageSize: Int = 15
    ) {
        self.firestoreService = firestoreService
        self.errorHandler = errorHandler
        self.alertManager = alertManager
        self.userProvider = userProvider
        self.pageSize = pageSize
    }

    // MARK: - Cache

    /// Оставлен для совместимости с существующими вызовами.
    /// В новых async-сценариях предпочтительно использовать resetCacheAsync().
//    func resetCache() {
//        Task {
//            await pagesCache.reset()
//        }
//    }
//
//    func resetCacheAsync() async {
//        await pagesCache.reset()
//    }

    func cachedPage(
        for item: CarouselItemType
    ) async -> LowerSectionPage? {
        await pagesCache.get(item)
    }

    // MARK: - Data Refresh State

    /// Обновляет время после успешного initial load / refresh.
    func markDataUpdated() async {
        await dataRefreshStateStore.markUpdated()
    }

    /// Сбрасывает время последнего обновления.
    func resetDataRefreshState() async {
        await dataRefreshStateStore.reset()
    }

    func lastUpdated() async -> Date? {
        await dataRefreshStateStore.currentLastUpdated()
    }

    /// Revision временного кэша — единый источник версии данных.
    func currentDataRevision() async -> Int {
        await pagesCache.currentRevision()
    }

    /// Последовательный сброс для retry.
    func resetForRetry() async {
        await pagesCache.reset()
        await dataRefreshStateStore.reset()
    }

    // MARK: - Initial Load

    func loadInitialDropList(
        defaultSelectedIndex: Int = 0
    ) async -> Result<DropData, DropListUserFacingError> {

        let expectedRevision = await pagesCache.currentRevision()

        do {
            async let topTask: TopSectionModel =
                firestoreService.fetchTopSection()

            let topSection = try await topTask

            let firstPage =
                try await firestoreService.fetchInitialLowerPage(
                    for: .droplist,
                    pageSize: pageSize
                )

            guard await pagesCache.replaceTemporaryCache(
                with: CarouselItemType.droplist,
                page: firstPage,
                expectedRevision: expectedRevision
            ) != nil else {
                throw AppInternalError.cacheInvalidated
            }

            let dropData = DropData(
                topSection: topSection,
                initialLowerSection: firstPage,
                footerState: .idle
            )

            return .success(dropData)

        } catch {
            let message = handleError(error)

            return .failure(
                DropListUserFacingError(
                    message: message
                )
            )
        }
    }

    // MARK: - Tracklist Initial Load

    func fetchTracksForTag(
        _ item: CarouselItemType
    ) async throws -> LowerSectionPage {

        let expectedRevision = await pagesCache.currentRevision()

        let firstPage =
            try await firestoreService.fetchInitialLowerPage(
                for: item,
                pageSize: pageSize
            )

        let didSave = await pagesCache.set(
            item,
            page: firstPage,
            expectedRevision: expectedRevision
        )

        guard didSave else {
            throw AppInternalError.cacheInvalidated
        }

        return firstPage
    }

    // MARK: - Pagination
    // Защищаем пагинацию от одновременных запросов для одного списка.
    // beginLoading() атомарно проверяет и устанавливает блокировку по ключу списка.
    // Если загрузка уже выполняется, повторный запрос отклоняется.
    // После завершения загрузки или возникновения ошибки endLoading() снимает блокировку,
    // позволяя при следующем вызове загрузить новую страницу.
    func loadNextPageIfNeeded(
        for item: CarouselItemType
    ) async throws -> NextPageResult {

        let canStart = await pagesCache.beginLoading(item)

        guard canStart else {
            return .invalidState
        }

        do {
            guard let snapshot = await pagesCache.getSnapshot(item) else {
                await pagesCache.endLoading(item)
                return .invalidState
            }

            let currentPage = snapshot.page
            let expectedRevision = snapshot.revision

            guard currentPage.hasMore,
                  let lastSnapshot = currentPage.lastDocumentSnapshot
            else {
                await pagesCache.endLoading(item)
                return .noMore
            }

            let nextPage =
                try await firestoreService.fetchNextLowerPage(
                    for: item,
                    after: lastSnapshot,
                    pageSize: pageSize
                )

            let mergedPage: LowerSectionPage

            // Пустая страница означает конец списка.
            if nextPage.items.isEmpty {
                mergedPage = LowerSectionPage(
                    items: currentPage.items,
                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
                    hasMore: false
                )
            } else {
                mergedPage = LowerSectionPage(
                    items: currentPage.items + nextPage.items,
                    lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
                    hasMore: nextPage.hasMore
                )
            }

            let didSave = await pagesCache.set(
                item,
                page: mergedPage,
                expectedRevision: expectedRevision
            )

            await pagesCache.endLoading(item)

            guard didSave else {
                return .invalidState
            }

            if nextPage.items.isEmpty {
                return .noMore
            }

            return .loaded(page: mergedPage)

        } catch {
            await pagesCache.endLoading(item)
            throw error
        }
    }

    // MARK: - Soft Refresh

    func refreshAll() async -> DropData? {

        let expectedRevision = await pagesCache.currentRevision()

        do {
            async let topTask: TopSectionModel =
                firestoreService.fetchTopSection()

            let topSection = try await topTask

            let firstPage =
                try await firestoreService.fetchInitialLowerPage(
                    for: .droplist,
                    pageSize: pageSize
                )

            guard await pagesCache.replaceTemporaryCache(
                with: CarouselItemType.droplist,
                page: firstPage,
                expectedRevision: expectedRevision
            ) != nil else {
                throw AppInternalError.cacheInvalidated
            }

            return DropData(
                topSection: topSection,
                initialLowerSection: firstPage,
                footerState: .idle
            )

        } catch {
            let _ = errorHandler.handle(
                error: error,
                context:
                    ErrorContext
                    .DropListDataSource_loadInitialDropList_DropListFirestoreService
                    .rawValue
            )

            return nil
        }
    }

    // MARK: - Error Handling

    func handleError(
        _ error: Error
    ) -> String {

        if let serviceError =
            error as? FirestoreGetServiceError {

            let combinedContext =
                "\(serviceError.context.rawValue) | " +
                "\(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"

            return errorHandler.handle(
                error: serviceError.underlying,
                context: combinedContext
            )

        } else {
            return errorHandler.handle(
                error: error,
                context:
                    ErrorContext
                    .DropListDataSource_loadInitialDropList_DropListFirestoreService
                    .rawValue
            )
        }
    }

    // MARK: - Playlist

    func addTrackToPlaylist(
        _ track: MyTrackCloud
    ) async throws {

        guard let userId = userProvider.currentUser()?.uid else {
            let error = AppInternalError.notSignedIn

            let _ = errorHandler.handle(
                error: error,
                context: ErrorContext
                    .DropListDataSource_addTrackToPlaylist_notSignedIn
                    .rawValue
            )

            throw error
        }

        try await firestoreService.addTrackToPlaylist(
            userId: userId,
            track: track
        )
    }
}

// =================================================
// MARK: - DropTop — Cache
// =================================================

extension DropListDataSource {

    func cachedDropTopPage(
        for tag: DropTopTag
    ) async -> LowerSectionPage? {
        await pagesCache.get(tag)
    }
}

// =================================================
// MARK: - DropTop — Initial Fetch
// =================================================

extension DropListDataSource {

    func fetchDropTopPage(
        for tag: DropTopTag
    ) async throws -> LowerSectionPage {

        let expectedRevision = await pagesCache.currentRevision()

        let page = try await firestoreService.fetchInitialDropTopPage(
            for: tag,
            pageSize: dropTopPageSize
        )

        let didSave = await pagesCache.set(
            tag,
            page: page,
            expectedRevision: expectedRevision
        )

        guard didSave else {
            throw AppInternalError.cacheInvalidated
        }

        return page
    }
}

// =================================================
// MARK: - DropTop — Pagination
// =================================================

extension DropListDataSource {

    func loadNextDropTopPageIfNeeded(
        for tag: DropTopTag
    ) async throws -> NextPageResult {

        let canStart = await pagesCache.beginLoading(tag)

        guard canStart else {
            return .invalidState
        }

        do {
            guard let snapshot = await pagesCache.getSnapshot(tag) else {
                await pagesCache.endLoading(tag)
                return .invalidState
            }

            let currentPage = snapshot.page
            let expectedRevision = snapshot.revision

            guard currentPage.hasMore else {
                await pagesCache.endLoading(tag)
                return .noMore
            }

            guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
                await pagesCache.endLoading(tag)
                return .invalidState
            }

            let nextPage = try await firestoreService.fetchNextDropTopPage(
                for: tag,
                after: lastSnapshot,
                pageSize: dropTopPageSize
            )

            let mergedPage: LowerSectionPage

            if nextPage.items.isEmpty {
                mergedPage = LowerSectionPage(
                    items: currentPage.items,
                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
                    hasMore: false
                )
            } else {
                mergedPage = LowerSectionPage(
                    items: currentPage.items + nextPage.items,
                    lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
                    hasMore: nextPage.hasMore
                )
            }

            let didSave = await pagesCache.set(
                tag,
                page: mergedPage,
                expectedRevision: expectedRevision
            )

            await pagesCache.endLoading(tag)

            guard didSave else {
                return .invalidState
            }

            if nextPage.items.isEmpty {
                return .noMore
            }

            return .loaded(page: mergedPage)

        } catch {
            await pagesCache.endLoading(tag)
            throw error
        }
    }
}

// =================================================
// MARK: - Artists
// =================================================

extension DropListDataSource {

    // MARK: - Initial Loading

    func loadInitialArtists() async throws -> LowerSectionPage {

        let item = CarouselItemType.artists

        if let cachedPage = await pagesCache.get(item) {
            return cachedPage
        }

        let expectedRevision = await pagesCache.currentRevision()

        let page = try await firestoreService.fetchInitialLowerPage(
            for: item,
            pageSize: pageSize
        )

        let didSave = await pagesCache.set(
            item,
            page: page,
            expectedRevision: expectedRevision
        )

        guard didSave else {
            throw AppInternalError.cacheInvalidated
        }

        return page
    }

    // MARK: - Pagination

    func loadNextArtistsPage() async throws -> ArtistsPaginationResult {

        let item = CarouselItemType.artists

        guard let snapshot = await pagesCache.getSnapshot(item) else {
            return .cacheMissing
        }

        let currentPage = snapshot.page
        let expectedRevision = snapshot.revision

        guard currentPage.hasMore else {
            return .noMore
        }

        guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
            return .cacheMissing
        }

        let nextPage = try await firestoreService.fetchNextLowerPage(
            for: item,
            after: lastSnapshot,
            pageSize: pageSize
        )

        let updatedPage = LowerSectionPage(
            items: currentPage.items + nextPage.items,
            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
            hasMore: nextPage.hasMore
        )

        let didSave = await pagesCache.set(
            item,
            page: updatedPage,
            expectedRevision: expectedRevision
        )

        guard didSave else {
            return .cacheMissing
        }

        return .loaded(updatedPage)
    }
}












// MARK: - !!!!!! before add new implemintation in PagesCache + DataRefreshStateStore (Revision from cash) !!!!!!!


//// MARK: - DropListDataSource
//
//import Foundation
//import FirebaseFirestore
//
//
//enum NextPageResult {
//
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//
//    let message: String
//}
//
//final class DropListDataSource {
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









//import Foundation
//import FirebaseFirestore
//
//// MARK: - DropListDataSource
//
//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//    let message: String
//}
//
//enum DropListDataSourceError: Error {
//    case cacheInvalidated
//}
//
//final class DropListDataSource {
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
//    /// Оставлен для совместимости с существующими вызовами.
//    /// В новых async-сценариях предпочтительно использовать resetCacheAsync().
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
//        await pagesCache.get(item)
//    }
//
//    // MARK: - Data Refresh State
//
//    /// Обновляет время после успешного initial load / refresh.
//    func markDataUpdated() async {
//        await dataRefreshStateStore.markUpdated()
//    }
//
//    /// Сбрасывает время последнего обновления.
//    func resetDataRefreshState() async {
//        await dataRefreshStateStore.reset()
//    }
//
//    func lastUpdated() async -> Date? {
//        await dataRefreshStateStore.currentLastUpdated()
//    }
//
//    /// Revision временного кэша — единый источник версии данных.
//    func currentDataRevision() async -> Int {
//        await pagesCache.currentRevision()
//    }
//
//    /// Последовательный сброс для retry.
//    func resetForRetry() async {
//        await pagesCache.reset()
//        await dataRefreshStateStore.reset()
//    }
//
//    // MARK: - Initial Load
//
//    func loadInitialDropList(
//        defaultSelectedIndex: Int = 0
//    ) async -> Result<DropData, DropListUserFacingError> {
//
//        let expectedRevision = await pagesCache.currentRevision()
//
//        do {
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
//            guard await pagesCache.replaceTemporaryCache(
//                with: CarouselItemType.droplist,
//                page: firstPage,
//                expectedRevision: expectedRevision
//            ) != nil else {
//                throw DropListDataSourceError.cacheInvalidated
//            }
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
//        let expectedRevision = await pagesCache.currentRevision()
//
//        let firstPage =
//            try await firestoreService.fetchInitialLowerPage(
//                for: item,
//                pageSize: pageSize
//            )
//
//        let didSave = await pagesCache.set(
//            item,
//            page: firstPage,
//            expectedRevision: expectedRevision
//        )
//
//        guard didSave else {
//            throw DropListDataSourceError.cacheInvalidated
//        }
//
//        return firstPage
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        let canStart = await pagesCache.beginLoading(item)
//
//        guard canStart else {
//            return .invalidState
//        }
//
//        do {
//            guard let snapshot = await pagesCache.getSnapshot(item) else {
//                await pagesCache.endLoading(item)
//                return .invalidState
//            }
//
//            let currentPage = snapshot.page
//            let expectedRevision = snapshot.revision
//
//            guard currentPage.hasMore,
//                  let lastSnapshot = currentPage.lastDocumentSnapshot
//            else {
//                await pagesCache.endLoading(item)
//                return .noMore
//            }
//
//            let nextPage =
//                try await firestoreService.fetchNextLowerPage(
//                    for: item,
//                    after: lastSnapshot,
//                    pageSize: pageSize
//                )
//
//            let mergedPage: LowerSectionPage
//
//            if nextPage.items.isEmpty {
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//            } else {
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items + nextPage.items,
//                    lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                    hasMore: nextPage.hasMore
//                )
//            }
//
//            let didSave = await pagesCache.set(
//                item,
//                page: mergedPage,
//                expectedRevision: expectedRevision
//            )
//
//            await pagesCache.endLoading(item)
//
//            guard didSave else {
//                return .invalidState
//            }
//
//            if nextPage.items.isEmpty {
//                return .noMore
//            }
//
//            return .loaded(page: mergedPage)
//
//        } catch {
//            await pagesCache.endLoading(item)
//            throw error
//        }
//    }
//
//    // MARK: - Soft Refresh
//
//    func refreshAll() async -> DropData? {
//
//        let expectedRevision = await pagesCache.currentRevision()
//
//        do {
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
//            guard await pagesCache.replaceTemporaryCache(
//                with: CarouselItemType.droplist,
//                page: firstPage,
//                expectedRevision: expectedRevision
//            ) != nil else {
//                throw DropListDataSourceError.cacheInvalidated
//            }
//
//            return DropData(
//                topSection: topSection,
//                initialLowerSection: firstPage,
//                footerState: .idle
//            )
//
//        } catch {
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
//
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
//
//        let expectedRevision = await pagesCache.currentRevision()
//
//        let page = try await firestoreService.fetchInitialDropTopPage(
//            for: tag,
//            pageSize: dropTopPageSize
//        )
//
//        let didSave = await pagesCache.set(
//            tag,
//            page: page,
//            expectedRevision: expectedRevision
//        )
//
//        guard didSave else {
//            throw DropListDataSourceError.cacheInvalidated
//        }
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
//
//        let canStart = await pagesCache.beginLoading(tag)
//
//        guard canStart else {
//            return .invalidState
//        }
//
//        do {
//            guard let snapshot = await pagesCache.getSnapshot(tag) else {
//                await pagesCache.endLoading(tag)
//                return .invalidState
//            }
//
//            let currentPage = snapshot.page
//            let expectedRevision = snapshot.revision
//
//            guard currentPage.hasMore else {
//                await pagesCache.endLoading(tag)
//                return .noMore
//            }
//
//            guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
//                await pagesCache.endLoading(tag)
//                return .invalidState
//            }
//
//            let nextPage = try await firestoreService.fetchNextDropTopPage(
//                for: tag,
//                after: lastSnapshot,
//                pageSize: dropTopPageSize
//            )
//
//            let mergedPage: LowerSectionPage
//
//            if nextPage.items.isEmpty {
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//            } else {
//                mergedPage = LowerSectionPage(
//                    items: currentPage.items + nextPage.items,
//                    lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                    hasMore: nextPage.hasMore
//                )
//            }
//
//            let didSave = await pagesCache.set(
//                tag,
//                page: mergedPage,
//                expectedRevision: expectedRevision
//            )
//
//            await pagesCache.endLoading(tag)
//
//            guard didSave else {
//                return .invalidState
//            }
//
//            if nextPage.items.isEmpty {
//                return .noMore
//            }
//
//            return .loaded(page: mergedPage)
//
//        } catch {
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
//
//        let item = CarouselItemType.artists
//
//        if let cachedPage = await pagesCache.get(item) {
//            return cachedPage
//        }
//
//        let expectedRevision = await pagesCache.currentRevision()
//
//        let page = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        let didSave = await pagesCache.set(
//            item,
//            page: page,
//            expectedRevision: expectedRevision
//        )
//
//        guard didSave else {
//            throw DropListDataSourceError.cacheInvalidated
//        }
//
//        return page
//    }
//
//    // MARK: - Pagination
//
//    func loadNextArtistsPage() async throws -> ArtistsPaginationResult {
//
//        let item = CarouselItemType.artists
//
//        guard let snapshot = await pagesCache.getSnapshot(item) else {
//            return .cacheMissing
//        }
//
//        let currentPage = snapshot.page
//        let expectedRevision = snapshot.revision
//
//        guard currentPage.hasMore else {
//            return .noMore
//        }
//
//        guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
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
//        let didSave = await pagesCache.set(
//            item,
//            page: updatedPage,
//            expectedRevision: expectedRevision
//        )
//
//        guard didSave else {
//            return .cacheMissing
//        }
//
//        return .loaded(updatedPage)
//    }
//}
//









//Небольшое изменение в DroplistViewModel

//Вместо двух независимых операций:
//dropListDataSource.resetCache()
//
//Task {
//    await dropListDataSource.resetDataRefreshState()
//}

//Используем один последовательный вызов:
//Task {
//    await dropListDataSource.resetForRetry()
//}


//Если после сброса сразу запускается загрузка, она должна выполняться внутри этого же Task, после resetForRetry():
//Task {
//    await dropListDataSource.resetForRetry()
//    await loadInitialDropList()
//}


//Здесь loadInitialDropList() — твой существующий метод ViewModel; если он уже запускает загрузку самостоятельно, второй вызов добавлять не нужно.
//5. Как теперь работает revision
//1. Первая успешная загрузка Droplist
//   
//   replaceTemporaryCache() проверяет старую версию, увеличивает revision, очищает временный кэш и записывает первую страницу.
//2. Успешный refreshAll()
//   
//   Аналогично создаётся новая версия кэша. Старые страницы Artists, DropTop и Tracklist удаляются.
//3. Retry
//   
//   resetForRetry() увеличивает revision и очищает временный кэш.
//4. Запрос Firestore завершился после сброса
//   
//   set(expectedRevision:) отклоняет запись, поскольку версия уже изменилась.
//Важное уточнение: этот механизм защищает именно записи в кэш. Для защиты интерфейса от устаревших ответов по-прежнему нужны твои currentRequestID и проверки revision в ViewModel.
//
//И ещё одна вещь: resetCache() я оставил для совместимости с существующими вызовами, но в новых сценариях используй resetCacheAsync() или resetForRetry(), чтобы не создавать неуправляемые фоновые сбросы.
//
//Моя рекомендация: сначала внедри эти три сущности и проверь компиляцию. Затем отдельно проверим ArtistsViewModel и DropTopViewModel: там важно правильно обработать ситуацию, когда пагинация получает .cacheMissing или .invalidState из-за изменения revision.










//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        // ============================================================
//        // Получаем текущее состояние конкретного списка.
//        //
//        // Для droplistDetails / topDropDetails cacheKey содержит
//        // playlistId, поэтому каждый playlist имеет свой cache.
//        // ============================================================
//
//        guard let currentPage =
//                await pagesCache.get(item)
//        else {
//
//            return .invalidState
//        }
//
//        // ============================================================
//        // Если больше страниц нет — сразу завершаем pagination.
//        // ============================================================
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Получаем следующую страницу.
//        //
//        // Сам DropListFirestoreService определяет,
//        // откуда брать данные в зависимости от item.
//        // ============================================================
//
//        let nextPage =
//            try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//        // ============================================================
//        // Пустая страница = конец списка.
//        // ============================================================
//
//        if nextPage.items.isEmpty {
//
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//
//            await pagesCache.set(
//                item,
//                page: mergedPage
//            )
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Нормальная страница.
//        // ============================================================
//
//        let mergedItems =
//            currentPage.items + nextPage.items
//
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(
//            item,
//            page: mergedPage
//        )
//
//        return .loaded(
//            page: mergedPage
//        )
//    }




//    func loadInitialArtists() async throws -> LowerSectionPage {
//        let item = CarouselItemType.artists
//
//        // Первую страницу всегда загружаем из Firestore,
//        // чтобы не возвращать устаревшие данные из кэша.
//        let page = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(item, page: page)
//
//        return page
//    }


// MARK: - before ArtistsPaginationResult


//extension DropListDataSource {
//
//    // MARK: - Initial Loading
//    func loadInitialArtists() async throws -> LowerSectionPage {
//        let item = CarouselItemType.artists
//
//        // Сначала проверяем общий кэш.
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
//    
//    func loadNextArtistsPage() async throws -> LowerSectionPage? {
//
//        let item = CarouselItemType.artists
//
//        guard let currentPage = await pagesCache.get(item),
//              currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//            // еще сохраняется кейс при котором мы делаем loadNextArtistsPage() а кэша нет
//            // то есть мы обновили экран дроп лист сразу пришли на артист в этот момент версия еще не изменилась и мы не вызывали получения данных с самого начала
//            // но затем версия изменилась и мы делаем loadNextArtistsPage() и попадаем в в блок else и return nil
//            print("loadNextArtistsPage() return nil - - пагинация забокирована")
//            return nil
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
//        return updatedPage
//    }
//}




//    func loadNextArtistsPage() async throws -> LowerSectionPage? {
//
//        let item = CarouselItemType.artists
//
//        guard let currentPage = await pagesCache.get(item),
//              currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//            return nil
//        }
//
//        guard await pagesCache.beginLoading(item) else {
//            return nil
//        }
//
//        do {
//            let nextPage = try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//            let updatedPage = LowerSectionPage(
//                items: currentPage.items + nextPage.items,
//                lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                hasMore: nextPage.hasMore
//            )
//
//            await pagesCache.set(item, page: updatedPage)
//            await pagesCache.endLoading(item)
//
//            return updatedPage
//
//        } catch {
//            await pagesCache.endLoading(item)
//            throw error
//        }
//    }

//    func loadNextArtistsPage() async throws -> LowerSectionPage? {
//        let item = CarouselItemType.artists
//
//        guard let currentPage = await pagesCache.get(item),
//              currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//            return nil
//        }
//
//
//        guard await pagesCache.beginLoading(item) else {
//            return nil
//        }
//
//        defer {
//            Task {
//                await pagesCache.endLoading(item)
//            }
//        }
//
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//
//
//        let updatedPage = LowerSectionPage(
//            items: currentPage.items + nextPage.items,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(item, page: updatedPage)
//
//        return updatedPage
//    }








// Не допускаем повторную загрузку следующей страницы.
// это может быть блоком если при первой загрузки ушли с экрана (убили его)
// затем зашли заново пришли сюда а тут еще с первой попытки бегин лоадинг
// следовательно мы не сможем вызвать подгрузку новых данных
// есть ли в нем смысл???
// если вернет нил что будет во вью модели?



// мы это уже делаем в сервисе но зачем мы это делаем в дроп топ хотя и там мы это тоже делаем в сервисе?
//        // Пустая страница означает конец списка.
//        if nextPage.items.isEmpty {
//            mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//        } else {
//            // Объединяем старые и новые элементы.
//            mergedPage = LowerSectionPage(
//                items: currentPage.items + nextPage.items,
//                lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                hasMore: nextPage.hasMore
//            )
//        }


//    // MARK: - Refresh
//
//    func refreshArtists() async throws -> LowerSectionPage {
//        let item = CarouselItemType.artists
//
//        // Удаляем старую страницу перед повторной загрузкой.
//        await pagesCache.remove(item)
//
//        guard await pagesCache.beginLoading(item) else {
//            throw CancellationError()
//        }
//
//        defer {
//            Task {
//                await pagesCache.endLoading(item)
//            }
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


//        // Не допускаем одновременную загрузку одной страницы.
//        guard await pagesCache.beginLoading(item) else {
//            if let cachedPage = await pagesCache.get(item) {
//                return cachedPage
//            }
//
//            throw CancellationError()
//        }
//
//        defer {
//            Task {
//                await pagesCache.endLoading(item)
//            }
//        }

//// =================================================
//// MARK: - Artists — Pagination
//// =================================================
//
//extension DropListDataSource {
//
//    func loadNextArtistsPageIfNeeded() async throws -> NextPageResult {
//
//        // MARK: - Pagination Lock
//
//        let canStart = await pagesCache.beginLoading(.artists)
//
//        guard canStart else {
//            return .invalidState
//        }
//
//        do {
//            // MARK: - Current Page
//
//            guard let currentPage = await pagesCache.get(.artists) else {
//                await pagesCache.endLoading(.artists)
//                return .invalidState
//            }
//
//            // MARK: - Next Page Validation
//
//            guard
//                currentPage.hasMore,
//                let lastSnapshot = currentPage.lastDocumentSnapshot
//            else {
//                await pagesCache.endLoading(.artists)
//                return .noMore
//            }
//
//            // MARK: - Firestore
//
//            let documentPage = try await firestoreService.fetchArtistsPage(
//                after: lastSnapshot,
//                pageSize: artistsPageSize
//            )
//
//            let nextItems = documentPage.documents.map(\.lowerItem)
//
//            // MARK: - Empty Page
//
//            guard !nextItems.isEmpty else {
//                let updatedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot:
//                        documentPage.lastDocumentSnapshot
//                        ?? currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//
//                await pagesCache.set(.artists, page: updatedPage)
//                await pagesCache.endLoading(.artists)
//
//                return .noMore
//            }
//
//            // MARK: - Merge Pages
//
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items + nextItems,
//                lastDocumentSnapshot: documentPage.lastDocumentSnapshot,
//                hasMore: documentPage.hasMore
//            )
//
//            // MARK: - Save Cache
//
//            await pagesCache.set(.artists, page: mergedPage)
//            await pagesCache.endLoading(.artists)
//
//            return .loaded(page: mergedPage)
//
//        } catch {
//            await pagesCache.endLoading(.artists)
//            throw error
//        }
//    }
//}



//extension DropListDataSource {
//
//    func fetchArtistsPage(
//        after lastSnapshot: DocumentSnapshot?,
//        pageSize: Int
//    ) async throws -> ArtistsPage {
//
//        let page = try await firestoreService.fetchArtistsPage(
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        return ArtistsPage(
//            artists: page.documents.map(\.artist),
//            lastDocumentSnapshot: page.lastDocumentSnapshot,
//            hasMore: page.hasMore
//        )
//    }
//}


//extension DropListDataSource {
//    
//    func fetchArtists() async throws -> [Artist] {
//        
//        let documents = try await firestoreService.fetchArtists()
//        
//        return documents.map(\.artist)
//    }
//}


// MARK: - Instead of `DropTopPage`, use a generic `LowerSectionPage`, and merge `DropTopPagesCache` with `PagesCache`.



//// MARK: - DropListDataSource
//
//import Foundation
//import FirebaseFirestore
//
//
//enum NextDropTopPageResult {
//    case loaded(page: DropTopPage)
//    case noMore
//    case invalidState
//}
//
//enum NextPageResult {
//
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//
//    let message: String
//}
//
//final class DropListDataSource {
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
//    private let dropTopPagesCache = DropTopPagesCache()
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
//        pageSize: Int = 10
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
//        //            resetDropTopCache() ?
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
//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        // ============================================================
//        // Получаем текущее состояние конкретного списка.
//        //
//        // Для droplistDetails / topDropDetails cacheKey содержит
//        // playlistId, поэтому каждый playlist имеет свой cache.
//        // ============================================================
//
//        guard let currentPage =
//                await pagesCache.get(item)
//        else {
//
//            return .invalidState
//        }
//
//        // ============================================================
//        // Если больше страниц нет — сразу завершаем pagination.
//        // ============================================================
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Получаем следующую страницу.
//        //
//        // Сам DropListFirestoreService определяет,
//        // откуда брать данные в зависимости от item.
//        // ============================================================
//
//        let nextPage =
//            try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//        // ============================================================
//        // Пустая страница = конец списка.
//        // ============================================================
//
//        if nextPage.items.isEmpty {
//
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//
//            await pagesCache.set(
//                item,
//                page: mergedPage
//            )
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Нормальная страница.
//        // ============================================================
//
//        let mergedItems =
//            currentPage.items + nextPage.items
//
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(
//            item,
//            page: mergedPage
//        )
//
//        return .loaded(
//            page: mergedPage
//        )
//    }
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
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Cache
//    // =========================================================
//    
//    func cachedDropTopPage(
//        for tag: DropTopTag
//    ) async -> DropTopPage? {
//        
//        await dropTopPagesCache.get(
//            tag.cacheKey
//        )
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Initial Fetch
//    // =========================================================
//    
//    func fetchDropTopPage(
//        for tag: DropTopTag
//    ) async throws -> DropTopPage {
//        
//        let page = try await firestoreService
//            .fetchInitialDropTopPage(
//                for: tag,
//                pageSize: dropTopPageSize
//            )
//        
//        await dropTopPagesCache.set(
//            tag.cacheKey,
//            page: page
//        )
//        
//        return page
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Pagination
//    // =========================================================
//    
//    func loadNextDropTopPageIfNeeded(
//        for tag: DropTopTag
//    ) async throws -> NextDropTopPageResult {
//        
//        let cacheKey = tag.cacheKey
//        
//        // -----------------------------------------------------
//        // Получаем текущую страницу.
//        // -----------------------------------------------------
//        
//        guard let currentPage =
//            await dropTopPagesCache.get(cacheKey)
//        else {
//            return .invalidState
//        }
//        
//        // -----------------------------------------------------
//        // Больше данных нет.
//        // -----------------------------------------------------
//        
//        guard currentPage.hasMore else {
//            return .noMore
//        }
//        
//        // -----------------------------------------------------
//        // Уже идёт pagination этого tag.
//        //
//        // Это защищает от нескольких onAppear
//        // последнего элемента.
//        // -----------------------------------------------------
//        
//        // может это уже избыточно?
//        // мы и так в func loadNextPage() проверяем что бы несколько раз не вызвать loadNextDropTopPageIfNeeded для одного тега?
//        let canStart =
//            await dropTopPagesCache.beginLoading(
//                cacheKey
//            )
//        
//        guard canStart else {
//            return .invalidState
//        }
//        
//        defer {
//            Task {
//                await dropTopPagesCache.endLoading(
//                    cacheKey
//                )
//            }
//        }
//        
//        // -----------------------------------------------------
//        // Нужен последний snapshot.
//        // -----------------------------------------------------
//        
//        guard let lastSnapshot =
//            currentPage.lastDocumentSnapshot
//        else {
//            return .invalidState
//        }
//        
//        // -----------------------------------------------------
//        // Firestore.
//        // -----------------------------------------------------
//        
//        let nextPage =
//            try await firestoreService
//                .fetchNextDropTopPage(
//                    for: tag,
//                    after: lastSnapshot,
//                    pageSize: dropTopPageSize
//                )
//        
//        // -----------------------------------------------------
//        // Если Firestore вернул пустую страницу,
//        // окончательно закрываем pagination.
//        // -----------------------------------------------------
//        
//        if nextPage.items.isEmpty {
//            
//            let finishedPage =
//                DropTopPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot:
//                        currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//            
//            await dropTopPagesCache.set(
//                cacheKey,
//                page: finishedPage
//            )
//            
//            return .noMore
//        }
//        
//        // -----------------------------------------------------
//        // Объединяем старую + новую страницу.
//        // -----------------------------------------------------
//        
//        let mergedItems =
//            currentPage.items + nextPage.items
//        
//        let mergedPage =
//            DropTopPage(
//                items: mergedItems,
//                lastDocumentSnapshot:
//                    nextPage.lastDocumentSnapshot,
//                hasMore:
//                    nextPage.hasMore
//            )
//        
//        // -----------------------------------------------------
//        // Сохраняем объединённую страницу в cache.
//        // -----------------------------------------------------
//        
//        await dropTopPagesCache.set(
//            cacheKey,
//            page: mergedPage
//        )
//        
//        return .loaded(
//            page: mergedPage
//        )
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Reset Cache
//    // =========================================================
//    
//    func resetDropTopCache() async {
//        await dropTopPagesCache.reset()
//    }
//}
//
//
//
//
//
//




// MARK: -  before removing versioning DataRefreshStateStore.


//// MARK: - DropListDataSource
//
//import Foundation
//import FirebaseFirestore
//
//
//enum NextDropTopPageResult {
//    case loaded(page: DropTopPage)
//    case noMore
//    case invalidState
//}
//
//enum NextPageResult {
//
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//
//    let message: String
//}
//
//final class DropListDataSource {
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
//    private let dropTopPagesCache = DropTopPagesCache()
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
//        pageSize: Int = 10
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
//        await pagesCache.get(item.cacheKey)
//    }
//
//    // MARK: - Data Refresh State
//
//    /// Вызывается после успешного initial load / refresh.
//    ///
//    /// Создаёт новую глобальную revision
//    /// и записывает lastUpdated.
//    func markDataUpdated() async {
//
//        await dataRefreshStateStore.markUpdated()
//    }
//
//    /// Полностью сбрасывает состояние актуальности данных.
//    ///
//    /// Используется при ошибке / полном retry.
//    func resetDataRefreshState() async {
//
//        await dataRefreshStateStore.reset()
//    }
//
//    /// Проверяет, видел ли конкретный экран текущую revision.
//    ///
//    /// Если revision изменилась —
//    /// экран должен получить данные из сети.
//    func needsDataRefresh(
//        for item: CarouselItemType
//    ) async -> Bool {
//
//        await dataRefreshStateStore.needsRefresh(
//            for: item.cacheKey
//        )
//    }
//
//    /// Помечает текущую revision
//    /// как просмотренную конкретным экраном.
//    func markDataSeen(
//        for item: CarouselItemType
//    ) async {
//
//        await dataRefreshStateStore.markSeen(
//            for: item.cacheKey
//        )
//    }
//
//    func lastUpdated() async -> Date? {
//
//        await dataRefreshStateStore.currentLastUpdated()
//    }
//
//    func currentRevision() async -> Int {
//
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
//                CarouselItemType.droplist.cacheKey,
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
//            item.cacheKey,
//            page: firstPage
//        )
//
//        return firstPage
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        // ============================================================
//        // Получаем текущее состояние конкретного списка.
//        //
//        // Для droplistDetails / topDropDetails cacheKey содержит
//        // playlistId, поэтому каждый playlist имеет свой cache.
//        // ============================================================
//
//        guard let currentPage =
//                await pagesCache.get(item.cacheKey)
//        else {
//
//            return .invalidState
//        }
//
//        // ============================================================
//        // Если больше страниц нет — сразу завершаем pagination.
//        // ============================================================
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot
//        else {
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Получаем следующую страницу.
//        //
//        // Сам DropListFirestoreService определяет,
//        // откуда брать данные в зависимости от item.
//        // ============================================================
//
//        let nextPage =
//            try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//        // ============================================================
//        // Пустая страница = конец списка.
//        // ============================================================
//
//        if nextPage.items.isEmpty {
//
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//
//            await pagesCache.set(
//                item.cacheKey,
//                page: mergedPage
//            )
//
//            return .noMore
//        }
//
//        // ============================================================
//        // Нормальная страница.
//        // ============================================================
//
//        let mergedItems =
//            currentPage.items + nextPage.items
//
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(
//            item.cacheKey,
//            page: mergedPage
//        )
//
//        return .loaded(
//            page: mergedPage
//        )
//    }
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
//                CarouselItemType.droplist.cacheKey,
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
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Cache
//    // =========================================================
//    
//    func cachedDropTopPage(
//        for tag: DropTopTag
//    ) async -> DropTopPage? {
//        
//        await dropTopPagesCache.get(
//            tag.cacheKey
//        )
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Initial Fetch
//    // =========================================================
//    
//    func fetchDropTopPage(
//        for tag: DropTopTag
//    ) async throws -> DropTopPage {
//        
//        let page = try await firestoreService
//            .fetchInitialDropTopPage(
//                for: tag,
//                pageSize: dropTopPageSize
//            )
//        
//        await dropTopPagesCache.set(
//            tag.cacheKey,
//            page: page
//        )
//        
//        return page
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Pagination
//    // =========================================================
//    
//    func loadNextDropTopPageIfNeeded(
//        for tag: DropTopTag
//    ) async throws -> NextDropTopPageResult {
//        
//        let cacheKey = tag.cacheKey
//        
//        // -----------------------------------------------------
//        // Получаем текущую страницу.
//        // -----------------------------------------------------
//        
//        guard let currentPage =
//            await dropTopPagesCache.get(cacheKey)
//        else {
//            return .invalidState
//        }
//        
//        // -----------------------------------------------------
//        // Больше данных нет.
//        // -----------------------------------------------------
//        
//        guard currentPage.hasMore else {
//            return .noMore
//        }
//        
//        // -----------------------------------------------------
//        // Уже идёт pagination этого tag.
//        //
//        // Это защищает от нескольких onAppear
//        // последнего элемента.
//        // -----------------------------------------------------
//        
//        let canStart =
//            await dropTopPagesCache.beginLoading(
//                cacheKey
//            )
//        
//        guard canStart else {
//            return .invalidState
//        }
//        
//        defer {
//            Task {
//                await dropTopPagesCache.endLoading(
//                    cacheKey
//                )
//            }
//        }
//        
//        // -----------------------------------------------------
//        // Нужен последний snapshot.
//        // -----------------------------------------------------
//        
//        guard let lastSnapshot =
//            currentPage.lastDocumentSnapshot
//        else {
//            return .invalidState
//        }
//        
//        // -----------------------------------------------------
//        // Firestore.
//        // -----------------------------------------------------
//        
//        let nextPage =
//            try await firestoreService
//                .fetchNextDropTopPage(
//                    for: tag,
//                    after: lastSnapshot,
//                    pageSize: dropTopPageSize
//                )
//        
//        // -----------------------------------------------------
//        // Если Firestore вернул пустую страницу,
//        // окончательно закрываем pagination.
//        // -----------------------------------------------------
//        
//        if nextPage.items.isEmpty {
//            
//            let finishedPage =
//                DropTopPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot:
//                        currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//            
//            await dropTopPagesCache.set(
//                cacheKey,
//                page: finishedPage
//            )
//            
//            return .noMore
//        }
//        
//        // -----------------------------------------------------
//        // Объединяем старую + новую страницу.
//        // -----------------------------------------------------
//        
//        let mergedItems =
//            currentPage.items + nextPage.items
//        
//        let mergedPage =
//            DropTopPage(
//                items: mergedItems,
//                lastDocumentSnapshot:
//                    nextPage.lastDocumentSnapshot,
//                hasMore:
//                    nextPage.hasMore
//            )
//        
//        // -----------------------------------------------------
//        // Сохраняем объединённую страницу в cache.
//        // -----------------------------------------------------
//        
//        await dropTopPagesCache.set(
//            cacheKey,
//            page: mergedPage
//        )
//        
//        return .loaded(
//            page: mergedPage
//        )
//    }
//}
//
//extension DropListDataSource {
//    
//    // =========================================================
//    // MARK: DropTop — Reset Cache
//    // =========================================================
//    
//    func resetDropTopCache() async {
//        await dropTopPagesCache.reset()
//    }
//}







// MARK: - befor new CarouselItemType (+ case .droplistDetails + case .topDropDetails)



//import Foundation
//import FirebaseFirestore
//
//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//    let message: String
//}
//
//final class DropListDataSource {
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
//    // MARK: - Data Refresh State
//
//    private let dataRefreshStateStore = DataRefreshStateStore()
//
//    // MARK: - Init
//
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        errorHandler: ErrorDiagnosticsProtocol,
//        alertManager: AlertManager = .shared,
//        pageSize: Int = 10
//    ) {
//        self.firestoreService = firestoreService
//        self.errorHandler = errorHandler
//        self.alertManager = alertManager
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
//    func cachedPage(for item: CarouselItemType) async -> LowerSectionPage? {
//        await pagesCache.get(item.rawValue)
//    }
//
//    // MARK: - Data Refresh State
//
//    /// Вызывается после успешного initial load / refresh.
//    /// Создаёт новую глобальную revision и записывает lastUpdated.
//    func markDataUpdated() async {
//        await dataRefreshStateStore.markUpdated()
//    }
//
//    /// Полностью сбрасывает состояние актуальности данных.
//    /// Используется при ошибке / полном retry.
//    func resetDataRefreshState() async {
//        await dataRefreshStateStore.reset()
//    }
//
//    /// Проверяет, видел ли конкретный экран текущую revision.
//    /// Если revision изменилась — экран должен получить данные из сети.
//    func needsDataRefresh(for item: CarouselItemType) async -> Bool {
//        await dataRefreshStateStore.needsRefresh(
//            for: item.rawValue
//        )
//    }
//
//    /// Помечает текущую revision как просмотренную конкретным экраном.
//    func markDataSeen(for item: CarouselItemType) async {
//        await dataRefreshStateStore.markSeen(
//            for: item.rawValue
//        )
//    }
//
//    func lastUpdated() async -> Date? {
//        await dataRefreshStateStore.currentLastUpdated()
//    }
//
//    func currentRevision() async -> Int {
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
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//
//            let topSection = try await topTask
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: CarouselItemType.droplist,
//                pageSize: pageSize
//            )
//
//            await pagesCache.set(
//                CarouselItemType.droplist.rawValue,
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
//            let message = handleError(error)
//            return .failure(
//                DropListUserFacingError(message: message)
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
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(
//            item.rawValue,
//            page: firstPage
//        )
//
//        return firstPage
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded(
//        for item: CarouselItemType
//    ) async throws -> NextPageResult {
//
//        // ⚠️ Если сюда регулярно попадаем —
//        // pagination может уйти в цикл:
//        // footer → loadNextPage → invalidState → footer → ...
//
//        guard let currentPage = await pagesCache.get(item.rawValue) else {
//            return .invalidState
//        }
//
//        // ⚠️ Если hasMore == true, но lastDocumentSnapshot == nil —
//        // pagination не может продолжиться.
//        // При необходимости здесь можно добавить диагностику.
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            return .noMore
//        }
//
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        // Пустая страница = конец списка.
//
//        if nextPage.items.isEmpty {
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//
//            await pagesCache.set(
//                item.rawValue,
//                page: mergedPage
//            )
//
//            return .noMore
//        }
//
//        // Нормальная страница.
//
//        let mergedItems = currentPage.items + nextPage.items
//
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(
//            item.rawValue,
//            page: mergedPage
//        )
//
//        return .loaded(page: mergedPage)
//    }
//
//    // MARK: - Soft Refresh
//
//    func refreshAll() async -> DropData? {
//
//        do {
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//
//            let topSection = try await topTask
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: CarouselItemType.droplist,
//                pageSize: pageSize
//            )
//
//            await resetCacheAsync()
//
//            await pagesCache.set(
//                CarouselItemType.droplist.rawValue,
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
//            let _ = errorHandler.handle(
//                error: error,
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//
//            return nil
//        }
//    }
//
//    // MARK: - Error Handling
//
//    func handleError(_ error: Error) -> String {
//
//        if let serviceError = error as? FirestoreGetServiceError {
//
//            let combinedContext =
//                "\(serviceError.context.rawValue) | \(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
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
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//        }
//    }
//}
    



// MARK: - before DataRefreshStateStore


//import Foundation
//import FirebaseFirestore
//
//
//
//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//    let message: String
//}
//
//final class DropListDataSource {
//
//    // MARK: - Dependencies
//
//    private let firestoreService: DropListFirestoreServiceProtocol
//    private let errorHandler: ErrorDiagnosticsProtocol
//    private let alertManager: AlertManager
//    private let pageSize: Int
//
//    // MARK: - Cached State (actor)
//    private let pagesCache = PagesCache()
////    private(set) var currentItem: CarouselItem?
//    // Флаг, предотвращающий гонку при пагинации (локальная защита)
////    private var isLoadingNextPageForItem: Set<String> = []
//
//    // MARK: - Init
//
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        errorHandler: ErrorDiagnosticsProtocol,
//        alertManager: AlertManager = .shared,
//        pageSize: Int = 10
//    ) {
//        self.firestoreService = firestoreService
//        self.errorHandler = errorHandler
//        self.alertManager = alertManager
//        self.pageSize = pageSize
//    }
//
//    // MARK: - help methods
//
//    // Сбрасывает весь локальный кэш страниц и состояние пагинации.
//    // Используется при полном сбросе состояния (retry), когда не требуется
//    // ждать завершения операции — initial load всё равно загрузит данные заново.
//    func resetCache() {
//        // синхронный wrapper — для совместимости с существующим кодом
//        Task {
//            await pagesCache.reset()
//        }
////        currentItem = nil
//    }
//
//    // Полностью сбрасывает кэш страниц и состояние пагинации,
//    // гарантируя последовательность выполнения (await).
//    // Используется в refreshAll(), где важно, чтобы кэш был очищен
//    // до записи новых данных — предотвращает гонки и некорректные состояния.
//    func resetCacheAsync() async {
//        await pagesCache.reset()
////        currentItem = nil
//    }
//
//    func cachedPage(for item: CarouselItemType) async -> LowerSectionPage? {
//        return await pagesCache.get(item.rawValue)
//    }
//
//    // MARK: - Public API
//
//    func loadInitialDropList(
//        defaultSelectedIndex: Int = 0
//    ) async -> Result<DropData, DropListUserFacingError> {
//        do {
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//
//            let topSection = try await (topTask)
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: CarouselItemType.droplist,
//                pageSize: pageSize
//            )
//
//            await pagesCache.set(CarouselItemType.droplist.rawValue, page: firstPage)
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
//            let message = handleError(error)
//            return .failure(DropListUserFacingError(message: message))
//        }
//    }
//
//
//    func fetchTracksForTag(_ item: CarouselItemType) async throws -> LowerSectionPage {
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(item.rawValue, page: firstPage)
//        return firstPage
//    }
//
//
//    // Пагинация — возвращаем явный NextPageResult
//    func loadNextPageIfNeeded(for item: CarouselItemType) async throws -> NextPageResult {
//
//        // ⚠️ Диагностика:
//        // Если сюда регулярно попадаем — pagination может уйти в цикл:
//        // footer → loadNextPage → invalidState → footer → loadNextPage...
//        // Логируем item и отсутствие страницы в кэше.
//        guard let currentPage = await pagesCache.get(item.rawValue) else {
//            return .invalidState
//        }
//        // ⚠️ Диагностика:
//        // Если hasMore == true, но lastDocumentSnapshot == nil —
//        // pagination не может продолжиться. Логируем состояние страницы.
//        // При необходимости фиксируем hasMore = false в кэше,
//        // чтобы footer не запускал повторные запросы.
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            return .noMore
//        }
//
//        // Firestore больше НЕ бросает emptyResult при пагинации
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        // Пустая страница = конец списка
//        if nextPage.items.isEmpty {
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//            await pagesCache.set(item.rawValue, page: mergedPage)
//            return .noMore
//        }
//
//        // Нормальная страница
//        let mergedItems = currentPage.items + nextPage.items
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(item.rawValue, page: mergedPage)
//        return .loaded(page: mergedPage)
//    }
//
//    // MARK: - Soft Refresh
//
//    func refreshAll() async -> DropData? {
//        do {
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//
//            let topSection = try await (topTask)
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: CarouselItemType.droplist,
//                pageSize: pageSize
//            )
//
//            await resetCacheAsync()
//
//            await pagesCache.set(CarouselItemType.droplist.rawValue, page: firstPage)
//
//            return DropData(
//                topSection: topSection,
//                initialLowerSection: firstPage,
//                footerState: .idle
//            )
//
//        } catch {
//            // Мягкий refresh — UI не ломаем
//            let _ = errorHandler.handle(
//                error: error,
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//            return nil
//        }
//    }
//
//    // MARK: - Error Handling
//
//    func handleError(_ error: Error) -> String {
//        if let serviceError = error as? FirestoreGetServiceError {
//            let combinedContext =
//            "\(serviceError.context.rawValue) | \(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
//            return errorHandler.handle(
//                error: serviceError.underlying,
//                context: combinedContext
//            )
//        } else {
//            return errorHandler.handle(
//                error: error,
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//        }
//    }
//}


// Смена item в карусели
//    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//        print("item - \(item)")
//        print("item.type- \(item.type)")
//        print("item.type.rawValue - \(item.type.rawValue)")
////        currentItem = item
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(item.id, page: firstPage)
//        return firstPage
//    }


// MARK: - before simple DroplistCompositView


//import Foundation
//import FirebaseFirestore
//
//
//
//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case invalidState
//}
//
//struct DropListUserFacingError: Error {
//    let message: String
//}
//
//final class DropListDataSource {
//
//    // MARK: - Dependencies
//
//    private let firestoreService: DropListFirestoreServiceProtocol
//    private let errorHandler: ErrorDiagnosticsProtocol
//    private let alertManager: AlertManager
//    private let pageSize: Int
//
//    // MARK: - Cached State (actor)
//    private let pagesCache = PagesCache()
//    private(set) var currentItem: CarouselItem?
//    // Флаг, предотвращающий гонку при пагинации (локальная защита)
////    private var isLoadingNextPageForItem: Set<String> = []
//
//    // MARK: - Init
//
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        errorHandler: ErrorDiagnosticsProtocol,
//        alertManager: AlertManager = .shared,
//        pageSize: Int = 10
//    ) {
//        self.firestoreService = firestoreService
//        self.errorHandler = errorHandler
//        self.alertManager = alertManager
//        self.pageSize = pageSize
//    }
//
//    // MARK: - help methods
//
//    // Сбрасывает весь локальный кэш страниц и состояние пагинации.
//    // Используется при полном сбросе состояния (retry), когда не требуется
//    // ждать завершения операции — initial load всё равно загрузит данные заново.
//    func resetCache() {
//        // синхронный wrapper — для совместимости с существующим кодом
//        Task {
//            await pagesCache.reset()
//        }
//        currentItem = nil
//    }
//
//    // Полностью сбрасывает кэш страниц и состояние пагинации,
//    // гарантируя последовательность выполнения (await).
//    // Используется в refreshAll(), где важно, чтобы кэш был очищен
//    // до записи новых данных — предотвращает гонки и некорректные состояния.
//    func resetCacheAsync() async {
//        await pagesCache.reset()
//        currentItem = nil
//    }
//
//    func cachedPage(for item: CarouselItem) async -> LowerSectionPage? {
//        return await pagesCache.get(item.id)
//    }
//
//    // MARK: - Public API
//
//    func loadInitialDropList(
//        defaultSelectedIndex: Int = 0
//    ) async -> Result<DropData, DropListUserFacingError> {
//        do {
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//            async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//            let (topSection, carouselItems) = try await (topTask, carouselTask)
//
//            // Определяем дефолтный item
//            // Гарантируем, что индекс всегда в допустимых пределах массива (0 ... count-1),
//            // чтобы избежать выхода за границы и всегда иметь валидный выбранный элемент.
//            let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//            let selected = carouselItems[index]
//            currentItem = selected
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: selected,
//                pageSize: pageSize
//            )
//
//            await pagesCache.set(selected.id, page: firstPage)
//
//            let dropData = DropData(
//                topSection: topSection,
//                carouselItems: carouselItems,
//                initialLowerSection: firstPage,
//                selectedItem: selected,
//                isLowerSectionLoading: false,
//                footerState: .idle
//            )
//
//            return .success(dropData)
//
//        } catch {
//            let message = handleError(error)
//            return .failure(DropListUserFacingError(message: message))
//        }
//    }
//
//    // Смена item в карусели
//    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//        print("item - \(item)")
//        print("item.type- \(item.type)")
//        print("item.type.rawValue - \(item.type.rawValue)")
//        currentItem = item
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        await pagesCache.set(item.id, page: firstPage)
//        return firstPage
//    }
//
//    // Пагинация — возвращаем явный NextPageResult
//    func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult {
//
//        guard let currentPage = await pagesCache.get(item.id) else {
//            return .invalidState
//        }
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            return .noMore
//        }
//
//        // Firestore больше НЕ бросает emptyResult при пагинации
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        // Пустая страница = конец списка
//        if nextPage.items.isEmpty {
//            let mergedPage = LowerSectionPage(
//                items: currentPage.items,
//                lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                hasMore: false
//            )
//            await pagesCache.set(item.id, page: mergedPage)
//            return .noMore
//        }
//
//        // Нормальная страница
//        let mergedItems = currentPage.items + nextPage.items
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        await pagesCache.set(item.id, page: mergedPage)
//        return .loaded(page: mergedPage)
//    }
//
//    // MARK: - Soft Refresh
//    
//    func refreshAll() async -> DropData? {
//        do {
//            async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//            async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//            let (topSection, carouselItems) = try await (topTask, carouselTask)
//
//            let selectedItem: CarouselItem
//            if let current = currentItem,
//               let matched = carouselItems.first(where: { $0.id == current.id }) {
//                selectedItem = matched
//            } else {
//                guard let first = carouselItems.first else {
//                    let _ = errorHandler.handle(
//                        error: AppInternalError.snapshotIsEmpty,
//                        context: "refreshAll | carouselItems.isEmpty"
//                    )
//                    return nil
//                }
//                selectedItem = first
//            }
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: selectedItem,
//                pageSize: pageSize
//            )
//
//            await resetCacheAsync()
//            currentItem = selectedItem
//            await pagesCache.set(selectedItem.id, page: firstPage)
//
//            return DropData(
//                topSection: topSection,
//                carouselItems: carouselItems,
//                initialLowerSection: firstPage,
//                selectedItem: selectedItem,
//                isLowerSectionLoading: false,
//                footerState: .idle
//            )
//
//        } catch {
//            // Мягкий refresh — UI не ломаем
//            let _ = errorHandler.handle(
//                error: error,
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//            return nil
//        }
//    }
//
//    // MARK: - Error Handling
//
//    func handleError(_ error: Error) -> String {
//        if let serviceError = error as? FirestoreGetServiceError {
//            let combinedContext =
//            "\(serviceError.context.rawValue) | \(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
//            return errorHandler.handle(
//                error: serviceError.underlying,
//                context: combinedContext
//            )
//        } else {
//            return errorHandler.handle(
//                error: error,
//                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//            )
//        }
//    }
//}
//    


// MARK: - before deleted isLoadingNextPageForItem



// case:
//но смотри что может произойти если я конечно не ввел себя в заблуждение! допустим мы вызвали на одном selectedCarouselItem loadNextPage не дождались ответа так как от сервера он еще не пришол и значит func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult еще не завершил свою работу и не вызвал defer { isLoadingNextPageForItem.remove(item.id) } и ушли на овый selectedCarouselItem затем вернулись быстро обратно на первый selectedCarouselItem и снова вызвали там loadNextPage ! и если в   первом вызове func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult еще не завершил свою работу то мы получим if isLoadingNextPageForItem.contains(item.id) {
//            return .alreadyLoading
//        } что приведет к тому что спинер будет крутится и он не остановится когда в первом вызове func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult придеть ответ от сервера потому что requestID уже другой! что скажегь моя мысль верная? или это на столько редкий кейс что можно не переживать ?или как это улучшить ?



//enum NextPageResult {
//    case loaded(page: LowerSectionPage)
//    case noMore
//    case alreadyLoading
//    case invalidState
//}

//func resetCache() {
//    // синхронный wrapper — для совместимости с существующим кодом
//    Task {
//        await pagesCache.reset()
//    }
//    currentItem = nil
//    // возможно isLoadingNextPageForItem будет не нужен
//    isLoadingNextPageForItem.removeAll()
//}

//func resetCacheAsync() async {
//    await pagesCache.reset()
//    currentItem = nil
//    isLoadingNextPageForItem.removeAll()
//}


//func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult {
//
//    // Защита от гонки
//    if isLoadingNextPageForItem.contains(item.id) {
//        return .alreadyLoading
//    }
//
//    guard let currentPage = await pagesCache.get(item.id) else {
//        return .invalidState
//    }
//
//    guard currentPage.hasMore,
//          let lastSnapshot = currentPage.lastDocumentSnapshot else {
//        return .noMore
//    }
//
//    isLoadingNextPageForItem.insert(item.id)
//    defer { isLoadingNextPageForItem.remove(item.id) }
//
//    // Firestore больше НЕ бросает emptyResult при пагинации
//    let nextPage = try await firestoreService.fetchNextLowerPage(
//        for: item,
//        after: lastSnapshot,
//        pageSize: pageSize
//    )
//
//    // Пустая страница = конец списка
//    if nextPage.items.isEmpty {
//        let mergedPage = LowerSectionPage(
//            items: currentPage.items,
//            lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//            hasMore: false
//        )
//        await pagesCache.set(item.id, page: mergedPage)
//        return .noMore
//    }
//
//    // Нормальная страница
//    let mergedItems = currentPage.items + nextPage.items
//    let mergedPage = LowerSectionPage(
//        items: mergedItems,
//        lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//        hasMore: nextPage.hasMore
//    )
//
//    await pagesCache.set(item.id, page: mergedPage)
//    return .loaded(page: mergedPage)
//}


    
    // MARK: - before Query relevance mechanism (Task + currentRequestID + cancellation)
    
    
    
    
//    import Foundation
//    import FirebaseFirestore
//
//    struct DropListUserFacingError: Error {
//        let message: String
//    }
//
//    final class DropListDataSource {
//
//        // MARK: - Dependencies
//
//        private let firestoreService: DropListFirestoreServiceProtocol
//        private let errorHandler: ErrorDiagnosticsProtocol
//        private let alertManager: AlertManager
//        private let pageSize: Int
//        
//        
//        // MARK: - Cached State
//
//        private var lowerPagesCache: [String: LowerSectionPage] = [:]
//        private(set) var currentItem: CarouselItem?
//        // Флаг, предотвращающий гонку при пагинации
//        private var isLoadingNextPageForItem: Set<String> = []
//
//        // MARK: - Init
//
//        init(
//            firestoreService: DropListFirestoreServiceProtocol,
//            errorHandler: ErrorDiagnosticsProtocol,
//            alertManager: AlertManager = .shared,
//            pageSize: Int = 10
//        ) {
//            self.firestoreService = firestoreService
//            self.errorHandler = errorHandler
//            self.alertManager = alertManager
//            self.pageSize = pageSize
//        }
//        
//        
//        
//        // MARK: - help methods
//        
//        func resetCache() {
//            lowerPagesCache.removeAll()
//            currentItem = nil
//            isLoadingNextPageForItem.removeAll()
//        }
//        
//        func cachedPage(for item: CarouselItem) -> LowerSectionPage? {
//            return lowerPagesCache[item.id]
//        }
//
//
//        // MARK: - Public API
//
//        /// Первичная загрузка Droplist:
//        /// - topSections
//        /// - carouselItems
//        /// - первая страница нижней секции
//        func loadInitialDropList(
//            defaultSelectedIndex: Int = 0
//        ) async -> Result<DropData, DropListUserFacingError> {
//            do {
//                async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//                async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//                // Загружаем верхнюю секцию и карусель параллельно
//                let (topSection, carouselItems) = try await (topTask, carouselTask)
//
//                 Определяем дефолтный item
//                 Гарантируем, что индекс всегда в допустимых пределах массива (0 ... count-1),
//                 чтобы избежать выхода за границы и всегда иметь валидный выбранный элемент.
//                let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//                let selected = carouselItems[index]
//                currentItem = selected
//
//                // Загружаем первую страницу нижней секции
//                let firstPage = try await firestoreService.fetchInitialLowerPage(
//                    for: selected,
//                    pageSize: pageSize
//                )
//
//                lowerPagesCache[selected.id] = firstPage
//
//                let dropData = DropData(
//                    topSection: topSection,
//                    carouselItems: carouselItems,
//                    initialLowerSection: firstPage,
//                    selectedItem: selected,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//
//                return .success(dropData)
//
//            } catch {
//                let message = handleError(error)
//                return .failure(DropListUserFacingError(message: message))
//            }
//        }
//        // Смена item в карусели
//        func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//            currentItem = item
//
//            /// Иначе загружаем первую страницу
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: item,
//                pageSize: pageSize
//            )
//
//            /// если в lowerPagesCache произойдет конфликтующая запись по одному [item.id?
//            /// к примеру мы вызвали  selectCarouselItem для одного итема дважды)
//            lowerPagesCache[item.id] = firstPage
//            return firstPage
//        }
//        
//
//        
//        // Пагинация — загрузка следующей страницы
//        func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? {
//            
//            // Защита от гонки: если уже грузим для этого item — выходим
//            if isLoadingNextPageForItem.contains(item.id) {
//                return nil
//            }
//            
//            guard let currentPage = lowerPagesCache[item.id] else {
//                return nil
//            }
//            
//            guard currentPage.hasMore,
//                  let lastSnapshot = currentPage.lastDocumentSnapshot else {
//                return nil
//            }
//            
//            isLoadingNextPageForItem.insert(item.id)
//            defer {
//                isLoadingNextPageForItem.remove(item.id)
//            }
//            
//            let nextPage = try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//            
//            let mergedItems = currentPage.items + nextPage.items
//            
//            let mergedPage = LowerSectionPage(
//                items: mergedItems,
//                lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                hasMore: nextPage.hasMore
//            )
//            
//            lowerPagesCache[item.id] = mergedPage
//            
//            return mergedPage
//        }
//
//
//        
//        // MARK: - Soft Refresh (обновляет три секции, но не ломает UI при ошибке)
//
//        func refreshAll() async -> DropData? {
//            do {
//                // Параллельные запросы (как в Gallery)
//                async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//                async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//                let (topSection, carouselItems) = try await (topTask, carouselTask)
//
//                // Определяем текущий выбранный item
//                let selectedItem: CarouselItem
//                if let current = currentItem,
//                   let matched = carouselItems.first(where: { $0.id == current.id }) {
//                    selectedItem = matched
//                } else {
//                    // fallback — первый элемент
//                    guard let first = carouselItems.first else {
//                        return nil
//                    }
//                    selectedItem = first
//                }
//
//                // Загружаем первую страницу нижней секции
//                let firstPage = try await firestoreService.fetchInitialLowerPage(
//                    for: selectedItem,
//                    pageSize: pageSize
//                )
//
//                resetCache()
//                currentItem = selectedItem
//                lowerPagesCache[selectedItem.id] = firstPage
//
//
//                // Собираем DropData
//                return DropData(
//                    topSection: topSection,
//                    carouselItems: carouselItems,
//                    initialLowerSection: firstPage,
//                    selectedItem: selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//
//            } catch {
//                // Мягкий refresh — UI не ломаем
//                let _ = errorHandler.handle(
//                    error: error,
//                    context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//                )
//                return nil
//            }
//        }
//
//        // MARK: - Error Handling
//
//        func handleError(_ error: Error) -> String {
//            if let serviceError = error as? FirestoreGetServiceError {
//                let combinedContext =
//                "\(serviceError.context.rawValue) | \(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
//                return errorHandler.handle(
//                    error: serviceError.underlying,
//                    context: combinedContext
//                )
//            } else {
//                return errorHandler.handle(
//                    error: error,
//                    context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
//                )
//            }
//        }
//
    
    
    
    
    
    
    

    //    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
    //        currentItem = item
    //
    //        // ИСКУССТВЕННАЯ ЗАДЕРЖКА ДЛЯ ТЕСТА ГОНКИ
    //        try await Task.sleep(nanoseconds: 5_000_000_000) // 5 секунд
    //
    //        // Возвращаем пустую страницу
    //        let page = LowerSectionPage(
    //            items: [],
    //            lastDocumentSnapshot: nil,
    //            hasMore: false
    //        )
    //
    ////        lowerPagesCache[item.id] = page
    //        return page
    //    }

    //    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
    //        currentItem = item
    //
    //        // Считаем количество вызовов для конкретного item.id
    //        count += 1
    //
    //        // Первая загрузка — 10 секунд, вторая — 3 секунды
    //        if count == 1 {
    //            try await Task.sleep(nanoseconds: 15_000_000_000)
    //        } else {
    //            try await Task.sleep(nanoseconds: 3_000_000_000)
    //        }
    //
    //        // Возвращаем пустую страницу
    //        let page = LowerSectionPage(
    //            items: [],
    //            lastDocumentSnapshot: nil,
    //            hasMore: false
    //        )
    //
    ////        lowerPagesCache[item.id] = page
    //        return page
    //    }
    
    
    // MARK: - Trash
    
    
    //    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
    //        currentItem = item
    //
    //        /// Если есть кэш — возвращаем мгновенно
    //        if let cached = lowerPagesCache[item.id] {
    //            print("func selectCarouselItem: return cached for - \(item.id)")
    //            return cached
    //        }
    //
    //        /// Иначе загружаем первую страницу
    //        let firstPage = try await firestoreService.fetchInitialLowerPage(
    //            for: item,
    //            pageSize: pageSize
    //        )
    //
    //        lowerPagesCache[item.id] = firstPage
    //        return firstPage
    //    }
    
    
    
    //        let err = AppInternalError.emptyResult
    //        if let serviceError = err as? AppInternalError {
    //            print("func handleError if let serviceError = error as? AppInternalError ")
    //            return errorHandler.handle(
    //                error: serviceError,
    //                context: "combinedContext"
    //            )
    //        } else {
    //            print("func handleError else")
    //            return errorHandler.handle(
    //                error: err,
    //                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
    //            )
    //        }
    //                let err = PhotoPickerError.iCloudRequired
            //        if let serviceError = err as? PhotoPickerError {
            //            print("func handleError if let serviceError = error as? PhotoPickerError ")
            //            return errorHandler.handle(
            //                error: serviceError,
            //                context: "combinedContext"
            //            )
            //        } else {
            //            print("func handleError else")
            //            return errorHandler.handle(
            //                error: error,
            //                context: ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue
            //            )
            //        }
            
    
//    func handleError(_ error: Error) -> String {
//
//        // 1. FirestoreGetServiceError
//        if let serviceError = error as? FirestoreGetServiceError {
//
//            let underlying = serviceError.underlying
//
//            // 1.1 Swift enum AppInternalError
//            if let appError = underlying as? AppInternalError {
//                let safeError = NSError(
//                    domain: AppInternalError.errorDomain,
//                    code: appError.rawValue,
//                    userInfo: [
//                        NSLocalizedDescriptionKey: appError.errorDescription ?? "AppInternalError"
//
//                    ]
//                )
//
//                let result = errorHandler.handle(
//                    error: safeError,
//                    context: serviceError.context.rawValue
//                )
//                return result
//            }
//
//            // 1.2 underlying is already NSError
//            if let ns = underlying as? NSError {
//
//                let result = errorHandler.handle(
//                    error: ns,
//                    context: serviceError.context.rawValue
//                )
//                return result
//            }
//
//            // 1.3 underlying is some other Error
//            let result = errorHandler.handle(
//                error: underlying,
//                context: serviceError.context.rawValue
//            )
//            return result
//        }
//
//        // 2. Not FirestoreGetServiceError
//        let result = errorHandler.handle(
//            error: error,
//            context: "DropListDataSource"
//        )
//        return result
//    }

//}





//    // Пагинация — загрузка следующей страницы
//    func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? {
//
//        guard let currentPage = lowerPagesCache[item.id] else {
//            /// Нет первой страницы — значит UI вызвал пагинацию слишком рано
//            return nil
//        }
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            /// Больше страниц нет
//            /// Нет курсора — странно, но защищаемся
//            return nil
//        }
//
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//
//        let mergedItems = currentPage.items + nextPage.items
//
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//
//        lowerPagesCache[item.id] = mergedPage
//
//        return mergedPage
//    }


// MARK: - before return DropListUserFacingError


//// MARK: - DropListDataSource
//
//
//import Foundation
//import FirebaseFirestore
//
///// DataSource отвечает за бизнес‑логику загрузки данных для DroplistCompositView:
///// - первичная загрузка (top + carousel + первая страница нижней секции)
///// - пагинация нижней секции
///// - смена item в карусели
///// - кэширование страниц для каждого item
//final class DropListDataSource {
//   
//   // MARK: - Dependencies
//   
//   private let firestoreService: DropListFirestoreServiceProtocol
//   private let pageSize: Int
//   
//   // MARK: - Cached State
//   
//   /// Кэш страниц нижней секции для каждого carouselItem.id
//   private var lowerPagesCache: [String: LowerSectionPage] = [:]
//   
//   /// Текущий выбранный item карусели
//   private(set) var currentItem: CarouselItem?
//   
//   // MARK: - Init
//   
//   init(
//       firestoreService: DropListFirestoreServiceProtocol,
//       pageSize: Int = 20
//   ) {
//       self.firestoreService = firestoreService
//       self.pageSize = pageSize
//   }
//   
//   // MARK: - Public API
//   
//   /// Первичная загрузка:
//   /// - topSections
//   /// - carouselItems
//   /// - первая страница нижней секции для defaultSelectedIndex
//
//    // нужно возвращать result - .success(let dropData) + .failure(let error)
//    // если вернулась .failure(let error) нужно при повторном loadInitialDropList обнулить кэши (lowerPagesCache[selected.id] .. )
//    // на сколько я понимаю firestoreService.fetchTopSections() + firestoreService.fetchCarouselItems() + firestoreService.fetchInitialLowerPage - должны иметь возможность возвращать ошибку !
//    // тогда если хотя бы один из них заканчивает свою работу с ошибкой мы из loadInitialDropList возвращаем .failure(let error) иначе .success(let dropData)
//   func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData {
//       
//       // Загружаем верхнюю секцию и карусель параллельно
//       async let topTask = firestoreService.fetchTopSections()
//       async let carouselTask = firestoreService.fetchCarouselItems()
//       
//       let (topSections, carouselItems) = try await (topTask, carouselTask)
//       
//       guard !carouselItems.isEmpty else {
//           // Если нет элементов карусели — возвращаем пустую структуру
//           let emptyPage = LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//           return DropData(
//               topSections: topSections,
//               carouselItems: carouselItems,
//               initialLowerSection: emptyPage
//           )
//       }
//       
//       // Определяем дефолтный item
//       let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//       let selected = carouselItems[index]
//       currentItem = selected
//       
//       // Загружаем первую страницу нижней секции
//       let firstPage = try await firestoreService.fetchInitialLowerPage(
//           for: selected,
//           pageSize: pageSize
//       )
//       
//       // Кэшируем
//       lowerPagesCache[selected.id] = firstPage
//       
//       return DropData(
//           topSections: topSections,
//           carouselItems: carouselItems,
//           initialLowerSection: firstPage
//       )
//   }
//   
//   /// Смена item в карусели
//   func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//       currentItem = item
//       
//       // Если есть кэш — возвращаем мгновенно
//       if let cached = lowerPagesCache[item.id] {
//           return cached
//       }
//       
//       // Иначе загружаем первую страницу
//       let firstPage = try await firestoreService.fetchInitialLowerPage(
//           for: item,
//           pageSize: pageSize
//       )
//       
//       lowerPagesCache[item.id] = firstPage
//       return firstPage
//   }
//   
//   /// Пагинация — загрузка следующей страницы
//   func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? {
//       
//       guard let currentPage = lowerPagesCache[item.id] else {
//           // Нет первой страницы — значит UI вызвал пагинацию слишком рано
//           return nil
//       }
//       
//       guard currentPage.hasMore else {
//           // Больше страниц нет
//           return nil
//       }
//       
//       guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
//           // Нет курсора — странно, но защищаемся
//           return nil
//       }
//       
//       // Загружаем следующую страницу
//       let nextPage = try await firestoreService.fetchNextLowerPage(
//           for: item,
//           after: lastSnapshot,
//           pageSize: pageSize
//       )
//       
//       // Объединяем
//       let mergedItems = currentPage.items + nextPage.items
//       
//       let mergedPage = LowerSectionPage(
//           items: mergedItems,
//           lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//           hasMore: nextPage.hasMore
//       )
//       
//       // Обновляем кэш
//       lowerPagesCache[item.id] = mergedPage
//       
//       return mergedPage
//   }
//   
//   /// Мягкий refresh (pull‑to‑refresh)
//   /// Обновляет только текущий item
//   func refreshCurrentItem() async throws -> LowerSectionPage {
//       guard let item = currentItem else {
//           throw NSError(domain: "DropListDataSource", code: -1, userInfo: [
//               NSLocalizedDescriptionKey: "No current carousel item selected"
//           ])
//       }
//       
//       let firstPage = try await firestoreService.fetchInitialLowerPage(
//           for: item,
//           pageSize: pageSize
//       )
//       
//       lowerPagesCache[item.id] = firstPage
//       return firstPage
//   }
//}
