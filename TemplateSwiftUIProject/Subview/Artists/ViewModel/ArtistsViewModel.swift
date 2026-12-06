//
//  ArtistsViewModel.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 23.11.2026.
//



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

    // MARK: - Initialization

    init(
        dropListDataSource: DropListDataSource
    ) {
        self.dropListDataSource = dropListDataSource
    }

    // MARK: - Initial Loading

    func fetchArtists() async {
        guard case .loading = viewState else {
            return
        }

        let requestID = UUID()
        currentRequestID = requestID

        do {
            let page = try await dropListDataSource.loadInitialArtists()

            guard currentRequestID == requestID else {
                return
            }

            viewState = .content(page.artists)
            hasMorePages = page.hasMore
            paginationState = .idle

        } catch {
            guard currentRequestID == requestID else {
                return
            }

            viewState = .error
            hasMorePages = false
        }
    }

    // MARK: - Pagination

    func loadNextPageIfNeeded() async {
        guard hasMorePages,
              case .idle = paginationState,
              case .content = viewState
        else {
            return
        }

        await loadNextPage()
    }

    // MARK: - Retry

    func retry() async {
        if case .content = viewState {
            guard case .error = paginationState else {
                return
            }

            paginationState = .idle

            await loadNextPageIfNeeded()

        } else {
            viewState = .loading
            await fetchArtists()
        }
    }

    // MARK: - Private Pagination

    private func loadNextPage() async {
        paginationState = .loading
        paginationAttemptID = UUID()

        do {
            guard let page = try await dropListDataSource.loadNextArtistsPage() else {
                hasMorePages = false
                paginationState = .idle
                return
            }

            viewState = .content(page.artists)
            hasMorePages = page.hasMore
            paginationState = .idle

        } catch {
            paginationState = .error
        }
    }
}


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
