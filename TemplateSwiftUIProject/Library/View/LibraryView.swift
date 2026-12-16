//
//  LibraryView.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 21.11.2026.
//


import SwiftUI
import Combine

struct LibraryView: View {

    // MARK: - ViewModel

    @StateObject private var viewModel: LibraryViewModel

    // MARK: - Environment

    @EnvironmentObject private var libraryCoordinator: LibraryCoordinator
    @EnvironmentObject private var viewBuilderService: ViewBuilderService

    // MARK: - Initialization

    init() {
        _viewModel = StateObject(
            wrappedValue: LibraryViewModel(
                alertManager: AlertManager.shared
            )
        )
    }

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $libraryCoordinator.path) {
            viewBuilderService.dropViewBuild(page: .library)
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: DroplistFlow.self) { page in
                    viewBuilderService.dropViewBuild(page: page)
                }
        }
        .sheet(item: $libraryCoordinator.sheet) { sheet in
            viewBuilderService.buildSheet(sheet: sheet)
        }
        .fullScreenCover(item: $libraryCoordinator.fullScreenItem) { cover in
            viewBuilderService.buildCover(cover: cover)
        }
        .onFirstAppear {
            print("onFirstAppear LibraryView")
        }
        .onAppear {
            print("onAppear LibraryView")
        }
        .onDisappear {
            print("onDisappear LibraryView")
        }
    }
}






// MARK: - DropListDataSource

import Foundation
import FirebaseFirestore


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
//final class DropListDataSourceBefore {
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
