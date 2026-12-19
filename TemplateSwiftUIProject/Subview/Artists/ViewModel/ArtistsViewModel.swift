//
//  ArtistsViewModel.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 23.11.2026.
//


// ============================================================
// MARK: - TODO: Artists Concurrency Testing
// ============================================================
//
// Проверить следующие сценарии конкурентности:
//
// 1. Pagination + Refresh
//    Во время загрузки следующей страницы запускается Refresh.
//    Ожидаемый результат:
//    Старый запрос не записывает данные в обновлённый кэш
//    и не изменяет актуальное состояние UI.
//
// 2. Pagination + Retry
//    Во время пагинации запускается Retry.
//    Ожидаемый результат:
//    Результат старого запроса не применяется к UI.
//
// 3. Pagination + Cache Reset
//    Во время пагинации временный кэш очищается.
//    Ожидаемый результат:
//    Устаревшая запись отклоняется через revision.
//    ViewModel восстанавливает список с первой страницы.
//
// 4. Multiple Retry
//    Пользователь несколько раз запускает Retry.
//    Ожидаемый результат:
//    Только актуальный запрос может изменить состояние UI.
//
// 5. Return to Artists after Refresh
//    Данные обновляются, пока экран Artists закрыт.
//    Ожидаемый результат:
//    При повторном появлении экрана checkForDataUpdates()
//    обнаруживает изменение revision и загружает актуальные данные.
//
// 6. Firestore Error during Pagination
//    Firestore возвращает ошибку при загрузке следующей страницы.
//    Ожидаемый результат:
//    При неизменившейся revision отображается ошибка пагинации.
//    При изменившейся revision загружается актуальная первая страница.
//
// ============================================================


import SwiftUI

// =================================================
// MARK: - Artists View State
// =================================================

enum ArtistsViewState {
    case loading
    case content([Artist])
    case error
}

// =================================================
// MARK: - Artists Pagination State
// =================================================

enum ArtistsPaginationState {
    case idle
    case loading
    case error
}

// =================================================
// MARK: - Artists Pagination Result
// =================================================

enum ArtistsPaginationResult {
    case loaded(LowerSectionPage)
    case noMore
    case cacheMissing
}

// =================================================
// MARK: - Artists ViewModel
// =================================================

@MainActor
final class ArtistsViewModel: ObservableObject {

    // MARK: - Published Properties

    @Published private(set) var viewState: ArtistsViewState = .loading
    @Published private(set) var paginationState: ArtistsPaginationState = .idle
    @Published private(set) var paginationAttemptID = UUID()
    @Published private(set) var hasMorePages = false

    // MARK: - Private Properties

    private let dropListDataSource: DropListDataSource

    private var currentRequestID = UUID()
    private var lastSeenRevision: Int?
    private var isCheckingForUpdates = false

    // MARK: - Initialization

    init(
        dropListDataSource: DropListDataSource
    ) {
        self.dropListDataSource = dropListDataSource
    }

    // =================================================
    // MARK: - Data Updates
    // =================================================

    func checkForDataUpdates() async {
        guard !isCheckingForUpdates else {
            return
        }

        isCheckingForUpdates = true

        defer {
            isCheckingForUpdates = false
        }

        let currentRevision = await dropListDataSource.currentDataRevision()

        guard lastSeenRevision != currentRevision else {
            return
        }

        await reloadArtists(
            revision: currentRevision
        )
    }

    // =================================================
    // MARK: - Initial Loading / Reload
    // =================================================
    
    // Повторно загружает Artists, если revision изменилась
    // во время получения первой страницы.
    //
    // Важно:
    // При обнаружении новой revision метод вызывает сам себя.
    // Это рекурсивный вызов. Если revision будет постоянно изменяться,
    // возможны многократные повторные загрузки и накопление
    // незавершённых асинхронных вызовов.
    //
    // В текущей архитектуре такой сценарий маловероятен.
    // При дальнейшем рефакторинге рассмотреть замену рекурсии
    // на контролируемый цикл while.

    private func reloadArtists(
        revision: Int
    ) async {

        let requestID = UUID()
        currentRequestID = requestID

        viewState = .loading
        paginationState = .idle
        hasMorePages = false

        do {
            let page = try await dropListDataSource.loadInitialArtists()

            guard currentRequestID == requestID else {
                return
            }

            // Проверяем, не изменилась ли ревизия во время загрузки.
            let currentRevision = await dropListDataSource.currentDataRevision()

            guard currentRequestID == requestID else {
                return
            }

            // Если данные обновились, повторно загружаем актуальную страницу.
            guard currentRevision == revision else {
                await reloadArtists(revision: currentRevision)
                return
            }

            viewState = .content(page.artists)
            hasMorePages = page.hasMore
            paginationState = .idle

            // Сохраняем ревизию только после успешной загрузки
            // и подтверждения её актуальности.
            lastSeenRevision = currentRevision

        } catch {
            guard currentRequestID == requestID else {
                return
            }

            viewState = .error
            hasMorePages = false
        }
    }

    // =================================================
    // MARK: - Pagination
    // =================================================

    func loadNextPageIfNeeded() async {
        guard hasMorePages,
              case .idle = paginationState,
              case .content = viewState
        else {
            return
        }

        await loadNextPage()
    }

    // =================================================
    // MARK: - Retry
    // =================================================

    func retry() async {
        if case .content = viewState {
            guard case .error = paginationState else {
                return
            }

            paginationState = .idle

            await loadNextPageIfNeeded()

        } else {
            let currentRevision = await dropListDataSource.currentDataRevision()

            await reloadArtists(
                revision: currentRevision
            )
        }
    }

    
//    Сценарий: старый запрос завершается после очистки кэша
//    1. Пагинация начинается
//       
//       Запрос запоминает generation = 5.
//    2. Обновляется Droplist
//       
//       PagesCache.reset() увеличивает generation до 6 и очищает временный кэш.
//    3. Старый запрос завершается
//       
//       Он пытается сохранить страницу с generation = 5.
//    4. PagesCache отклоняет запись
//       Старая страница не сохранена
//    5. ViewModel получает .cacheMissing
//       
//       Вызывает reloadArtists() и загружает первую страницу.
    // =================================================
    // MARK: - Private Pagination
    // =================================================

    private func loadNextPage() async {
        paginationState = .loading
        paginationAttemptID = UUID()

        // Сохраняем ID до первого await, чтобы обнаружить перезапуск загрузки Artists.
        let requestID = currentRequestID

        // Запоминаем ревизию перед началом пагинации.
        let revisionBefore = await dropListDataSource.currentDataRevision()

        // Если за время получения ревизии началась перезагрузка Artists,
        // прекращаем старую пагинацию.
        guard currentRequestID == requestID else {
            return
        }

        do {
            let result = try await dropListDataSource.loadNextArtistsPage()

            let revisionAfter = await dropListDataSource.currentDataRevision()

            // Не применяем результат, если за время запроса началась новая загрузка.
            guard currentRequestID == requestID else {
                return
            }

            // Если данные обновились во время запроса,
            // вместо результата старой пагинации загружаем первую страницу.
            guard revisionBefore == revisionAfter else {
                await reloadArtists(
                    revision: revisionAfter
                )
                return
            }

            switch result {

            case .loaded(let page):
                viewState = .content(page.artists)
                hasMorePages = page.hasMore
                paginationState = .idle

            case .noMore:
                hasMorePages = false
                paginationState = .idle

            case .cacheMissing:
                // Потеряли страницу с курсором пагинации.
                // Восстанавливаем список с первой страницы.
                await reloadArtists(
                    revision: revisionAfter
                )
            }

        } catch {
            let revisionAfter = await dropListDataSource.currentDataRevision()

            guard currentRequestID == requestID else {
                return
            }

            // Если во время неудачного запроса данные обновились,
            // загружаем актуальную первую страницу вместо показа ошибки.
            guard revisionBefore == revisionAfter else {
                await reloadArtists(
                    revision: revisionAfter
                )
                return
            }

            paginationState = .error
        }
    }
}








//    private func loadNextPage() async {
//        paginationState = .loading
//        paginationAttemptID = UUID()
//
//        // Запоминаем ревизию перед началом пагинации.
//        let revisionBefore = await dropListDataSource.currentDataRevision()
//
//        // Идентификатор позволяет отбросить результат,
//        // если за время запроса началась перезагрузка Artists.
//        let requestID = currentRequestID
//
//        do {
//            let result = try await dropListDataSource.loadNextArtistsPage()
//
//            let revisionAfter = await dropListDataSource.currentDataRevision()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            // Если данные обновились во время запроса,
//            // вместо результата старой пагинации загружаем первую страницу.
//            guard revisionBefore == revisionAfter else {
//                await reloadArtists(
//                    revision: revisionAfter
//                )
//                return
//            }
//
//            switch result {
//
//            case .loaded(let page):
//                viewState = .content(page.artists)
//                hasMorePages = page.hasMore
//                paginationState = .idle
//
//            case .noMore:
//                hasMorePages = false
//                paginationState = .idle
//
//            case .cacheMissing:
//                // Потеряли страницу с курсором пагинации.
//                // Восстанавливаем список с первой страницы.
//                await reloadArtists(
//                    revision: revisionAfter
//                )
//            }
//
//        } catch {
//            let revisionAfter = await dropListDataSource.currentDataRevision()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            // Если во время неудачного запроса данные обновились,
//            // загружаем актуальную первую страницу вместо показа ошибки.
//            guard revisionBefore == revisionAfter else {
//                await reloadArtists(
//                    revision: revisionAfter
//                )
//                return
//            }
//
//            paginationState = .error
//        }
//    }




// MARK: - before ArtistsPaginationResult

//import SwiftUI
//
//// =================================================
//// MARK: - Artists View State
//// =================================================
//
//enum ArtistsViewState {
//    case loading
//    case content([Artist])
//    case error
//}
//
//// =================================================
//// MARK: - Artists Pagination State
//// =================================================
//
//enum ArtistsPaginationState {
//    case idle
//    case loading
//    case error
//}
//
//// =================================================
//// MARK: - Artists ViewModel
//// =================================================
//
//@MainActor
//final class ArtistsViewModel: ObservableObject {
//
//    // MARK: - Published Properties
//
//    @Published private(set) var viewState: ArtistsViewState = .loading
//    @Published private(set) var paginationState: ArtistsPaginationState = .idle
//    @Published private(set) var paginationAttemptID = UUID()
//    @Published private(set) var hasMorePages = false
//
//    // MARK: - Private Properties
//
//    private let dropListDataSource: DropListDataSource
//
//    private var currentRequestID = UUID()
//    private var lastSeenRevision: Int?
//    private var isCheckingForUpdates = false
//
//    // MARK: - Initialization
//
//    init(
//        dropListDataSource: DropListDataSource
//    ) {
//        self.dropListDataSource = dropListDataSource
//    }
//
//    // =================================================
//    // MARK: - Data Updates
//    // =================================================
//
//    func checkForDataUpdates() async {
//
//        guard !isCheckingForUpdates else {
//            return
//        }
//
//        isCheckingForUpdates = true
//
//        defer {
//            isCheckingForUpdates = false
//        }
//
//        let currentRevision = await dropListDataSource.currentDataRevision()
//
//        guard lastSeenRevision != currentRevision else {
//            return
//        }
//
//        await reloadArtists(
//            revision: currentRevision
//        )
//    }
//
//    // =================================================
//    // MARK: - Initial Loading / Reload
//    // =================================================
//
//    private func reloadArtists(
//        revision: Int
//    ) async {
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        viewState = .loading
//        paginationState = .idle
//        hasMorePages = false
//
//        do {
//            let page = try await dropListDataSource.loadInitialArtists()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .content(page.artists)
//            hasMorePages = page.hasMore
//            paginationState = .idle
//
//            // Сохраняем ревизию только после успешной загрузки.
//            lastSeenRevision = revision
//
//        } catch {
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .error
//            hasMorePages = false
//        }
//    }
//
//    // =================================================
//    // MARK: - Pagination
//    // =================================================
//
//    func loadNextPageIfNeeded() async {
//
//        guard hasMorePages,
//              case .idle = paginationState,
//              case .content = viewState
//        else {
//            return
//        }
//
//        await loadNextPage()
//    }
//
//    // =================================================
//    // MARK: - Retry
//    // =================================================
//
//    func retry() async {
//
//        if case .content = viewState {
//
//            guard case .error = paginationState else {
//                return
//            }
//
//            paginationState = .idle
//
//            await loadNextPageIfNeeded()
//
//        } else {
//
//            await checkForDataUpdates()
//        }
//    }
//
//    // =================================================
//    // MARK: - Private Pagination
//    // =================================================
//
//    private func loadNextPage() async {
//
//        paginationState = .loading
//        paginationAttemptID = UUID()
//
//        do {
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                hasMorePages = false
//                paginationState = .idle
//                return
//            }
//
//            viewState = .content(page.artists)
//            hasMorePages = page.hasMore
//            paginationState = .idle
//
//        } catch {
//            paginationState = .error
//        }
//    }
//}
//
//
//
//
//




// MARK: - before revision implemintation




//import SwiftUI
//
//// =================================================
//// MARK: - Artists View State
//// =================================================
//
//enum ArtistsViewState {
//    case loading
//    case content([Artist])
//    case error
//}
//
//// =================================================
//// MARK: - Artists Pagination State
//// =================================================
//
//enum ArtistsPaginationState {
//    case idle
//    case loading
//    case error
//}
//
//// =================================================
//// MARK: - Artists ViewModel
//// =================================================
//
//@MainActor
//final class ArtistsViewModel: ObservableObject {
//
//    // MARK: - Published Properties
//
//    @Published private(set) var viewState: ArtistsViewState = .loading
//
//    @Published private(set) var paginationState: ArtistsPaginationState = .idle
//    
//    @Published private(set) var paginationAttemptID = UUID()
//
//    @Published private(set) var hasMorePages = false
//
//    // MARK: - Private Properties
//
//    private let dropListDataSource: DropListDataSource
//
//    private var currentRequestID = UUID()
//
//    // MARK: - Initialization
//
//    init(
//        dropListDataSource: DropListDataSource
//    ) {
//        self.dropListDataSource = dropListDataSource
//    }
//
//    // MARK: - Initial Loading
//
//    func fetchArtists() async {
//        guard case .loading = viewState else {
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        do {
//            let page = try await dropListDataSource.loadInitialArtists()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .content(page.artists)
//            hasMorePages = page.hasMore
//            paginationState = .idle
//
//        } catch {
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .error
//            hasMorePages = false
//        }
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded() async {
//        guard hasMorePages,
//              case .idle = paginationState,
//              case .content = viewState
//        else {
//            return
//        }
//
//        await loadNextPage()
//    }
//
//    // MARK: - Retry
//
//    func retry() async {
//        if case .content = viewState {
//            guard case .error = paginationState else {
//                return
//            }
//
//            paginationState = .idle
//
//            await loadNextPageIfNeeded()
//
//        } else {
//            viewState = .loading
//            await fetchArtists()
//        }
//    }
//
//    // MARK: - Private Pagination
//
//    private func loadNextPage() async {
//        paginationState = .loading
//        paginationAttemptID = UUID()
//
//        do {
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                hasMorePages = false
//                paginationState = .idle
//                return
//            }
//
//            viewState = .content(page.artists)
//            hasMorePages = page.hasMore
//            paginationState = .idle
//
//        } catch {
//            paginationState = .error
//        }
//    }
//}






















//    func retry() async {
//        print("🔴 RETRY: \(paginationState)")
//
//        if case .content = viewState {
//            guard case .error = paginationState else { return }
//
//            paginationState = .idle
//            print("🟡 RETRY: \(paginationState)")
//
//            await loadNextPageIfNeeded()
//        } else {
//            viewState = .loading
//            await fetchArtists()
//        }
//    }


//    private func loadNextPage() async {
//        paginationState = .loading
//        paginationAttemptID = UUID()
//        print("🟢 LOAD NEXT PAGE: loading")
//
//        do {
//            print("⏳ DELAY START")
//
//            try await Task.sleep(for: .seconds(3))
//
//            print("⏳ DELAY FINISHED")
//
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                hasMorePages = false
//                paginationState = .idle
//                return
//            }
//
//            viewState = .content(page.artists)
//            hasMorePages = page.hasMore
//            paginationState = .idle
//
//        } catch {
//            print("❌ PAGINATION ERROR: \(error)")
//            paginationState = .error
//        }
//    }

// MARK: - before ArtistsPaginationState


//import SwiftUI
//
//// =================================================
//// MARK: - Artists View State
//// =================================================
//
//enum ArtistsViewState {
//    case loading
//    case content([Artist])
//    case error
//}
//
//// =================================================
//// MARK: - Artists ViewModel
//// =================================================
//
//@MainActor
//final class ArtistsViewModel: ObservableObject {
//
//    // MARK: - Published Properties
//
//    @Published private(set) var viewState: ArtistsViewState = .loading
//
//    @Published private(set) var isLoadingNextPage = false
//
//    @Published private(set) var paginationError = false
//
//    // MARK: - Private Properties
//
//    private let dropListDataSource: DropListDataSource
//
//    private var currentRequestID = UUID()
//
//    // MARK: - Initialization
//
//    init(
//        dropListDataSource: DropListDataSource
//    ) {
//        self.dropListDataSource = dropListDataSource
//    }
//
//    // MARK: - Initial Loading
//
//    func fetchArtists() async {
//        guard case .loading = viewState else {
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        do {
//            let page = try await dropListDataSource.loadInitialArtists()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .content(page.artists)
//        } catch {
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .error
//        }
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded() async {
//
//        guard !isLoadingNextPage,
//              !paginationError,
//              case .content = viewState
//        else {
//            return
//        }
//
//        isLoadingNextPage = true
//
//        defer {
//            isLoadingNextPage = false
//        }
//
//        do {
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                return
//            }
//
//            viewState = .content(page.artists)
//
//        } catch {
//            paginationError = true
//        }
//    }
//
//    // MARK: - Retry
//
//    func retry() async {
//        paginationError = false
//
//        if case .content = viewState {
//            await loadNextPageRetry()
//        } else {
//            viewState = .loading
//            await fetchArtists()
//        }
//    }
//
//   
//    private func loadNextPageRetry() async {
//        guard !isLoadingNextPage else {
//            // метод loadNextPageRetry может быть вызван только если ммы нажали retry
//            // и в этом случае isLoadingNextPage уже = false
//            // поэтому данные guard с return это аномальное поведение?
//            return
//        }
//
//        isLoadingNextPage = true
//        paginationError = false
//
//        defer {
//            isLoadingNextPage = false
//        }
//
//        do {
//            // Временная задержка для проверки ProgressView
//                try? await Task.sleep(for: .milliseconds(1000))
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                return
//            }
//
//            viewState = .content(page.artists)
//        } catch {
//            try? await Task.sleep(for: .seconds(2))
////            isLoadingNextPage = false
//            paginationError = true
//        }
//    }
//}
//



//    func loadNextPageIfNeeded(for artist: Artist) async {
//        guard !isLoadingNextPage,
//              !paginationError,
//              case .content(let artists) = viewState,
//              artists.last?.id == artist.id
//        else {
//            return
//        }
//
//        isLoadingNextPage = true
//
//        defer {
//            isLoadingNextPage = false
//        }
//
//        do {
//            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
//                return
//            }
//
//            viewState = .content(page.artists)
//        } catch {
//            paginationError = true
//        }
//    }



//    // MARK: - Refresh
//
//    func refresh() async {
//        guard !isRefreshing else {
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        isRefreshing = true
//        paginationError = false
//
//        defer {
//            isRefreshing = false
//        }
//
//        do {
//            let page = try await dropListDataSource.refreshArtists()
//
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            viewState = .content(page.artists)
//        } catch {
//            guard currentRequestID == requestID else {
//                return
//            }
//
//            // При ошибке обновления сохраняем уже отображаемые данные.
//            if case .content = viewState {
//                return
//            }
//
//            viewState = .error
//        }
//    }



// MARK: - before new implementetion artist

//import SwiftUI
//import FirebaseFirestore
//
//@MainActor
//final class ArtistsViewModel: ObservableObject {
//
//    // MARK: - View State
//
//    enum ViewState: Equatable {
//        case loading
//        case content([Artist])
//        case error(String)
//    }
//
//    @Published private(set) var viewState: ViewState = .loading
//    @Published private(set) var isLoadingNextPage = false
//    @Published private(set) var paginationError: String?
//
//    // MARK: - Dependencies
//
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Pagination
//
//    private let pageSize = 15
//
//    private var lastDocumentSnapshot: DocumentSnapshot?
//    private var hasMore = true
//
//    // MARK: - Initialization
//
//    init(dropListDataSource: DropListDataSource) {
//        self.dropListDataSource = dropListDataSource
//    }
//
//    // MARK: - Initial Loading
//
//    func fetchArtists() async {
//        viewState = .loading
//        paginationError = nil
//        lastDocumentSnapshot = nil
//        hasMore = true
//
//        do {
//            let page = try await dropListDataSource.fetchArtistsPage(
//                after: nil,
//                pageSize: pageSize
//            )
//
//            lastDocumentSnapshot = page.lastDocumentSnapshot
//            hasMore = page.hasMore
//
//            viewState = .content(page.artists)
//
//        } catch {
//            viewState = .error(error.localizedDescription)
//        }
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPage() async {
//        guard
//            !isLoadingNextPage,
//            hasMore,
//            case .content(let currentArtists) = viewState
//        else {
//            return
//        }
//
//        isLoadingNextPage = true
//        paginationError = nil
//
//        defer {
//            isLoadingNextPage = false
//        }
//
//        do {
//            let page = try await dropListDataSource.fetchArtistsPage(
//                after: lastDocumentSnapshot,
//                pageSize: pageSize
//            )
//
//            lastDocumentSnapshot = page.lastDocumentSnapshot
//            hasMore = page.hasMore
//
//            viewState = .content(
//                currentArtists + page.artists
//            )
//
//        } catch {
//            paginationError = error.localizedDescription
//        }
//    }
//
//    // MARK: - Retry
//
//    func retry() async {
//        await fetchArtists()
//    }
//
//    func retryNextPage() async {
//        await loadNextPage()
//    }
//}




//import SwiftUI
//
//@MainActor
//final class ArtistsViewModel: ObservableObject {
//
//    // MARK: - State
//
//    enum ViewState: Equatable {
//
//        case loading
//        case content([Artist])
//        case error(String)
//    }
//
//    @Published private(set) var viewState: ViewState = .loading
//
//    // MARK: - Dependencies
//
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Init
//
//    init(
//        dropListDataSource: DropListDataSource
//    ) {
//        self.dropListDataSource = dropListDataSource
//    }
//
//    // MARK: - Fetch
//
//    func fetchArtists() async {
//
//        viewState = .loading
//
//        do {
//            let artists = try await dropListDataSource.fetchArtists()
//
//            viewState = .content(
//                artists.sorted {
//                    $0.orderIndex < $1.orderIndex
//                }
//            )
//
//        } catch {
//            viewState = .error(
//                error.localizedDescription
//            )
//        }
//    }
//
//    // MARK: - Retry
//
//    func retry() async {
//
//        await fetchArtists()
//    }
//}
