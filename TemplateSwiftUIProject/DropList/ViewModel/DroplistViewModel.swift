//
//  DroplistViewModel.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 20.04.26.
//




// MARK: - global tasks:

// 1. dark mode
// 2. global point color



// MARK: - tasks for Droplist:

// 1. add WebImageView
// 2. bilde UI + adaptive UI
// 3. push to new screen whis topSections + create new screen TopView
// 4. local localize + remoute localize data (for title section на примере books - все локализованные текста должно приходить из cloud firestore(title ..) )
// add PlayerView (если открываем с droplist то в плеере есть весь список если из allTracks или TopView то FullscreenPlayer)



// MARK: - CardView

// реализация добавления треков в директории
// реализация миграции треков в аккаунт YouTubeMusic что бы слушать там как в полноценном плеере.


// MARK: - problem:
// мы нашли решение проверять guard !viewState.isError else { return } но и туту может быть коварная вещь если мы снова сделали ретрай у нас viewState = .loading и тогда в этот момент может проскочить content ! может лучше сделать отдельное состояние
// по хорошему протестировать работу всех сценариев для DroplistViewModel


//
//  РЕКОМЕНДАЦИИ ПО УСТОЙЧИВОЙ АСИНХРОННОЙ АРХИТЕКТУРЕ DROPLIST
//  -----------------------------------------------------------
//
//  Данный блок описывает все необходимые улучшения для устойчивой работы
//  Droplist при одновременных асинхронных вызовах:
//
//  • onSelectCarouselItem
//  • onLoadNextPage
//  • onRefresh
//
//  Цель — устранить гонки, устаревшие ответы (stale responses),
//  визуальные скачки footer, конфликтующие записи в кэш и проблемы с пагинацией.
//
//  -----------------------------------------------------------
//  1. ЯВНЫЙ КОНТРАКТ ПАГИНАЦИИ (ОБЯЗАТЕЛЬНО)
//  -----------------------------------------------------------
//
//  loadNextPageIfNeeded(for:) НЕ должен возвращать Optional.
//  Optional создаёт двусмысленность: nil означает и гонку, и отсутствие страниц,
//  и ошибочное состояние (нет lastSnapshot).
//
//  Нужно заменить на enum:
//
//      enum NextPageResult {
//          case loaded(LowerSectionPage)   // успех
//          case noMore                     // больше страниц нет
//          case alreadyLoading             // запрос уже выполняется
//          case invalidState               // нет lastSnapshot или кэша
//      }
//
//  Это позволит ViewModel корректно управлять footerState:
//  • при alreadyLoading — НЕ сбрасывать .loading
//  • при noMore — скрыть footer (hasMore = false)
//  • при invalidState — безопасно завершить без вечного спиннера
//
//  -----------------------------------------------------------
//  2. ОТМЕНА ЗАДАЧ В didSelectCarouselItem (ОБЯЗАТЕЛЬНО)
//  -----------------------------------------------------------
//
//  При быстром переключении карусели старые ответы могут прийти позже новых.
//  Это приводит к stale‑response: UI показывает данные для старого item.
//
//  Нужно хранить Task и отменять её:
//
//      private var currentSelectionTask: Task<Void, Never>?
//
//      currentSelectionTask?.cancel()
//      currentSelectionTask = Task { ... }
//
//  Проверка requestID остаётся как дополнительная защита.
//
//  -----------------------------------------------------------
//  3. АТОМАРНЫЙ КЭШ ЧЕРЕЗ ACTOR (ОБЯЗАТЕЛЬНО)
//  -----------------------------------------------------------
//
//  lowerPagesCache — обычный словарь, который читается/пишется из разных задач.
//  Это создаёт race conditions при:
//
//  • selectCarouselItem
//  • loadNextPageIfNeeded
//  • refreshAll
//
//  Нужно заменить на actor:
//
//      actor PagesCache {
//          private var cache: [String: LowerSectionPage] = [:]
//          func get(_ id: String) -> LowerSectionPage? { cache[id] }
//          func set(_ id: String, page: LowerSectionPage) { cache[id] = page }
//          func reset() { cache.removeAll() }
//      }
//
//  Это гарантирует отсутствие гонок при работе с кэшем.
//
//  -----------------------------------------------------------
//  4. ПРАВИЛЬНАЯ ОБРАБОТКА ПАГИНАЦИИ В ViewModel
//  -----------------------------------------------------------
//
//  Сейчас при nil ViewModel всегда ставит footerState = .idle,
//  что вызывает визуальный скачок (спиннер исчезает).
//
//  При использовании NextPageResult:
//
//      case .alreadyLoading:
//          // НЕ сбрасываем footerState — просто выходим
//
//      case .noMore:
//          // footer не показывается, hasMore = false
//
//      case .invalidState:
//          // безопасно завершаем без вечного спиннера
//
//  -----------------------------------------------------------
//  5. ПОВЕДЕНИЕ REFRESH (ОБЯЗАТЕЛЬНО)
//  -----------------------------------------------------------
//
//  refreshAll() очищает кэш и пишет новые данные,
//  но параллельные select/pagination могут перезаписать кэш обратно.
//
//  Нужно:
//
//  • отменять ВСЕ текущие selection/pagination задачи перед refresh
//  • затем вызывать resetCache()
//  • затем выполнять refreshAll()
//
//  Это предотвращает конфликтующие записи.
//
//  -----------------------------------------------------------
//  6. ПОЛИТИКА FOOTERSTATE
//  -----------------------------------------------------------
//
//  footerState управляет только внутренним состоянием footer,
//  а его отображение определяется initialLowerSection.hasMore.
//
//  Правила:
//
//  • перед запросом → footerState = .loading
//  • при успехе → footerState = .idle
//  • при alreadyLoading → НЕ менять footerState
//  • при noMore → footer скрывается (hasMore = false)
//  • при ошибке → footerState = .error("…")
//
//  -----------------------------------------------------------
//  7. ЛОГИРОВАНИЕ FIRESTORE КЭША (РЕКОМЕНДУЕТСЯ)
//
//  Firestore по умолчанию использует оффлайн‑кэш:
//
//      Сеть есть → online data
//      Сети нет, но есть кэш → cached data
//      Сети нет и нет кэша → error
//
//  Для отладки:
//
//      print("isFromCache = \(snapshot.metadata.isFromCache)")
//
//  -----------------------------------------------------------
//  8. ИТОГ
//  -----------------------------------------------------------
//
//  Чтобы Droplist работал устойчиво при любых комбинациях вызовов:
//
//  ✔ Ввести NextPageResult вместо Optional
//  ✔ Ввести actor PagesCache для атомарного кэша
//  ✔ Отменять задачи в didSelectCarouselItem
//  ✔ Корректно обрабатывать alreadyLoading в пагинации
//  ✔ При refresh отменять все задачи и очищать кэш
//  ✔ Не сбрасывать footerState при alreadyLoading
//
//  После внедрения этих пунктов Droplist станет устойчивым к:
//
//  • гонкам
//  • устаревшим ответам
//  • конфликтам кэша
//  • визуальным скачкам footer
//  • параллельным вызовам select + refresh + pagination
//
//  -----------------------------------------------------------
//  КОНЕЦ РЕКОМЕНДАЦИЙ
//  -----------------------------------------------------------
//




// MARK: - iOS Memory & App Lifecycle (коротко)
//
// 1. Уход в фон / на домашний экран / блокировка экрана:
//    приложение → Background (несколько секунд) → Suspended (память занята, код не выполняется).
//
// 2. Suspended — НЕ значит "выгружено". Таймера авто-выгрузки НЕТ.
//    Приложение живёт в ОЗУ, пока системе не понадобится память (Memory Pressure / Jetsam),
//    либо пока пользователь сам не свайпнет его в свитчере. Low Power Mode выгружает чаще.
//
// 3. Возврат из Suspended (через свитчер ИЛИ иконку на рабочем столе — без разницы):
//    → открывается ТОТ ЖЕ экран, где остановились. Холодного старта нет.
//
// 4. Если система выгрузила (Not Running):
//    → холодный запуск с начального экрана.
//    → для восстановления состояния используй @SceneStorage / @AppStorage / сохранение на диск.
//
// 5. Background ≠ "код продолжает работать":
//    - applicationDidEnterBackground даёт ~5 сек на завершение дел, потом → Suspended.
//    - В Suspended выполнение кода ПОЛНОСТЬЮ останавливается.
//    - Обычный URLSession-запрос / сложная логика в фоне ОБОРВУТСЯ при уходе в Suspended.
//    - Нужно больше времени:
//        • beginBackgroundTask { } — доп. время (~30 сек, см. backgroundTimeRemaining)
//          для коротких задач: сохранить файл, отправить небольшой запрос.
//        • URLSessionConfiguration.background — длительные загрузки, управляет
//          отдельный системный процесс, продолжается даже в Suspended.
//
// ВЫВОД: не полагайся на то, что приложение останется в памяти.
//         Всегда уметь восстанавливаться после внезапной выгрузки.
//         Длительные операции — только через background URLSession или с явным
//         запросом доп. времени через beginBackgroundTask.








// ============================================================
// MARK: - TODO: Future Concurrency Architecture
// ============================================================
//
// В будущем рассмотреть возможность выделения отдельного слоя
// RequestCoordinator для централизованного управления
// асинхронными запросами и предотвращения гонок между ними.
//
// Основная идея:
//
// Сейчас каждая ViewModel самостоятельно управляет:
// - Запуском и отменой Task.
// - Идентификаторами запросов (requestID).
// - Проверкой актуальности результатов.
// - Защитой состояния экрана от устаревших ответов.
// - Очисткой ссылок на завершившиеся задачи.
//
// При увеличении количества экранов эта логика может
// дублироваться и усложнять ViewModel.
//
// Предполагаемая архитектура:
//
// 1. ViewModel
//    Отвечает за состояние экрана и пользовательские действия.
//    Передаёт асинхронные операции в RequestCoordinator,
//    получает результаты и обновляет UI через @MainActor.
//
// 2. RequestCoordinator (новый общий слой)
//    Централизованно управляет жизненным циклом запросов:
//    - Хранит активные задачи по идентификаторам или группам.
//    - Запускает и отменяет задачи.
//    - Позволяет отменять предыдущий запрос той же группы.
//    - Определяет актуальность результатов через requestID
//      или другой механизм идентификации запросов.
//    - Не позволяет устаревшим операциям изменять состояние UI.
//    - Поддерживает независимые группы запросов, например:
//      pagination, refresh, initialLoad.
//
// 3. DropListDataSource
//    Продолжает отвечать за получение данных, Firestore
//    и управление кэшем. Не занимается состоянием UI.
//
// 4. PagesCache
//    Продолжает самостоятельно защищать целостность кэша
//    через revision. Отмена Task не гарантирует прекращение
//    внешнего сетевого запроса, поэтому защита кэша остаётся
//    необходимой даже при наличии RequestCoordinator.
//
// Важно:
// RequestCoordinator не должен просто скрывать проверки
// внутри другого класса. Он должен централизовать общую
// механику конкурентности и предоставлять ViewModel простой
// интерфейс для безопасного запуска операций.
//
// Предпочтительная технология реализации:
// Swift Concurrency (Task, Actor, @MainActor).
// Не вводить GCD без отдельной необходимости.
//
// Перед внедрением проверить сценарии:
// - Pagination + Refresh.
// - Pagination + Retry.
// - Повторный запуск Pagination.
// - Завершение старого запроса после запуска нового.
// - Возврат результата после отмены Task.
//
// Цель:
// Уменьшить количество повторяющегося кода в ViewModel,
// разделить ответственность между слоями и сделать
// конкурентность предсказуемой во всём приложении.
//
// ============================================================


import Combine
import Foundation

enum DropeState {
    case loading
    case error(String)
    case myTracks([MyTrackCloud])
    case errorList(String)
    case contentList(DropData)
}

// ================================================================
// MARK: - DropeState
// ================================================================

extension DropeState {

    var isError: Bool {
        switch self {
        case .error, .errorList:
            return true

        default:
            return false
        }
    }
}

// ================================================================
// MARK: - DroplistViewModel
// ================================================================

@MainActor
final class DroplistViewModel: ObservableObject {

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

        // Пользовательские треки больше не считаем актуальными.
        playlistUser.reset()

        isDropListLoaded = false
        isRefreshing = false

        viewState = .loading

        // Сначала полностью инвалидируем старый кэш и timestamp.
        // Только после этого запускаем повторную загрузку сессии.
        Task { [weak self] in
            guard let self else {
                return
            }

            await dropListDataSource.resetForRetry()

            sessionManager.retry()
        }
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

        // вот это опасно иначе будет вечный спинер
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
            // PagesCache уже создал новую revision,
            // очистил временный кэш и сохранил первую страницу.
            //
            // Здесь фиксируем только время успешного обновления.

            await dropListDataSource.markDataUpdated()

            // вот это опасно иначе будет вечный спинер
            guard requestID == currentRequestID else {
                return
            }

            viewState = .contentList(dropData)

        case .failure(let userError):

            // Initial load не удался.
            // Состояние актуальности сбрасываем.

            await dropListDataSource.resetDataRefreshState()

            guard requestID == currentRequestID else {
                return
            }

            viewState = .errorList(userError.message)
        }
    }

    // ============================================================
    // MARK: - Retry Initial Load
    // ============================================================

    func retryFetchDataDroplist() {
        currentRequestID = UUID()

        currentPaginationTask?.cancel()
        currentPaginationTask = nil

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
            //
            // PagesCache уже создал новую revision,
            // очистил временный кэш и сохранил первую страницу.
            //
            // Здесь обновляем только timestamp успешного обновления.

            await dropListDataSource.markDataUpdated()

            guard requestID == currentRequestID else {
                return
            }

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
            // defer гарантирует выполнение своего блока при выходе из текущей области выполнения.
            // Обнуляем ссылку только для актуальной задачи,
            // чтобы старая задача не затёрла ссылку на новую.
            defer {
                if requestID == currentRequestID {
                    currentPaginationTask = nil
                }
            }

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

                    guard requestID == currentRequestID else {
                        return
                    }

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









// MARK: - !!!!!! before add new implemintation in PagesCache + DataRefreshStateStore (Revision from cash) !!!!!!!


//import Combine
//import Foundation
//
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
//
//// ================================================================
//// MARK: - DroplistViewModel
//// ================================================================
//
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // ============================================================
//    // MARK: - Published
//    // ============================================================
//
//    @Published var viewState: DropeState = .loading
//
//    // ============================================================
//    // MARK: - Dependencies
//    // ============================================================
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//    private let playlistUser: PlaylistUser
//
//    // ============================================================
//    // MARK: - Internal State
//    // ============================================================
//
//    private var cancellables = Set<AnyCancellable>()
//
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    private var currentRequestID = UUID()
//    private var currentPaginationTask: Task<Void, Never>?
//
//    // 2 часа. (нужно сделать дольше так как в состоянии Suspended - в памяти 5 минут, 5 часов или 5 дней)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//
//    // ============================================================
//    // MARK: - Init
//    // ============================================================
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource,
//        playlistUser: PlaylistUser
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//        self.playlistUser = playlistUser
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print("sessionManager.statePublisher")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // ============================================================
//    // MARK: - Setup
//    // ============================================================
//
//    func setupViewModel() {
//        viewState = .loading
//
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    // ============================================================
//    // MARK: - Retry
//    // ============================================================
//
//    func retry() {
//        currentRequestID = UUID()
//
//        currentPaginationTask?.cancel()
//        currentPaginationTask = nil
//
//        dropListDataSource.resetCache()
//
//        Task {
//            await dropListDataSource.resetDataRefreshState()
//        }
//
//        // Пользовательские треки больше не считаем актуальными.
//        playlistUser.reset()
//
//        isDropListLoaded = false
//        isRefreshing = false
//
//        viewState = .loading
//
//        sessionManager.retry()
//    }
//
//    // ============================================================
//    // MARK: - Initial Load
//    // ============================================================
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist()")
//        guard !isDropListLoaded else {
//            return
//        }
//
//        isDropListLoaded = true
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        guard requestID == currentRequestID else {
//            return
//        }
//
//        guard !viewState.isError else {
//            return
//        }
//
//        switch result {
//
//        case .success(let dropData):
//
//            // Первая успешная загрузка Droplist.
//            //
//            // PlaylistUser уже был заполнен из .myTracks
//            // в handleHomeManagerState.
//            //
//            // Здесь фиксируем актуальность общего состояния данных.
//            await dropListDataSource.markDataUpdated()
//
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//
//            // Initial load не удался.
//            // Состояние актуальности сбрасываем.
//            await dropListDataSource.resetDataRefreshState()
//
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // ============================================================
//    // MARK: - Retry Initial Load
//    // ============================================================
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//
//        Task {
//            await fetchDataDroplist()
//        }
//    }
//
//    // ============================================================
//    // MARK: - Soft Refresh
//    // ============================================================
//
//    func refreshDropList() async {
//
//        guard !isRefreshing else {
//            return
//        }
//
//        isRefreshing = true
//
//        defer {
//            isRefreshing = false
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        // Pagination больше не должна продолжать работать
//        // со старым состоянием после начала refresh.
//        currentPaginationTask?.cancel()
//        currentPaginationTask = nil
//
//        if let newData = await dropListDataSource.refreshAll() {
//
//            guard requestID == currentRequestID else {
//                return
//            }
//
//            guard !viewState.isError else {
//                return
//            }
//
//            // Refresh успешно завершён.
//            // Обновляем timestamp/revision общего состояния.
//            await dropListDataSource.markDataUpdated()
//
//            print("Soft refresh success — UI changed")
//
//            viewState = .contentList(newData)
//
//        } else {
//
//            // Soft refresh failed.
//            //
//            // Старый UI НЕ удаляем.
//            // Пользователь продолжает видеть текущий Droplist.
//            //
//            // Состояние актуальности также НЕ сбрасываем:
//            // неудачный refresh не означает, что уже загруженные
//            // данные внезапно стали невалидными.
//
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//    // ============================================================
//    // MARK: - Auto Refresh
//    // ============================================================
//
//    func checkAndRefreshIfNeeded() async {
//
//        guard let lastUpdated = await dropListDataSource.lastUpdated() else {
//            return
//        }
//
//        let elapsed = Date().timeIntervalSince(lastUpdated)
//
//        guard elapsed > autoRefreshThreshold else {
//            return
//        }
//
//        await refreshDropList()
//    }
//
//    // ============================================================
//    // MARK: - Pagination
//    // ============================================================
//
//    func loadNextPage(for item: CarouselItemType) async {
//
//        guard case .contentList(let currentDropData) = viewState else {
//            return
//        }
//
//        guard currentDropData.initialLowerSection.hasMore else {
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        currentPaginationTask?.cancel()
//
//        guard requestID == currentRequestID else {
//            return
//        }
//
//        guard !viewState.isError else {
//            return
//        }
//
//        viewState = .contentList(
//            DropData(
//                topSection: currentDropData.topSection,
//                initialLowerSection: currentDropData.initialLowerSection,
//                footerState: .loading
//            )
//        )
//
//        currentPaginationTask = Task { @MainActor in
//
//            do {
//                let result = try await dropListDataSource.loadNextPageIfNeeded(
//                    for: item
//                )
//
//                guard requestID == currentRequestID else {
//                    return
//                }
//
//                guard case .contentList(let latestDropData) = viewState else {
//                    return
//                }
//
//                guard !viewState.isError else {
//                    return
//                }
//
//                switch result {
//
//                case .loaded(let mergedPage):
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: mergedPage,
//                            footerState: .idle
//                        )
//                    )
//
//                case .noMore:
//
//                    let cached = await dropListDataSource.cachedPage(
//                        for: item
//                    ) ?? latestDropData.initialLowerSection
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: cached,
//                            footerState: .idle
//                        )
//                    )
//
//                case .invalidState:
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: latestDropData.initialLowerSection,
//                            footerState: .idle
//                        )
//                    )
//                }
//
//            } catch {
//
//                guard requestID == currentRequestID else {
//                    return
//                }
//
//                guard case .contentList(let latestDropData) = viewState else {
//                    return
//                }
//
//                guard !viewState.isError else {
//                    return
//                }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        footerState: .error(Localized.Droplist.CompositView.failedToLoadData)
//                    )
//                )
//            }
//
//            currentPaginationTask = nil
//        }
//    }
//
//    // ============================================================
//    // MARK: - AppSessionManager State
//    // ============================================================
//
//    private func handleHomeManagerState(_ state: DropeState) {
//
//        switch state {
//
//        case .loading:
//
//            viewState = .loading
//
//        case .error(let message):
//
//            // Глобальная ошибка сессии.
//            //
//            // Пользовательские данные больше не считаем актуальными.
//            playlistUser.reset()
//
//            Task {
//                await dropListDataSource.resetDataRefreshState()
//            }
//
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            print(" case .myTracks(let tracks) - \(tracks.count)")
//
//            // ====================================================
//            // PlaylistUser — единый источник истины
//            // ====================================================
//            //
//            // AppSessionManager получил актуальные myTracks.
//            // Передаём их в общий PlaylistUser.
//            //
//            // После этого любой экран, которому передан тот же
//            // PlaylistUser, может проверить:
//            //
//            // playlistUser.contains(videoId:)
//            //
//            // и понять, находится ли трек уже у пользователя.
//            // ====================================================
//
//            playlistUser.setTracks(tracks)
//
//            Task {
//                await fetchDataDroplist()
//            }
//
//        case .contentList, .errorList:
//
//            break
//        }
//    }
//}









// MARK: - before PlaylistUser


//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    private var currentRequestID = UUID()
//    private var currentPaginationTask: Task<Void, Never>? = nil
//
//    // 2 часа.
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
////    private let autoRefreshThreshold: TimeInterval = 15
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print("sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    // MARK: - Retry
//
//    func retry() {
//
//        currentRequestID = UUID()
//
//        dropListDataSource.resetCache()
//
//        Task {
//            await dropListDataSource.resetDataRefreshState()
//        }
//
//        myTracks = []
//        isDropListLoaded = false
//        isRefreshing = false
//
//        currentPaginationTask?.cancel()
//
//        viewState = .loading
//
//        sessionManager.retry()
//    }
//
//    // MARK: - Initial Load
//
//    func fetchDataDroplist() async {
//
//        guard !isDropListLoaded else {
//            return
//        }
//
//        isDropListLoaded = true
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        guard requestID == currentRequestID else {
//            return
//        }
//
//        guard !viewState.isError else {
//            return
//        }
//
//        switch result {
//
//        case .success(let dropData):
//
//            // Первая запись:
//            // создаём revision = 1 и записываем lastUpdated = Date().
//            await dropListDataSource.markDataUpdated()
//
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//
//            // Ошибка initial load — состояние актуальности сбрасываем.
//            await dropListDataSource.resetDataRefreshState()
//
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//
//        viewState = .loading
//        isDropListLoaded = false
//
//        Task {
//            await fetchDataDroplist()
//        }
//    }
//
//    // MARK: - Soft Refresh
//
//    func refreshDropList() async {
//
//        guard !isRefreshing else {
//            return
//        }
//
//        isRefreshing = true
//
//        defer {
//            isRefreshing = false
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        currentPaginationTask?.cancel()
//
//        if let newData = await dropListDataSource.refreshAll() {
//
//            guard requestID == currentRequestID else {
//                return
//            }
//
//            guard !viewState.isError else {
//                return
//            }
//
//            // Новое обновление:
//            // revision увеличивается, lastUpdated = Date().
//            await dropListDataSource.markDataUpdated()
//
//            print("Soft refresh success — UI changed")
//
//            viewState = .contentList(newData)
//
//        } else {
//
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//    // MARK: - Auto Refresh
//
//    func checkAndRefreshIfNeeded() async {
//
//        guard let lastUpdated = await dropListDataSource.lastUpdated() else {
//            return
//        }
//
//        let elapsed = Date().timeIntervalSince(lastUpdated)
//
//        guard elapsed > autoRefreshThreshold else {
//            return
//        }
//
//        await refreshDropList()
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPage(for item: CarouselItemType) async {
//
//        guard case .contentList(let currentDropData) = viewState else {
//            return
//        }
//
//        guard currentDropData.initialLowerSection.hasMore else {
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        currentPaginationTask?.cancel()
//
//        guard requestID == currentRequestID else {
//            return
//        }
//
//        guard !viewState.isError else {
//            return
//        }
//
//        viewState = .contentList(
//            DropData(
//                topSection: currentDropData.topSection,
//                initialLowerSection: currentDropData.initialLowerSection,
//                footerState: .loading
//            )
//        )
//
//        currentPaginationTask = Task { @MainActor in
//
//            do {
//
//                let result = try await dropListDataSource.loadNextPageIfNeeded(
//                    for: item
//                )
//
//                guard requestID == currentRequestID else {
//                    return
//                }
//
//                guard case .contentList(let latestDropData) = viewState else {
//                    return
//                }
//
//                guard !viewState.isError else {
//                    return
//                }
//
//                switch result {
//
//                case .loaded(let mergedPage):
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: mergedPage,
//                            footerState: .idle
//                        )
//                    )
//
//                case .noMore:
//
//                    let cached = await dropListDataSource.cachedPage(
//                        for: item
//                    ) ?? latestDropData.initialLowerSection
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: cached,
//                            footerState: .idle
//                        )
//                    )
//
//                case .invalidState:
//
//                    viewState = .contentList(
//                        DropData(
//                            topSection: latestDropData.topSection,
//                            initialLowerSection: latestDropData.initialLowerSection,
//                            footerState: .idle
//                        )
//                    )
//                }
//
//            } catch {
//
//                guard requestID == currentRequestID else {
//                    return
//                }
//
//                guard case .contentList(let latestDropData) = viewState else {
//                    return
//                }
//
//                guard !viewState.isError else {
//                    return
//                }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        footerState: .error("Не удалось загрузить данные")
//                    )
//                )
//            }
//        }
//    }
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//
//            // Глобальная ошибка:
//            // сбрасываем состояние актуальности данных.
//            Task {
//                await dropListDataSource.resetDataRefreshState()
//            }
//
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//
//            myTracks = tracks
//
//            Task {
//                await fetchDataDroplist()
//            }
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//}




// MARK: - before DataRefreshStateStore


//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    /// Блокирует повторный initial load / Refresh
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    /// Единый токен актуальности для всех асинхронных операций (select, pagination, refresh)
//    private var currentRequestID = UUID()
//
//    /// Текущая задача выбора элемента карусели
////    private var currentSelectionTask: Task<Void, Never>? = nil
//
//    /// Задачи пагинации
//    private var currentPaginationTask: Task<Void, Never>? = nil
//
//    /// Авто‑обновление (как в Gallery)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//    // private let autoRefreshThreshold: TimeInterval = 20 // для тестов
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print("sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//
//        // Обновляем токен актуальности
//        currentRequestID = UUID()
//
//        // Полный сброс состояния Droplist
//        dropListDataSource.resetCache()
//
//        myTracks = []
//        isDropListLoaded = false
//        isRefreshing = false
//        lastUpdated = nil
//
//        // Отменяем все фоновые задачи
////        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist() before guard")
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//        print("func fetchDataDroplist() after guard")
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        // Проверяем, что запрос всё ещё актуален и нет глобальной ошибки (иначе deadlock)
//        guard requestID == currentRequestID else { return }
//        guard !viewState.isError else { return }
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//            resetLastUpdated()
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh (Pull-to-Refresh + Auto Refresh)
//
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        // Новый токен актуальности для refresh
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        // Отменяем все фоновые задачи Droplist
////        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        // Загружаем новые данные
//        if let newData = await dropListDataSource.refreshAll() {
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//
//            lastUpdated = Date()
//            print("Soft refresh success — UI changed")
//            viewState = .contentList(newData)
//        } else {
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//        // else: ничего не делаем, потому что initial load уже был
//    }
//
//
//    // MARK: - loadNextPage
//
//func loadNextPage(for item: CarouselItemType) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else {
//        return
//    }
//
//    let requestID = UUID()
//    currentRequestID = requestID
//
//    currentPaginationTask?.cancel()
//
//    guard requestID == currentRequestID else { return }
//    guard !viewState.isError else { return }
//
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            initialLowerSection: currentDropData.initialLowerSection,
//            footerState: .loading
//        )
//    )
//
//    currentPaginationTask = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            switch result {
//            case .loaded(let mergedPage):
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        initialLowerSection: mergedPage,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore:
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? latestDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        initialLowerSection: cached,
//                        footerState: .idle
//                    )
//                )
//
//            case .invalidState:
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: latestDropData.topSection,
//                    initialLowerSection: latestDropData.initialLowerSection,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//}
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//// можем обновляем токен актуальности - currentRequestID = UUID() вместо проверок case .error в методах
//            resetLastUpdated()
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }   // ВСЕГДА вызываем, но загрузка выполнится только один раз
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//
//}

// MARK: - didSelectCarouselItem


//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap current section")
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//
//        currentSelectionTask?.cancel()
//
//        currentSelectionTask = Task { @MainActor in
//
//            // 1. Проверяем кэш
//            if let cached = await dropListDataSource.cachedPage(for: item) {
//                print("didSelectCarouselItem - let cached = await dropListDataSource.cachedPage(for: item)")
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//                return
//            }
//
//            // 2. Показываем loader
//
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: true,
//                    footerState: .idle
//                )
//            )
//
//            // 3. Загружаем данные
//            do {
//                let page = try await dropListDataSource.selectCarouselItem(item)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                // 🔥 ИСКУССТВЕННАЯ ЗАДЕРЖКА НА 3 СЕКУНДЫ
//                    // 3 секунды = 3_000_000_000 наносекунд
////                try await Task.sleep(nanoseconds: 3_000_000_000)
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: page,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            } catch {
//                let _ = dropListDataSource.handleError(error)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//        }
//    }





// MARK: - last work version GPT


//import Combine
//import Foundation
//
//enum DropeState {
//
//    case loading
//
//    case error(String)
//
//    case myTracks([MyTrackCloud])
//
//    case errorList(String)
//
//    case contentList(DropData)
//}
//
//
//// MARK: - DropeState
//
//extension DropeState {
//
//    var isError: Bool {
//
//        switch self {
//
//        case .error,
//             .errorList:
//            return true
//
//        default:
//            return false
//        }
//    }
//}
//
//
//// MARK: - ViewModel
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//
//    @Published var lastUpdated: Date? = nil
//
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//
//    private let dropListDataSource: DropListDataSource
//
//
//    // MARK: - Internal State
//
//    private var cancellables =
//        Set<AnyCancellable>()
//
//    private(set) var myTracks:
//        [MyTrackCloud] = []
//
//
//    /// Защищает от повторного initial load.
//    private var isDropListLoaded = false
//
//    /// Защищает refresh от параллельного запуска.
//    private var isRefreshing = false
//
//
//    /// Единый token актуальности async-операций.
//    ///
//    /// Любая новая selection / refresh / retry
//    /// инвалидирует старые операции.
//    private var currentRequestID =
//        UUID()
//
//
//    /// Текущая задача выбора вкладки.
//    private var currentSelectionTask:
//        Task<Void, Never>?
//
//
//    /// Текущая задача pagination.
//    private var currentPaginationTask:
//        Task<Void, Never>?
//
//
//    /// Auto refresh threshold.
//    private let autoRefreshThreshold:
//        TimeInterval = 2 * 60 * 60
//
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//
//        self.sessionManager =
//            sessionManager
//
//        self.dropListDataSource =
//            dropListDataSource
//
//
//        sessionManager.statePublisher
//
//            .compactMap { $0 }
//
//            .receive(
//                on: DispatchQueue.main
//            )
//
//            .sink { [weak self] state in
//
//                print(
//                    "sessionManager.statePublisher - \(state)"
//                )
//
//                self?
//                    .handleHomeManagerState(state)
//            }
//
//            .store(
//                in: &cancellables
//            )
//    }
//
//
//    deinit {
//
//        print(
//            "deinit DroplistViewModel"
//        )
//    }
//
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//
//        viewState = .loading
//
//        sessionManager.start()
//
//        sessionManager.observe()
//    }
//
//
//    func setRetryHandler(
//        _ handler: GlobalRetryHandler
//    ) {
//
//        sessionManager.setRetryHandler(
//            handler
//        )
//    }
//
//
//    // MARK: - Global Retry
//
//    func retry() {
//
//        // -------------------------------------------------
//        // Инвалидируем все старые async операции.
//        // -------------------------------------------------
//
//        currentRequestID = UUID()
//
//
//        // -------------------------------------------------
//        // Сбрасываем datasource cache.
//        // -------------------------------------------------
//
//        dropListDataSource.resetCache()
//
//
//        // -------------------------------------------------
//        // Сбрасываем состояние.
//        // -------------------------------------------------
//
//        myTracks = []
//
//        isDropListLoaded = false
//
//        isRefreshing = false
//
//        lastUpdated = nil
//
//
//        // -------------------------------------------------
//        // Отменяем фоновые задачи.
//        // -------------------------------------------------
//
//        currentSelectionTask?.cancel()
//        currentSelectionTask = nil
//
//        currentPaginationTask?.cancel()
//        currentPaginationTask = nil
//
//
//        viewState = .loading
//
//        sessionManager.retry()
//    }
//
//
//    func resetLastUpdated() {
//
//        lastUpdated = nil
//    }
//
//
//    // MARK: - Initial Load
//
//    func fetchDataDroplist() async {
//
//        print(
//            "func fetchDataDroplist() before guard"
//        )
//
//        guard !isDropListLoaded else {
//            return
//        }
//
//        isDropListLoaded = true
//
//        print(
//            "func fetchDataDroplist() after guard"
//        )
//
//
//        let requestID = UUID()
//
//        currentRequestID =
//            requestID
//
//
//        let result =
//            await dropListDataSource
//                .loadInitialDropList()
//
//
//        // -------------------------------------------------
//        // Запрос устарел.
//        // -------------------------------------------------
//
//        guard requestID == currentRequestID else {
//            return
//        }
//
//
//        // -------------------------------------------------
//        // Есть глобальная ошибка.
//        // -------------------------------------------------
//
//        guard !viewState.isError else {
//            return
//        }
//
//
//        switch result {
//
//        case .success(let dropData):
//
//            lastUpdated = Date()
//
//            viewState =
//                .contentList(
//                    dropData
//                )
//
//
//        case .failure(let userError):
//
//            resetLastUpdated()
//
//            viewState =
//                .errorList(
//                    userError.message
//                )
//        }
//    }
//
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//
//        viewState = .loading
//
//        isDropListLoaded = false
//
//
//        Task {
//
//            await fetchDataDroplist()
//        }
//    }
//
//
//    // MARK: - Soft Refresh
//
//    func refreshDropList() async {
//
//        guard !isRefreshing else {
//            return
//        }
//
//        isRefreshing = true
//
//        defer {
//            isRefreshing = false
//        }
//
//
//        // -------------------------------------------------
//        // Новый request invalidates selection/pagination.
//        // -------------------------------------------------
//
//        let requestID = UUID()
//
//        currentRequestID =
//            requestID
//
//
//        currentSelectionTask?.cancel()
//
//        currentPaginationTask?.cancel()
//
//
//        // -------------------------------------------------
//        // Загружаем новые данные.
//        // -------------------------------------------------
//
//        if let newData =
//            await dropListDataSource.refreshAll() {
//
//            guard requestID == currentRequestID else {
//                return
//            }
//
//            guard !viewState.isError else {
//                return
//            }
//
//
//            lastUpdated = Date()
//
//            print(
//                "Soft refresh success — UI changed"
//            )
//
//            viewState =
//                .contentList(
//                    newData
//                )
//
//        } else {
//
//            print(
//                "Soft refresh failed — UI unchanged"
//            )
//        }
//    }
//
//
//    // MARK: - Auto Refresh
//
//    func checkAndRefreshIfNeeded() async {
//
//        guard let lastUpdated else {
//            return
//        }
//
//
//        let elapsed =
//            Date()
//            .timeIntervalSince(
//                lastUpdated
//            )
//
//
//        guard elapsed > autoRefreshThreshold else {
//            return
//        }
//
//
//        await refreshDropList()
//    }
//
//
//    // MARK: - Carousel Selection
//
//    func didSelectCarouselItem(
//        _ item: CarouselItem
//    ) async {
//
//        print(
//            "func didSelectCarouselItem(_ item: CarouselItem) async"
//        )
//
//
//        guard case .contentList(
//            let currentDropData
//        ) = viewState else {
//
//            print(
//                "didSelectCarouselItem: current state is not contentList"
//            )
//
//            return
//        }
//
//
//        // -------------------------------------------------
//        // Новый request ID.
//        //
//        // Любой предыдущий selection становится stale.
//        // -------------------------------------------------
//
//        let requestID = UUID()
//
//        currentRequestID =
//            requestID
//
//
//        // -------------------------------------------------
//        // Отменяем предыдущий selection.
//        // -------------------------------------------------
//
//        currentSelectionTask?.cancel()
//
//
//        currentSelectionTask =
//            Task { @MainActor in
//
//                // =================================================
//                // CASE 1: CACHE HIT
//                // =================================================
//
//                if let cached =
//                    await dropListDataSource
//                        .cachedPage(
//                            for: item
//                        ) {
//
//                    guard
//                        !Task.isCancelled
//                    else {
//                        return
//                    }
//
//                    guard
//                        requestID ==
//                        currentRequestID
//                    else {
//                        return
//                    }
//
//                    guard
//                        !viewState.isError
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Проверяем, что мы всё ещё должны показывать
//                    // именно эту вкладку.
//                    // -------------------------------------------------
//
//                    viewState =
//                        .contentList(
//
//                            DropData(
//
//                                topSection:
//                                    currentDropData.topSection,
//
//                                carouselItems:
//                                    currentDropData.carouselItems,
//
//                                initialLowerSection:
//                                    cached,
//
//                                selectedItem:
//                                    item,
//
//                                isLowerSectionLoading:
//                                    false,
//
//                                footerState:
//                                    .idle
//                            )
//                        )
//
//                    return
//                }
//
//
//                // =================================================
//                // CASE 2: SHOW LOADER
//                // =================================================
//
//                guard
//                    requestID ==
//                    currentRequestID
//                else {
//                    return
//                }
//
//                guard
//                    !viewState.isError
//                else {
//                    return
//                }
//
//
//                viewState =
//                    .contentList(
//
//                        DropData(
//
//                            topSection:
//                                currentDropData.topSection,
//
//                            carouselItems:
//                                currentDropData.carouselItems,
//
//                            // -------------------------------------------------
//                            // ВАЖНО:
//                            //
//                            // Оставляем старый массив во время loading.
//                            // Это позволяет не разрушать root ScrollView.
//                            // -------------------------------------------------
//
//                            initialLowerSection:
//                                currentDropData.initialLowerSection,
//
//                            selectedItem:
//                                item,
//
//                            isLowerSectionLoading:
//                                true,
//
//                            footerState:
//                                .idle
//                        )
//                    )
//
//
//                // =================================================
//                // CASE 3: LOAD DATA
//                // =================================================
//
//                do {
//
//                    let page =
//                        try await
//                        dropListDataSource
//                            .selectCarouselItem(
//                                item
//                            )
//
//
//                    // -------------------------------------------------
//                    // Запрос был отменён.
//                    // -------------------------------------------------
//
//                    guard
//                        !Task.isCancelled
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Пришёл результат старого запроса.
//                    // -------------------------------------------------
//
//                    guard
//                        requestID ==
//                        currentRequestID
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        !viewState.isError
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Проверяем, что текущий экран всё ещё
//                    // должен показывать этот CarouselItem.
//                    // -------------------------------------------------
//
//                    guard
//                        case .contentList(
//                            let latestDropData
//                        ) = viewState
//                    else {
//                        return
//                    }
//
//
//                    // Если пользователь уже переключился
//                    // на другую вкладку — результат игнорируем.
//                    guard
//                        latestDropData.selectedItem.id
//                        == item.id
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Устанавливаем новые данные.
//                    // -------------------------------------------------
//
//                    viewState =
//                        .contentList(
//
//                            DropData(
//
//                                topSection:
//                                    latestDropData.topSection,
//
//                                carouselItems:
//                                    latestDropData.carouselItems,
//
//                                initialLowerSection:
//                                    page,
//
//                                selectedItem:
//                                    item,
//
//                                isLowerSectionLoading:
//                                    false,
//
//                                footerState:
//                                    .idle
//                            )
//                        )
//
//
//                } catch {
//
//                    // -------------------------------------------------
//                    // Task cancellation — не ошибка UI.
//                    // -------------------------------------------------
//
//                    guard
//                        !Task.isCancelled
//                    else {
//                        return
//                    }
//
//
//                    let _ =
//                        dropListDataSource
//                            .handleError(error)
//
//
//                    guard
//                        requestID ==
//                        currentRequestID
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        !viewState.isError
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        case .contentList(
//                            let latestDropData
//                        ) = viewState
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        latestDropData.selectedItem.id
//                        == item.id
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Ошибка конкретной вкладки.
//                    //
//                    // Не переводим весь экран в глобальный error.
//                    // -------------------------------------------------
//
//                    viewState =
//                        .contentList(
//
//                            DropData(
//
//                                topSection:
//                                    latestDropData.topSection,
//
//                                carouselItems:
//                                    latestDropData.carouselItems,
//
//                                initialLowerSection:
//                                    LowerSectionPage(
//
//                                        items: [],
//
//                                        lastDocumentSnapshot:
//                                            nil,
//
//                                        hasMore:
//                                            false
//                                    ),
//
//                                selectedItem:
//                                    item,
//
//                                isLowerSectionLoading:
//                                    false,
//
//                                footerState:
//                                    .idle
//                            )
//                        )
//                }
//            }
//    }
//
//
//    // MARK: - Pagination
//
//    func loadNextPage(
//        for item: CarouselItem
//    ) async {
//
//        guard case .contentList(
//            let currentDropData
//        ) = viewState else {
//            return
//        }
//
//
//        // -------------------------------------------------
//        // CRITICAL:
//        //
//        // Footer старой вкладки не может запустить
//        // pagination для новой вкладки.
//        // -------------------------------------------------
//
//        guard
//            currentDropData.selectedItem.id
//            == item.id
//        else {
//            return
//        }
//
//
//        guard
//            currentDropData
//                .initialLowerSection
//                .hasMore
//        else {
//            return
//        }
//
//
//        // -------------------------------------------------
//        // Новый request.
//        // -------------------------------------------------
//
//        let requestID = UUID()
//
//        currentRequestID =
//            requestID
//
//
//        // -------------------------------------------------
//        // Отменяем старую pagination.
//        // -------------------------------------------------
//
//        currentPaginationTask?.cancel()
//
//
//        guard
//            requestID ==
//            currentRequestID
//        else {
//            return
//        }
//
//
//        guard
//            !viewState.isError
//        else {
//            return
//        }
//
//
//        // -------------------------------------------------
//        // Footer spinner.
//        // -------------------------------------------------
//
//        viewState =
//            .contentList(
//
//                DropData(
//
//                    topSection:
//                        currentDropData.topSection,
//
//                    carouselItems:
//                        currentDropData.carouselItems,
//
//                    initialLowerSection:
//                        currentDropData.initialLowerSection,
//
//                    selectedItem:
//                        currentDropData.selectedItem,
//
//                    isLowerSectionLoading:
//                        false,
//
//                    footerState:
//                        .loading
//                )
//            )
//
//
//        currentPaginationTask =
//            Task { @MainActor in
//
//                do {
//
//                    let result =
//                        try await
//                        dropListDataSource
//                            .loadNextPageIfNeeded(
//                                for: item
//                            )
//
//
//                    // -------------------------------------------------
//                    // Cancellation.
//                    // -------------------------------------------------
//
//                    guard
//                        !Task.isCancelled
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Request stale.
//                    // -------------------------------------------------
//
//                    guard
//                        requestID ==
//                        currentRequestID
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Получаем самое свежее состояние.
//                    // -------------------------------------------------
//
//                    guard
//                        case .contentList(
//                            let latestDropData
//                        ) = viewState
//                    else {
//                        return
//                    }
//
//
//                    // -------------------------------------------------
//                    // Pagination всё ещё относится
//                    // к текущей вкладке?
//                    // -------------------------------------------------
//
//                    guard
//                        latestDropData.selectedItem.id
//                        == item.id
//                    else {
//                        return
//                    }
//
//
//                    switch result {
//
//
//                    // =================================================
//                    // PAGE LOADED
//                    // =================================================
//
//                    case .loaded(
//                        let mergedPage
//                    ):
//
//                        viewState =
//                            .contentList(
//
//                                DropData(
//
//                                    topSection:
//                                        latestDropData.topSection,
//
//                                    carouselItems:
//                                        latestDropData.carouselItems,
//
//                                    initialLowerSection:
//                                        mergedPage,
//
//                                    selectedItem:
//                                        latestDropData.selectedItem,
//
//                                    isLowerSectionLoading:
//                                        false,
//
//                                    footerState:
//                                        .idle
//                                )
//                            )
//
//
//                    // =================================================
//                    // NO MORE
//                    // =================================================
//
//                    case .noMore:
//
//                        let cached =
//                            await
//                            dropListDataSource
//                                .cachedPage(
//                                    for: item
//                                )
//                            ?? latestDropData
//                                .initialLowerSection
//
//
//                        guard
//                            !Task.isCancelled
//                        else {
//                            return
//                        }
//
//
//                        guard
//                            requestID ==
//                            currentRequestID
//                        else {
//                            return
//                        }
//
//
//                        guard
//                            case .contentList(
//                                let finalDropData
//                            ) = viewState
//                        else {
//                            return
//                        }
//
//
//                        guard
//                            finalDropData.selectedItem.id
//                            == item.id
//                        else {
//                            return
//                        }
//
//
//                        viewState =
//                            .contentList(
//
//                                DropData(
//
//                                    topSection:
//                                        finalDropData.topSection,
//
//                                    carouselItems:
//                                        finalDropData.carouselItems,
//
//                                    initialLowerSection:
//                                        cached,
//
//                                    selectedItem:
//                                        finalDropData.selectedItem,
//
//                                    isLowerSectionLoading:
//                                        false,
//
//                                    footerState:
//                                        .idle
//                                )
//                            )
//
//
//                    // =================================================
//                    // INVALID STATE
//                    // =================================================
//
//                    case .invalidState:
//
//                        viewState =
//                            .contentList(
//
//                                DropData(
//
//                                    topSection:
//                                        latestDropData.topSection,
//
//                                    carouselItems:
//                                        latestDropData.carouselItems,
//
//                                    initialLowerSection:
//                                        latestDropData.initialLowerSection,
//
//                                    selectedItem:
//                                        latestDropData.selectedItem,
//
//                                    isLowerSectionLoading:
//                                        false,
//
//                                    footerState:
//                                        .idle
//                                )
//                            )
//                    }
//
//
//                } catch {
//
//                    // -------------------------------------------------
//                    // Cancellation isn't an error.
//                    // -------------------------------------------------
//
//                    guard
//                        !Task.isCancelled
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        requestID ==
//                        currentRequestID
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        case .contentList(
//                            let latestDropData
//                        ) = viewState
//                    else {
//                        return
//                    }
//
//
//                    guard
//                        latestDropData.selectedItem.id
//                        == item.id
//                    else {
//                        return
//                    }
//
//
//                    viewState =
//                        .contentList(
//
//                            DropData(
//
//                                topSection:
//                                    latestDropData.topSection,
//
//                                carouselItems:
//                                    latestDropData.carouselItems,
//
//                                initialLowerSection:
//                                    latestDropData.initialLowerSection,
//
//                                selectedItem:
//                                    latestDropData.selectedItem,
//
//                                isLowerSectionLoading:
//                                    false,
//
//                                footerState:
//                                    .error(
//                                        "Не удалось загрузить данные"
//                                    )
//                            )
//                        )
//                }
//            }
//    }
//
//
//    // MARK: - Session Manager State
//
//    private func handleHomeManagerState(
//        _ state: DropeState
//    ) {
//
//        switch state {
//
//
//        case .loading:
//
//            viewState = .loading
//
//
//        case .error(let message):
//
//            // -------------------------------------------------
//            // Глобальная ошибка должна инвалидировать
//            // все текущие async операции.
//            // -------------------------------------------------
//
//            currentRequestID =
//                UUID()
//
//            currentSelectionTask?.cancel()
//            currentPaginationTask?.cancel()
//
//            resetLastUpdated()
//
//            viewState =
//                .error(message)
//
//
//        case .myTracks(let tracks):
//
//            myTracks = tracks
//
//            // -------------------------------------------------
//            // Можно вызывать всегда.
//            // fetchDataDroplist() сам защищён
//            // isDropListLoaded.
//            // -------------------------------------------------
//
//            Task {
//                await fetchDataDroplist()
//            }
//
//
//        case .contentList,
//             .errorList:
//
//            break
//        }
//    }
//}


// MARK: - before chat GPT


//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    /// Блокирует повторный initial load / Refresh
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    /// Единый токен актуальности для всех асинхронных операций (select, pagination, refresh)
//    private var currentRequestID = UUID()
//
//    /// Текущая задача выбора элемента карусели
//    private var currentSelectionTask: Task<Void, Never>? = nil
//
//    /// Задачи пагинации
//    private var currentPaginationTask: Task<Void, Never>? = nil
//
//    /// Авто‑обновление (как в Gallery)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//    // private let autoRefreshThreshold: TimeInterval = 20 // для тестов
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print("sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        
//        // Обновляем токен актуальности
//        currentRequestID = UUID()
//        
//        // Полный сброс состояния Droplist
//        dropListDataSource.resetCache()
//        
//        myTracks = []
//        isDropListLoaded = false
//        isRefreshing = false
//        lastUpdated = nil
//
//        // Отменяем все фоновые задачи
//        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist() before guard")
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//        print("func fetchDataDroplist() after guard")
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        // Проверяем, что запрос всё ещё актуален и нет глобальной ошибки (иначе deadlock)
//        guard requestID == currentRequestID else { return }
//        guard !viewState.isError else { return }
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//            resetLastUpdated()
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh (Pull-to-Refresh + Auto Refresh)
//
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        // Новый токен актуальности для refresh
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        // Отменяем все фоновые задачи Droplist
//        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        // Загружаем новые данные
//        if let newData = await dropListDataSource.refreshAll() {
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//
//            lastUpdated = Date()
//            print("Soft refresh success — UI changed")
//            viewState = .contentList(newData)
//        } else {
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//        // else: ничего не делаем, потому что initial load уже был
//    }
//    
//    // MARK: - didSelectCarouselItem
//    
//  
//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap current section")
//            return
//        }
//
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        
//        currentSelectionTask?.cancel()
//
//        currentSelectionTask = Task { @MainActor in
//
//            // 1. Проверяем кэш
//            if let cached = await dropListDataSource.cachedPage(for: item) {
//                print("didSelectCarouselItem - let cached = await dropListDataSource.cachedPage(for: item)")
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//                return
//            }
//
//            // 2. Показываем loader
////            LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: currentDropData.initialLowerSection,
//                    selectedItem: item,
//                    isLowerSectionLoading: true,
//                    footerState: .idle
//                )
//            )
//
//            // 3. Загружаем данные
//            do {
//                let page = try await dropListDataSource.selectCarouselItem(item)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                // 🔥 ИСКУССТВЕННАЯ ЗАДЕРЖКА НА 3 СЕКУНДЫ
//                    // 3 секунды = 3_000_000_000 наносекунд
////                try await Task.sleep(nanoseconds: 3_000_000_000)
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: page,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            } catch {
//                let _ = dropListDataSource.handleError(error)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//        }
//    }
//
//    // MARK: - loadNextPage
//    
//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else {
//        return
//    }
//
//    let requestID = UUID()
//    currentRequestID = requestID
//
//    currentPaginationTask?.cancel()
//
//    guard requestID == currentRequestID else { return }
//    guard !viewState.isError else { return }
//    
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//    )
//
//    currentPaginationTask = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            switch result {
//            case .loaded(let mergedPage):
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore:
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? latestDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .invalidState:
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: latestDropData.topSection,
//                    carouselItems: latestDropData.carouselItems,
//                    initialLowerSection: latestDropData.initialLowerSection,
//                    selectedItem: latestDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//}
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//// можем обновляем токен актуальности - currentRequestID = UUID() вместо проверок case .error в методах
//            resetLastUpdated()
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }   // ВСЕГДА вызываем, но загрузка выполнится только один раз
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//
//}
//
//





// MARK: - before deleted isLoadingNextPageForItem

//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else { return }
//
//    // Новый токен актуальности
//    let requestID = UUID()
//    currentRequestID = requestID
//
//    // Отменяем предыдущую пагинацию
//    currentPaginationTask?.cancel()
//
//    guard requestID == currentRequestID else { return }
//    guard !viewState.isError else { return }
//    
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//    )
//
//    currentPaginationTask = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            switch result {
//            case .loaded(let mergedPage):
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore:
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? latestDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .alreadyLoading:
//                return
//
//            case .invalidState:
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: latestDropData.topSection,
//                    carouselItems: latestDropData.carouselItems,
//                    initialLowerSection: latestDropData.initialLowerSection,
//                    selectedItem: latestDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//}



// MARK: - before Query relevance mechanism (Task + currentRequestID + cancellation)



//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    /// Блокирует повторный initial load / Refresh
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    private var currentSelectionRequestID = UUID()
//
//    /// Авто‑обновление (как в Gallery)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//    // private let autoRefreshThreshold: TimeInterval = 20 // для тестов
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print(" sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        // currentSelectionRequestID = UUID() ?
//        // isRefreshing = false ?
//        dropListDataSource.resetCache()
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist() before guard")
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//        print("func fetchDataDroplist() after guard")
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh (Pull-to-Refresh + Auto Refresh)
//
//    // вопрос может ли быть кейс при котором мы вызовем refreshDropList()
//    // то есть после .success(let dropData) мы получаем case .error(let error): на DroplistContentView
//    // сможем ли мы вызвать рефреш потянув от хедара (будет ли в памяти находиться DroplistCompositView?)
//    // может стоит обнулять lastUpdated = nil как только к нам приходит case .error(let error): на DroplistContentView
//    // потому что если мы уйдем из таба и придем снова отработает .onAppear и func checkAndRefreshIfNeeded()
//    // и если lastUpdated не nil а мы при этом потеряли авторизацию то мы сразу поймаем еще одну ошибку в dropListDataSource.refreshAll()
//    // нарушив правила CloudFirestore
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        if let newData = await dropListDataSource.refreshAll() {
//            lastUpdated = Date()
//            print("Soft refresh success — UI changed")
//            print(newData)
//            viewState = .contentList(newData)
//        } else {
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//
//
//    // MARK: - Auto Refresh
//
//    // при case .error(let error): на DroplistContentView когда у нас успешно был вызван viewState = .contentList(dropData) до этого
//    // нужно lastUpdated = nil сразу же иначе при переходе из одной табы в другую мы вызовим .onAppear и придет ошибка dropListDataSource.refreshAll() но она не ломает UI но лог в консоль админу упадет!
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//        // else: ничего не делаем, потому что initial load уже был
//    }
//
//
//    // MARK: - didSelectCarouselItem
//
//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap currrent section")
//            return
//        }
//
//        // Создаём новый токен запроса
//        let requestID = UUID()
//        currentSelectionRequestID = requestID
//
//        // 1. Проверяем кэш
//        if let cached = dropListDataSource.cachedPage(for: item) {
//            // Проверяем, что запрос всё ещё актуален
//            guard requestID == currentSelectionRequestID else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: cached,
//                    selectedItem: item,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//            )
//            return
//        }
//
//
//        // 2. Кэша нет → показываем loader
//        viewState = .contentList(
//            DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                selectedItem: item,
//                isLowerSectionLoading: true,
//                footerState: .idle
//            )
//        )
//
//        // 3. Грузим данные
//        do {
//            let page = try await dropListDataSource.selectCarouselItem(item)
//
//            // Проверяем, что это всё ещё актуальный запрос
//            guard requestID == currentSelectionRequestID else {
//                print("⚠️ stale response for \(item.id), ignoring")
//                return
//            }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: page,
//                    selectedItem: item,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//            )
//
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//
//            // Проверяем актуальность
//            guard requestID == currentSelectionRequestID else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//            )
//        }
//    }
//
//    // MARK: - loadNextPage
//
//    / ВАЖНО: Тонкий момент поведения пагинации.
//    /
//    / DropListDataSource.loadNextPageIfNeeded(for:) может вернуть nil по трём причинам:
//    / 1) уже идёт загрузка для этого item (гонка вызовов)
//    / 2) больше нечего загружать (hasMore == false)
//    / 3) некорректное состояние данных (например, отсутствует lastSnapshot)
//    /
//    / Мы НЕ можем трактовать nil как «ничего не делать», иначе footerState останется .loading,
//    / и спиннер будет крутиться вечно (особенно в случаях №2 и №3).
//    /
//    / Поэтому при nil мы всегда переводим footerState в .idle — это безопасное и продакшен‑корректное поведение:
//    / • при гонке (№1) — первый запрос всё равно завершится и обновит данные (то есть если второй запрос вернет ответ nil раньше чем первый вернет данные/ошибку)
//    / • при отсутствии страниц (№2) — footer исчезнет, UI не зависнет
//    / • при ошибочном состоянии (№3) — UI не застрянет в бесконечной загрузке
//    /
//    / Такое поведение используется в большинстве продакшен‑приложений (YouTube, Instagram, TikTok),
//    / где исчезновение спиннера при повторном скролле считается нормой и не ухудшает UX.
//
//
//    func loadNextPage(for item: CarouselItem) async {
//
////                print("DroplistViewModel: func loadNextPage")
////                guard case .contentList(let currentDropData) = viewState else { return }
////
////                // если больше нечего грузить — выходим
////                guard currentDropData.initialLowerSection.hasMore else { return }
////
////                // ставим footer в состояние загрузки
////                let loadingDropData = DropData(
////                    topSection: currentDropData.topSection,
////                    carouselItems: currentDropData.carouselItems,
////                    initialLowerSection: currentDropData.initialLowerSection,
////                    selectedItem: currentDropData.selectedItem,
////                    isLowerSectionLoading: false,
////                    footerState: .loading
////                )
////                viewState = .contentList(loadingDropData)
////                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
////                    let errorDropData = DropData(
////                        topSection: currentDropData.topSection,
////                        carouselItems: currentDropData.carouselItems,
////                        initialLowerSection: currentDropData.initialLowerSection,
////                        selectedItem: currentDropData.selectedItem,
////                        isLowerSectionLoading: false,
////                        footerState: .error("Не удалось загрузить данные")
////                    )
////
////                    self.viewState = .contentList(errorDropData)
////                }
//
//        guard case .contentList(let currentDropData) = viewState else { return }
//
//        // если больше нечего грузить — выходим
//        guard currentDropData.initialLowerSection.hasMore else { return }
//
//        // ставим footer в состояние загрузки
//        let loadingDropData = DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//        viewState = .contentList(loadingDropData)
//
//        do {
//            // DataSource сам защищает от гонок и сам делает merge
//            if let mergedPage = try await dropListDataSource.loadNextPageIfNeeded(for: item) {
//
//                let newDropData = DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: mergedPage,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//
//                viewState = .contentList(newDropData)
//
//            } else {
//                // DataSource вернул nil → либо гонка, либо нечего грузить
//                let newDropData = DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: currentDropData.initialLowerSection,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//                viewState = .contentList(newDropData)
//            }
//
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//
//            let errorDropData = DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: currentDropData.initialLowerSection,
//                selectedItem: currentDropData.selectedItem,
//                isLowerSectionLoading: false,
//                footerState: .error("Не удалось загрузить данные")
//            )
//
//            viewState = .contentList(errorDropData)
//        }
//    }
//
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//            resetLastUpdated()
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }   // ВСЕГДА вызываем, но загрузка выполнится только один раз
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//}


// MARK: - bild DroplistDataSource and DroplistFirestoreService

// решение проблемы (делаем запрос на loadNextPage и получаем snapshot.isEmpty -> error -> view try agayn -> а по факту просто больше нет данных)

// 0. обязательно добавить AppInternalError case snapshotIsEmpty + case docsIsEmpty что бы возвращать их с контекстом а то у нас сейчас на все случаи snapshot.documents.isEmpty и docs.isEmpty ошибка AppInternalError.resultisEmpty

// 1. проверять в DroplistFirestoreService (func fetchPlaylistsPage + func fetchTracksPage) в (snapshot.documents.isEmpty и docs.isEmpty (не нужно тут сразу возвращаем error)  на всякий случай так как если при func fetchNextLowerPage у нас в методах func fetchPlaylistsPage + func fetchTracksPage) мы не сможем преобраховать не один объект к модели лучше показать что все ок но тогда мы никода больше не сможем подгрузить новые данные пока не сделаем рефреш! лучше не делать такой проверки в docs.isEmpty)на if lastSnapshot != nil и return [] иначе error
// во всех остальных методах (func fetchTopSection() + func fetchCarouselItems() ) проверок в (snapshot.documents.isEmpty и docs.isEmpty) на lastSnapshot != nil не делаем и возвращаем error! потому что если данных нет то для нас это критично и нужно логировать с контекстом и сообщать пользователю!
/// if snapshot.documents.isEmpty { if lastSnapshot != nil { continuation.resume( returning: LowerSectionPage(items: [],lastDocumentSnapshot: nil, hasMore: false) )
/// и тогда нам  нужно в DroplistDataSource.func loadNextPageIfNeeded проверять documents.isEmpty и возвращать return .noMore(itemId: item.id)
/// а в DroplistDataSource.func loadInitialDropList оставить как есть и не делать проверок documents.isEmpty так как мы не передаем lastSnapshot


// 2. во всех методах DroplistFirestoreService (func fetchPlaylistsPage + func fetchTracksPage)  возвращать в snapshot.documents.isEmpty пустой [] и затем в DroplistDataSource уже во всех DroplistDataSource.func loadNextPageIfNeeded + DroplistDataSource.func loadInitialDropList  проверять documents.isEmpty  и реагировать!




//private func fetchPlaylistsPage(
//    after lastSnapshot: DocumentSnapshot?,
//    pageSize: Int
//) async throws -> LowerSectionPage {
//
//    try await withCheckedThrowingContinuation { continuation in
//        var query: Query = db.collection("droplist")
//            .order(by: "createdAt", descending: true)
//            .limit(to: pageSize)
//
//        if let lastSnapshot {
//            query = query.start(afterDocument: lastSnapshot)
//        }
//
//        query.getDocuments { [weak self] snapshot, error in
//            guard let self else { return }
//
//            if let error {
//                continuation.resume(
//                    throwing: FirestoreGetServiceError(
//                        underlying: error,
//                        context: .DropListFirestoreService_fetchPlaylistsPage
//                    )
//                )
//                return
//            }
//
//            guard let snapshot else {
//                continuation.resume(
//                    throwing: FirestoreGetServiceError(
//                        underlying: AppInternalError.nilSnapshot,
//                        context: .DropListFirestoreService_fetchPlaylistsPage
//                    )
//                )
//                return
//            }
//
//            // Пустой snapshot → пустая страница
//            if snapshot.documents.isEmpty {
//                continuation.resume(
//                    returning: LowerSectionPage(
//                        items: [],
//                        lastDocumentSnapshot: nil,
//                        hasMore: false
//                    )
//                )
//                return
//            }
//
//            let docs: [PlaylistDoc] = snapshot.documents.compactMap { doc in
//                do {
//                    return try doc.data(as: PlaylistDoc.self)
//                } catch {
//                    let _ = self.errorHandler.handle(
//                        error: error,
//                        context: "\(ErrorContext.DropListFirestoreService_fetchPlaylistsPage.rawValue) | documentID: \(doc.documentID)"
//                    )
//                    return nil
//                }
//            }
//
//            // damaged docs → пустая страница
//            let items: [LowerItem] = docs.map { playlist in
//                LowerItem(
//                    id: playlist.playlistId,
//                    title: playlist.title,
//                    subtitle: playlist.description,
//                    coverImageURL: playlist.coverImageURL.flatMap { URL(string: $0) },
//                    thumbnailURL: nil,
//                    durationISO8601: nil,
//                    trackCount: playlist.trackCount,
//                    isTrack: false
//                )
//            }
//
//            let last = snapshot.documents.last
//            let hasMore = snapshot.documents.count == pageSize
//
//            continuation.resume(
//                returning: LowerSectionPage(
//                    items: items,
//                    lastDocumentSnapshot: last,
//                    hasMore: hasMore
//                )
//            )
//        }
//    }
//}


//DropListDataSource

//func loadNextPageIfNeeded(for item: CarouselItem) async throws -> NextPageResult {
//
//    // Защита от гонки
//    if isLoadingNextPageForItem.contains(item.id) {
//        return .alreadyLoading(itemId: item.id)
//    }
//
//    guard let currentPage = await pagesCache.get(item.id) else {
//        return .invalidState(itemId: item.id)
//    }
//
//    guard currentPage.hasMore,
//          let lastSnapshot = currentPage.lastDocumentSnapshot else {
//        return .noMore(itemId: item.id)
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
//        return .noMore(itemId: item.id)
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
//    return .loaded(itemId: item.id, page: mergedPage)
//}




//func loadInitialDropList(
//    defaultSelectedIndex: Int = 0
//) async -> Result<DropData, DropListUserFacingError> {
//    do {
//        async let topTask: TopSectionModel = firestoreService.fetchTopSection()
//        async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//        let (topSection, carouselItems) = try await (topTask, carouselTask)
//
//        let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//        let selected = carouselItems[index]
//        currentItem = selected
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: selected,
//            pageSize: pageSize
//        )
//
//        // Initial load: пустая страница = ошибка
//        if firstPage.items.isEmpty {
//            return .failure(DropListUserFacingError(message: "Нет данных"))
//        }
//
//        await pagesCache.set(selected.id, page: firstPage)
//
//        let dropData = DropData(
//            topSection: topSection,
//            carouselItems: carouselItems,
//            initialLowerSection: firstPage,
//            selectedItem: selected,
//            isLowerSectionLoading: false,
//            footerState: .idle
//        )
//
//        return .success(dropData)
//
//    } catch {
//        let message = handleError(error)
//        return .failure(DropListUserFacingError(message: message))
//    }
//}



//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else { return }
//
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//    )
//
//    let task = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            switch result {
//
//            case .loaded(let itemId, let mergedPage):
//                guard currentDropData.selectedItem?.id == itemId else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore(let itemId):
//                guard currentDropData.selectedItem?.id == itemId else { return }
//                guard !viewState.isError else { return }
//
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? currentDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .alreadyLoading:
//                // НЕ гасим спиннер
//                return
//
//            case .invalidState:
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: currentDropData.initialLowerSection,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: currentDropData.initialLowerSection,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//
//    ongoingPaginationTasks[item.id] = task
//    Task {
//        await task.value
//        ongoingPaginationTasks.removeValue(forKey: item.id)
//    }
//}







// MARK: - begin create new viewModel


// MARK: - Механизм актуальности запросов (Task + currentRequestID + cancellation)
//
// Droplist использует три уровня защиты от устаревших асинхронных ответов:
//
// 1) Task.cancel() — отменяет выполнение Swift-кода после await
//    ----------------------------------------------------------
//    • НЕ отменяет Firestore-запрос под капотом (Firebase не поддерживает отмену).
//    • Но отменяет продолжение Task после получения ответа.
//    • То есть Firestore всё равно вернёт данные, но Task проигнорирует их.
//    • Это защищает от лишней нагрузки и лишних обработок.
//
//    Пример:
//        let page = try await fetch()
//        // если Task.cancel() был вызван до завершения await,
//        // код ниже НЕ выполнится.
//
//
// 2) currentRequestID — единый токен актуальности для всех операций
//    --------------------------------------------------------------
//    • Каждый новый запрос (select, pagination, refresh) генерирует новый UUID.
//    • Все предыдущие запросы автоматически становятся устаревшими.
//    • Перед обновлением UI мы проверяем:
//          guard requestID == currentRequestID else { return }
//    • Это полностью устраняет stale-response:
//        - если пользователь переключился на другой item,
//        - если refresh завершился позже,
//        - если pagination завершилась позже,
//        - если несколько запросов выполняются параллельно.
//
//    currentRequestID — это главный механизм защиты UI.
//
//
// 3) Проверка актуального состояния viewState
//    ----------------------------------------
//    • После await мы всегда читаем актуальный viewState,
//      а не захваченную копию (currentDropData).
//    • Это гарантирует, что UI обновляется только если состояние всё ещё актуально.
//
//
// Почему нужны оба механизма?
// ---------------------------
// • currentRequestID защищает UI от устаревших ответов.
// • Task.cancel() защищает систему от лишних фоновых задач.
//
// Вместе они дают:
//    ✔ отсутствие гонок между select/pagination/refresh
//    ✔ отсутствие перескоков UI назад на старый item
//    ✔ отсутствие лишних Firestore-обработок
//    ✔ предсказуемое и устойчивое поведение интерфейса
//
// Это архитектура уровня Instagram/TikTok/YouTube feed.




//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    /// Блокирует повторный initial load / Refresh
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    /// Единый токен актуальности для всех асинхронных операций (select, pagination, refresh)
//    private var currentRequestID = UUID()
//
//    /// Текущая задача выбора элемента карусели
//    private var currentSelectionTask: Task<Void, Never>? = nil
//
//    /// Задачи пагинации
//    private var currentPaginationTask: Task<Void, Never>? = nil
//
//    /// Авто‑обновление (как в Gallery)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//    // private let autoRefreshThreshold: TimeInterval = 20 // для тестов
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print("sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        // Полный сброс состояния Droplist
//        dropListDataSource.resetCache()
//        myTracks = []
//        isDropListLoaded = false
//        isRefreshing = false
//        lastUpdated = nil
//
//        // Отменяем все фоновые задачи
//        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        // Обновляем токен актуальности
//        currentRequestID = UUID()
//
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist() before guard")
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//        print("func fetchDataDroplist() after guard")
//
//        // Новый токен актуальности для initial load
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        // Проверяем, что запрос всё ещё актуален и нет глобальной ошибки (иначе deadlock)
//        guard requestID == currentRequestID else { return }
//        guard !viewState.isError else { return }
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//            resetLastUpdated()
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh (Pull-to-Refresh + Auto Refresh)
//
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        // Новый токен актуальности для refresh
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        // Отменяем все фоновые задачи Droplist
//        currentSelectionTask?.cancel()
//        currentPaginationTask?.cancel()
//
//        // Загружаем новые данные
//        if let newData = await dropListDataSource.refreshAll() {
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//
//            lastUpdated = Date()
//            print("Soft refresh success — UI changed")
//            viewState = .contentList(newData)
//        } else {
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//        // else: ничего не делаем, потому что initial load уже был
//    }
//
//    // дальше будут секции didSelectCarouselItem / loadNextPage / handleHomeManagerState
//    
//    // MARK: - didSelectCarouselItem
//
//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap current section")
//            return
//        }
//
//        // Новый токен актуальности для выбора элемента
//        let requestID = UUID()
//        currentRequestID = requestID
//
//        // Отменяем предыдущую selection‑задачу
//        currentSelectionTask?.cancel()
//
//        currentSelectionTask = Task { @MainActor in
//
//            // 1. Проверяем кэш
//            if let cached = await dropListDataSource.cachedPage(for: item) {
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//                return
//            }
//
//            // 2. Показываем loader
//            guard requestID == currentRequestID else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: true,
//                    footerState: .idle
//                )
//            )
//
//            // 3. Загружаем данные
//            do {
//                let page = try await dropListDataSource.selectCarouselItem(item)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: page,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            } catch {
//                let _ = dropListDataSource.handleError(error)
//
//                guard requestID == currentRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//        }
//    }
//
//    // MARK: - loadNextPage
//
//
//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else { return }
//
//    // Новый токен актуальности
//    let requestID = UUID()
//    currentRequestID = requestID
//
//    // Отменяем предыдущую пагинацию
//    currentPaginationTask?.cancel()
//
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//    )
//
//    currentPaginationTask = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            switch result {
//            case .loaded(_, let mergedPage):
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore:
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? latestDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .alreadyLoading:
//                return
//
//            case .invalidState:
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            guard requestID == currentRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: latestDropData.topSection,
//                    carouselItems: latestDropData.carouselItems,
//                    initialLowerSection: latestDropData.initialLowerSection,
//                    selectedItem: latestDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//}
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
/// можем обновляем токен актуальности - currentRequestID = UUID() вместо проверок case .error в методах
//            resetLastUpdated()
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }   // ВСЕГДА вызываем, но загрузка выполнится только один раз
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//
//}




// MARK: - PagesCache (Атомарный кэш через actor)
//
// Этот actor гарантирует ПОЛНУЮ атомарность операций чтения/записи кэша.
// Swift обеспечивает строгую изоляцию actor'а: только один поток может
// выполнять код внутри него в любой момент времени.
//
// Зачем это нужно?
// ----------------
// Droplist выполняет несколько асинхронных операций параллельно:
//
// • initial load
// • выбор элемента карусели (select)
// • пагинация (loadNextPage)
// • soft refresh
// • auto refresh
// • retry
//
// Все эти операции могут обращаться к кэшу ОДНОВРЕМЕННО.
// Без actor это приводит к race conditions:
//
// 1) Два параллельных loadNextPage перезаписывают друг друга.
// 2) select и pagination одновременно пишут в один и тот же ключ.
// 3) refreshDropList очищает кэш в момент записи пагинации.
// 4) stale‑response может перезаписать актуальные данные.
// 5) одновременное чтение и запись приводит к data race и крашу.
//
// Actor решает ВСЕ эти проблемы:
//
// ✔ операции выполняются строго последовательно
//✔ никакой одновременной записи
//✔ никакого одновременного чтения/записи
//✔ никакого повреждения данных
//✔ никакого undefined behavior
//✔ никакого краша из‑за гонок
//✔ кэш всегда консистентный
//✔ безопасная работа при параллельных Task
//✔ идеальная совместимость с Swift Concurrency
//
// Это архитектура уровня Instagram/TikTok/YouTube feed —
// атомарный, потокобезопасный кэш, который невозможно сломать
// параллельными асинхронными операциями.
//
//
//actor PagesCache {
//    private var cache: [String: LowerSectionPage] = [:]
//
//    func get(_ id: String) -> LowerSectionPage? {
//        cache[id]
//    }
//
//    func set(_ id: String, page: LowerSectionPage) {
//        cache[id] = page
//    }
//
//    func remove(_ id: String) {
//        cache.removeValue(forKey: id)
//    }
//
//    func reset() {
//        cache.removeAll()
//    }
//
//    func contains(_ id: String) -> Bool {
//        cache[id] != nil
//    }
//}













//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//    guard currentDropData.initialLowerSection.hasMore else { return }
//
//    // Показываем footer spinner
//    viewState = .contentList(
//        DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//    )
//
//    let requestID = UUID()
//    currentPaginationRequestID = requestID
//
//    let task = Task { @MainActor in
//        do {
//            let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//            // Проверяем, что это актуальный запрос
//            guard requestID == currentPaginationRequestID else { return }
//
//            // Проверяем актуальный selectedItem, а не захваченный
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard latestDropData.selectedItem?.id == result.itemId else { return }
//            guard !viewState.isError else { return }
//
//            switch result {
//
//            case .loaded(_, let mergedPage):
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .noMore:
//                let cached = await dropListDataSource.cachedPage(for: item)
//                    ?? latestDropData.initialLowerSection
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            case .alreadyLoading:
//                return
//
//            case .invalidState:
//                viewState = .contentList(
//                    DropData(
//                        topSection: latestDropData.topSection,
//                        carouselItems: latestDropData.carouselItems,
//                        initialLowerSection: latestDropData.initialLowerSection,
//                        selectedItem: latestDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//
//        } catch {
//            guard requestID == currentPaginationRequestID else { return }
//            guard case .contentList(let latestDropData) = viewState else { return }
//            guard !viewState.isError else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: latestDropData.topSection,
//                    carouselItems: latestDropData.carouselItems,
//                    initialLowerSection: latestDropData.initialLowerSection,
//                    selectedItem: latestDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//            )
//        }
//    }
//
//    ongoingPaginationTasks[item.id] = task
//    Task {
//        await task.value
//        ongoingPaginationTasks.removeValue(forKey: item.id)
//    }
//}


//
//
//
//
//
//
//
//// MARK: - new code base
//
//
//
//
//
//// NextPageResult.swift
//import Foundation
//
///// Явный контракт для результата пагинации
//enum NextPageResult {
//    case loaded(itemId: String, page: LowerSectionPage)
//    case noMore(itemId: String)
//    case alreadyLoading(itemId: String)
//    case invalidState(itemId: String?)
//}
//
//// PagesCache.swift
//import Foundation
//
///// Атомарный кэш страниц через actor — предотвращает race conditions
//actor PagesCache {
//    private var cache: [String: LowerSectionPage] = [:]
//
//    func get(_ id: String) -> LowerSectionPage? { cache[id] }
//    func set(_ id: String, page: LowerSectionPage) { cache[id] = page }
//    func remove(_ id: String) { cache.removeValue(forKey: id) }
//    func reset() { cache.removeAll() }
//    func contains(_ id: String) -> Bool { cache[id] != nil }
//}
//
//import SwiftUI
//
//struct DroplistContentView: View {
//    @ObservedObject var viewModel: DroplistViewModel
//
//    @EnvironmentObject var droplistCoordinator: DroplistCoordinator
//    @EnvironmentObject var localization: LocalizationService
//    @EnvironmentObject var retryHandler: GlobalRetryHandler
//
//    var body: some View {
//        ZStack {
//            switch viewModel.viewState {
//
//            case .loading:
//                ProgressView(Localized.Home.loading.localized())
//
//            case .myTracks:
//                ProgressView(Localized.Home.loading.localized())
//
//            case .contentList(let dropData):
//                DroplistCompositView(
//                    data: dropData,
//                    onRefresh: {
//                        Task { await viewModel.refreshDropList() }
//                    },
//                    onSelectCarouselItem: { carouselItem in
//                        print("onSelectCarouselItem - \(carouselItem)")
//                        Task { await viewModel.didSelectCarouselItem(carouselItem) }
//                    },
//                    onLoadNextPage: { carouselItem in
//                        print("onLoadNextPage - \(carouselItem)")
//                        Task { await viewModel.loadNextPage(for: carouselItem) }
//                    },
//                    onSelectLowerItem: { lowerItem in
//                        print("onSelectLowerItem - \(lowerItem)")
//                    }
//                )
//
//            case .error(let error):
//                ContentErrorView(error: error) {
//                    viewModel.retry()
//                }
//
//            case .errorList(let error):
//                ContentErrorView(error: error) {
//                    viewModel.retryFetchDataDroplist()
//                }
//            }
//        }
//        .background(AppColors.background)
//        .navigationTitle(Localized.Home.title.localized())
//        .toolbar {
//            ToolbarItem(placement: .topBarTrailing) {
//                Button(Localized.Home.addButton.localized()) {
//                    let sheetContent = AnyView(AdminView())
//                    droplistCoordinator.presentSheet(SheetItem(content: sheetContent))
//                }
//                .foregroundStyle(AppColors.activeColor)
//                .padding()
//                .disabled(viewModel.viewState.isError)
//            }
//        }
//        .onFirstAppear {
//            viewModel.setRetryHandler(retryHandler)
//            viewModel.setupViewModel()
//        }
//        .onAppear {
//            Task { await viewModel.checkAndRefreshIfNeeded() }
//        }
//    }
//}
//
//
//import SwiftUI
//
//struct DroplistCompositView: View {
//    let data: DropData
//    let onRefresh: () -> Void
//    let onSelectCarouselItem: (CarouselItem) -> Void
//    let onLoadNextPage: (CarouselItem) -> Void
//    let onSelectLowerItem: (LowerItem) -> Void
//
//    @State private var selectedCarouselItem: CarouselItem?
//
//    var body: some View {
//        ScrollViewReader { proxy in
//            ScrollView {
//                VStack(spacing: 16) {
//                    topSections
//                    carouselSection
//                    lowerSectionWithFooter()
//                }
//                .padding(.vertical, 12)
//            }
//            .refreshable {
//                onRefresh()
//            }
//            .onAppear {
//                selectedCarouselItem = data.selectedItem
//            }
//            .onChange(of: data.selectedItem?.id) { newId in
//                // синхронизируем локальный selected при смене данных
//                if let id = newId, selectedCarouselItem?.id != id {
//                    selectedCarouselItem = data.selectedItem
//                }
//            }
//        }
//    }
//}
//
//// MARK: - Top Sections
//
//private extension DroplistCompositView {
//    var topSections: some View {
//        VStack(spacing: 12) {
//            VStack(alignment: .leading, spacing: 8) {
//                Text(data.topSection.title)
//                    .font(.headline)
//                    .padding(.horizontal)
//
//                ScrollView(.horizontal, showsIndicators: false) {
//                    HStack(spacing: 12) {
//                        ForEach(data.topSection.items) { item in
//                            TopSectionItemView(item: item)
//                        }
//                    }
//                    .padding(.horizontal)
//                }
//            }
//        }
//    }
//}
//
//// MARK: - Carousel Section
//
//private extension DroplistCompositView {
//    var carouselSection: some View {
//        ScrollView(.horizontal, showsIndicators: false) {
//            HStack(spacing: 12) {
//                ForEach(data.carouselItems) { item in
//                    carouselItem(item)
//                }
//            }
//            .padding(.horizontal)
//        }
//    }
//
//    func carouselItem(_ item: CarouselItem) -> some View {
//        let isSelected = selectedCarouselItem?.id == item.id
//
//        return Text(item.title)
//            .font(.subheadline.weight(.medium))
//            .padding(.horizontal, 14)
//            .padding(.vertical, 8)
//            .background(
//                RoundedRectangle(cornerRadius: 12)
//                    .fill(isSelected ? Color.blue.opacity(0.2) : Color.gray.opacity(0.15))
//            )
//            .overlay(
//                RoundedRectangle(cornerRadius: 12)
//                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 1.5)
//            )
//            .onTapGesture {
//                guard selectedCarouselItem?.id != item.id else { return }
//                selectedCarouselItem = item
//                onSelectCarouselItem(item)
//            }
//    }
//}
//
//// MARK: - Lower Section + Footer Loader
//
//private extension DroplistCompositView {
//
//    @ViewBuilder
//    func lowerSectionWithFooter() -> some View {
//        if data.isLowerSectionLoading {
//            VStack {
//                ProgressView()
//                Text("Загрузка...")
//                    .foregroundColor(.secondary)
//            }
//            .frame(maxWidth: .infinity, minHeight: 200)
//        }
//        else if data.initialLowerSection.items.isEmpty {
//            lowerSectionErrorPlaceholder
//        }
//        else {
//            LazyVStack(spacing: 16) {
//                ForEach(data.initialLowerSection.items) { item in
//                    lowerItemCell(item)
//                }
//
//                // footer показываем только если есть что догружать
//                if data.initialLowerSection.hasMore {
//                    footerView
//                }
//            }
//            .padding(.horizontal)
//        }
//    }
//
//    // MARK: - Footer
//
//    @ViewBuilder
//    var footerView: some View {
//        switch data.footerState {
//
//        case .idle:
//            HStack {
//                Spacer()
//                Color.clear
//                    .frame(height: 44)
//                    .onAppear {
//                        // Не триггерим загрузку если уже идет загрузка
//                        if data.footerState != .loading, let selected = selectedCarouselItem {
//                            onLoadNextPage(selected)
//                        }
//                    }
//                Spacer()
//            }
//            .padding(.vertical, 12)
//
//        case .loading:
//            HStack {
//                Spacer()
//                ProgressView()
//                Spacer()
//            }
//            .padding(.vertical, 12)
//
//        case .error(let message):
//            HStack {
//                Spacer()
//                VStack(spacing: 6) {
//                    Text(message)
//                        .foregroundColor(.secondary)
//                    Button("Повторить") {
//                        if let selected = selectedCarouselItem {
//                            onLoadNextPage(selected)
//                        }
//                    }
//                }
//                Spacer()
//            }
//            .padding(.vertical, 12)
//        }
//    }
//
//    func lowerItemCell(_ item: LowerItem) -> some View {
//        Button {
//            onSelectLowerItem(item)
//        } label: {
//            HStack(spacing: 12) {
//                thumbnail(for: item)
//
//                VStack(alignment: .leading, spacing: 4) {
//                    Text(item.title)
//                        .font(.headline)
//                        .foregroundColor(.primary)
//
//                    if let subtitle = item.subtitle {
//                        Text(subtitle)
//                            .font(.subheadline)
//                            .foregroundColor(.secondary)
//                    }
//                }
//
//                Spacer()
//            }
//        }
//    }
//
//    var lowerSectionErrorPlaceholder: some View {
//        VStack(spacing: 12) {
//            Text("Не удалось загрузить данные")
//                .font(.headline)
//                .foregroundColor(.secondary)
//
//            Button("Повторить") {
//                if let selected = selectedCarouselItem {
//                    onSelectCarouselItem(selected)
//                }
//            }
//            .padding(.horizontal, 16)
//            .padding(.vertical, 8)
//            .background(Color.blue.opacity(0.2))
//            .cornerRadius(8)
//        }
//        .padding(.top, 40)
//    }
//
//    @ViewBuilder
//    func thumbnail(for item: LowerItem) -> some View {
//        if item.isTrack {
//            AsyncImage(url: item.thumbnailURL) { img in
//                img.resizable().scaledToFill()
//            } placeholder: {
//                Color.gray.opacity(0.2)
//            }
//            .frame(width: 60, height: 60)
//            .clipShape(RoundedRectangle(cornerRadius: 8))
//        } else {
//            AsyncImage(url: item.coverImageURL) { img in
//                img.resizable().scaledToFill()
//            } placeholder: {
//                Color.gray.opacity(0.2)
//            }
//            .frame(width: 60, height: 60)
//            .clipShape(RoundedRectangle(cornerRadius: 8))
//        }
//    }
//}
//
//// MARK: - Top Section Item View
//
//struct TopSectionItemView: View {
//    let item: TopItem
//
//    var body: some View {
//        VStack(alignment: .leading, spacing: 6) {
//            AsyncImage(url: item.imageURL) { img in
//                img.resizable()
//                    .scaledToFill()
//            } placeholder: {
//                Color.gray.opacity(0.2)
//            }
//            .frame(width: 140, height: 90)
//            .clipShape(RoundedRectangle(cornerRadius: 12))
//
//            Text(item.title)
//                .font(.subheadline)
//                .foregroundColor(.primary)
//                .lineLimit(1)
//        }
//        .frame(width: 140, alignment: .leading)
//    }
//}
//
//
//import Foundation
//import FirebaseFirestore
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
//    private var isLoadingNextPageForItem: Set<String> = []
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
//    func resetCache() {
//        // синхронный wrapper — для совместимости с существующим кодом
//        Task {
//            await pagesCache.reset()
//        }
//        currentItem = nil
//        isLoadingNextPageForItem.removeAll()
//    }
//
//    func resetCacheAsync() async {
//        await pagesCache.reset()
//        currentItem = nil
//        isLoadingNextPageForItem.removeAll()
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
//        // Защита от гонки: если уже грузим для этого item — возвращаем alreadyLoading
//        if isLoadingNextPageForItem.contains(item.id) {
//            return .alreadyLoading(itemId: item.id)
//        }
//
//        // Получаем текущую страницу из actor
//        guard let currentPage = await pagesCache.get(item.id) else {
//            return .invalidState(itemId: item.id)
//        }
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            return .noMore(itemId: item.id)
//        }
//
//        isLoadingNextPageForItem.insert(item.id)
//        defer {
//            isLoadingNextPageForItem.remove(item.id)
//        }
//
//        do {
//            let nextPage = try await firestoreService.fetchNextLowerPage(
//                for: item,
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//            // Если nextPage пустой при пагинации — считаем, что больше нет данных
//            if nextPage.items.isEmpty {
//                // Обновляем кэш: помечаем hasMore = false
//                let mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//                await pagesCache.set(item.id, page: mergedPage)
//                return .noMore(itemId: item.id)
//            }
//
//            let mergedItems = currentPage.items + nextPage.items
//            let mergedPage = LowerSectionPage(
//                items: mergedItems,
//                lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//                hasMore: nextPage.hasMore
//            )
//
//            await pagesCache.set(item.id, page: mergedPage)
//            return .loaded(itemId: item.id, page: mergedPage)
//
//        } catch {
//            // Если Firestore вернул emptyResult при пагинации — трактуем как noMore
//            if let fsError = error as? FirestoreGetServiceError,
//               case AppInternalError.emptyResult = fsError.underlying {
//                let mergedPage = LowerSectionPage(
//                    items: currentPage.items,
//                    lastDocumentSnapshot: currentPage.lastDocumentSnapshot,
//                    hasMore: false
//                )
//                await pagesCache.set(item.id, page: mergedPage)
//                return .noMore(itemId: item.id)
//            }
//            throw error
//        }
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
//
//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    private var currentSelectionRequestID = UUID()
//
//    // Cancellation tasks
//    private var currentSelectionTask: Task<Void, Never>?
//    private var ongoingPaginationTasks: [String: Task<Void, Never>] = [:]
//
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print(" sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        // Сбрасываем состояние и кэш
//        currentSelectionTask?.cancel()
//        ongoingPaginationTasks.values.forEach { $0.cancel() }
//        ongoingPaginationTasks.removeAll()
//        dropListDataSource.resetCache()
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//        case .failure(let userError):
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh
//
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        // Отменяем текущие selection/pagination задачи и очищаем кэш
//        currentSelectionTask?.cancel()
//        ongoingPaginationTasks.values.forEach { $0.cancel() }
//        ongoingPaginationTasks.removeAll()
//        await dropListDataSource.resetCacheAsync()
//
//        if let newData = await dropListDataSource.refreshAll() {
//            // Не перезаписываем UI если уже в состоянии ошибки
//            guard !viewState.isError else { return }
//            lastUpdated = Date()
//            viewState = .contentList(newData)
//        } else {
//            // мягкий refresh — UI не ломаем
//        }
//    }
//
//    // MARK: - Auto Refresh
//
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//    }
//
//    // MARK: - didSelectCarouselItem
//
//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap currrent section")
//            return
//        }
//
//        // Отменяем предыдущую selection задачу
//        currentSelectionTask?.cancel()
//
//        // Создаём новый токен запроса
//        let requestID = UUID()
//        currentSelectionRequestID = requestID
//
//        // Запускаем cancellable task
//        currentSelectionTask = Task { @MainActor in
//            // 1. Проверяем кэш (через actor)
//            if let cached = await dropListDataSource.cachedPage(for: item) {
//                guard requestID == currentSelectionRequestID else { return }
//                guard !viewState.isError else { return }
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//                return
//            }
//
//            // 2. Кэша нет → показываем loader
//            guard !viewState.isError else { return }
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: true,
//                    footerState: .idle
//                )
//            )
//
//            // 3. Грузим данные
//            do {
//                let page = try await dropListDataSource.selectCarouselItem(item)
//
//                guard requestID == currentSelectionRequestID else {
//                    print("⚠️ stale response for \(item.id), ignoring")
//                    return
//                }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: page,
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//
//            } catch {
//                let _ = dropListDataSource.handleError(error)
//                guard requestID == currentSelectionRequestID else { return }
//                guard !viewState.isError else { return }
//
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                        selectedItem: item,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                )
//            }
//        }
//        // Не await — задача cancellable
//    }
//
//    // MARK: - loadNextPage
//
//    func loadNextPage(for item: CarouselItem) async {
//        guard case .contentList(let currentDropData) = viewState else { return }
//        guard currentDropData.initialLowerSection.hasMore else { return }
//
//        // Показываем footer spinner
//        let loadingDropData = DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//        viewState = .contentList(loadingDropData)
//
//        // Запускаем пагинацию в отдельной задаче, чтобы можно было отменять по itemId
//        let task = Task { @MainActor in
//            do {
//                let result = try await dropListDataSource.loadNextPageIfNeeded(for: item)
//
//                switch result {
//                case .loaded(let itemId, let mergedPage):
//                    // Проверяем, что ответ относится к текущему выбранному item
//                    guard currentDropData.selectedItem?.id == itemId else { return }
//                    guard !viewState.isError else { return }
//
//                    let newDropData = DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: mergedPage,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                    viewState = .contentList(newDropData)
//
//                case .noMore(let itemId):
//                    guard currentDropData.selectedItem?.id == itemId else { return }
//                    guard !viewState.isError else { return }
//
//                    // Получаем обновлённую cached page (actor)
//                    let cached = await dropListDataSource.cachedPage(for: item) ?? currentDropData.initialLowerSection
//                    let newDropData = DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: cached,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                    viewState = .contentList(newDropData)
//
//                case .alreadyLoading:
//                    // НЕ сбрасываем footerState — оставляем .loading
//                    return
//
//                case .invalidState:
//                    guard !viewState.isError else { return }
//                    let newDropData = DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: currentDropData.initialLowerSection,
//                        selectedItem: currentDropData.selectedItem,
//                        isLowerSectionLoading: false,
//                        footerState: .idle
//                    )
//                    viewState = .contentList(newDropData)
//                }
//            } catch {
//                let _ = dropListDataSource.handleError(error)
//                guard !viewState.isError else { return }
//                let errorDropData = DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: currentDropData.initialLowerSection,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .error("Не удалось загрузить данные")
//                )
//                viewState = .contentList(errorDropData)
//            }
//        }
//
//        // Сохраняем задачу по item.id, чтобы можно было отменить при refresh/selection
//        ongoingPaginationTasks[item.id] = task
//        // По завершении удаляем
//        Task {
//            await task.value
//            ongoingPaginationTasks.removeValue(forKey: item.id)
//        }
//    }
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//        case .loading:
//            viewState = .loading
//        case .error(let message):
//            resetLastUpdated()
//            viewState = .error(message)
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }
//        case .contentList, .errorList:
//            break
//        }
//    }
//}
//
//
//import Foundation
//import FirebaseFirestore
//
//struct FirestoreGetServiceError: Error {
//    let underlying: Error
//    let context: ErrorContext
//}
//
//protocol DropListFirestoreServiceProtocol {
//    func fetchTopSection() async throws -> TopSectionModel
//    func fetchCarouselItems() async throws -> [CarouselItem]
//    func fetchInitialLowerPage(
//        for item: CarouselItem,
//        pageSize: Int
//    ) async throws -> LowerSectionPage
//    func fetchNextLowerPage(
//        for item: CarouselItem,
//        after lastSnapshot: DocumentSnapshot,
//        pageSize: Int
//    ) async throws -> LowerSectionPage
//}
//
//final class DropListFirestoreService: DropListFirestoreServiceProtocol {
//
//    private let db: Firestore
//    private let errorHandler: ErrorDiagnosticsProtocol
//
//    init(
//        db: Firestore = Firestore.firestore(),
//        errorHandler: ErrorDiagnosticsProtocol
//    ) {
//        self.db = db
//        self.errorHandler = errorHandler
//    }
//
//    // MARK: - Top Sections
//
//    func fetchTopSection() async throws -> TopSectionModel {
//        try await withCheckedThrowingContinuation { continuation in
//            db.collection("topSection")
//                .order(by: "orderIndex", descending: false)
//                .getDocuments { [weak self] snapshot, error in
//                    guard let self else { return }
//
//                    if let error {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: error,
//                                context: .DropListFirestoreService_fetchTopSection
//                            )
//                        )
//                        return
//                    }
//
//                    guard let snapshot else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.nilSnapshot,
//                                context: .DropListFirestoreService_fetchTopSection
//                            )
//                        )
//                        return
//                    }
//
//                    // Логируем источник (кэш/сеть) для отладки
//                    print("fetchTopSection isFromCache = \(snapshot.metadata.isFromCache)")
//
//                    if snapshot.documents.isEmpty {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchTopSection
//                            )
//                        )
//                        return
//                    }
//
//                    let docs: [(id: String, data: TopSectionDoc)] = snapshot.documents.compactMap { doc in
//                        do {
//                            let decoded = try doc.data(as: TopSectionDoc.self)
//                            return (doc.documentID, decoded)
//                        } catch {
//                            let _ = self.errorHandler.handle(
//                                error: error,
//                                context: "fetchTopSection | decode \(doc.documentID)"
//                            )
//                            return nil
//                        }
//                    }
//
//                    if docs.isEmpty {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchTopSection
//                            )
//                        )
//                        return
//                    }
//
//                    let items: [TopItem] = docs.map { playlist in
//                        TopItem(
//                            id: playlist.id,
//                            title: playlist.data.title,
//                            imageURL: playlist.data.coverImageURL.flatMap { URL(string: $0) }
//                        )
//                    }
//
//                    let sectionModel = TopSectionModel(
//                        id: "top_section",
//                        title: "Top Section",
//                        items: items
//                    )
//
//                    continuation.resume(returning: sectionModel)
//                }
//        }
//    }
//
//    // MARK: - Carousel Items
//
//    func fetchCarouselItems() async throws -> [CarouselItem] {
//        try await withCheckedThrowingContinuation { continuation in
//            db.collection("carouselItems")
//                .order(by: "orderIndex", descending: false)
//                .getDocuments { [weak self] snapshot, error in
//                    guard let self else { return }
//
//                    if let error {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: error,
//                                context: .DropListFirestoreService_fetchCarouselItems
//                            )
//                        )
//                        return
//                    }
//
//                    guard let snapshot else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.nilSnapshot,
//                                context: .DropListFirestoreService_fetchCarouselItems
//                            )
//                        )
//                        return
//                    }
//
//                    print("fetchCarouselItems isFromCache = \(snapshot.metadata.isFromCache)")
//
//                    if snapshot.documents.isEmpty {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchCarouselItems
//                            )
//                        )
//                        return
//                    }
//
//                    let items: [CarouselItem] = snapshot.documents.compactMap { doc in
//                        do {
//                            let decoded = try doc.data(as: CarouselDoc.self)
//                            return CarouselItem(
//                                id: decoded.id,
//                                title: decoded.title,
//                                type: decoded.type
//                            )
//                        } catch {
//                            let _ = self.errorHandler.handle(
//                                error: error,
//                                context: "\(ErrorContext.DropListFirestoreService_fetchCarouselItems.rawValue) | documentID: \(doc.documentID)"
//                            )
//                            return nil
//                        }
//                    }
//
//                    if items.isEmpty {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchCarouselItems
//                            )
//                        )
//                        return
//                    }
//
//                    continuation.resume(returning: items)
//                }
//        }
//    }
//
//    // MARK: - Lower Section (Initial Page)
//
//    func fetchInitialLowerPage(
//        for item: CarouselItem,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(after: nil, pageSize: pageSize)
//        case .allTracks:
//            return try await fetchTracksPage(tag: nil, pageSize: pageSize, after: nil)
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(tag: item.type.rawValue, pageSize: pageSize, after: nil)
//        }
//    }
//
//    // MARK: - Lower Section (Next Page)
//
//    func fetchNextLowerPage(
//        for item: CarouselItem,
//        after lastSnapshot: DocumentSnapshot,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(after: lastSnapshot, pageSize: pageSize)
//        case .allTracks:
//            return try await fetchTracksPage(tag: nil, pageSize: pageSize, after: lastSnapshot)
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(tag: item.type.rawValue, pageSize: pageSize, after: lastSnapshot)
//        }
//    }
//
//    // MARK: - Private: Playlists Page (droplist)
//
//    private func fetchPlaylistsPage(
//        after lastSnapshot: DocumentSnapshot?,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//
//        try await withCheckedThrowingContinuation { continuation in
//            var query: Query = db.collection("droplist")
//                .order(by: "createdAt", descending: true)
//                .limit(to: pageSize)
//
//            if let lastSnapshot {
//                query = query.start(afterDocument: lastSnapshot)
//            }
//
//            query.getDocuments { [weak self] snapshot, error in
//                guard let self else { return }
//
//                if let error {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: error,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                guard let snapshot else {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.nilSnapshot,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                print("fetchPlaylistsPage isFromCache = \(snapshot.metadata.isFromCache)")
//
//                // Если snapshot пустой и это пагинация (lastSnapshot != nil) — считаем, что больше нет данных
//                if snapshot.documents.isEmpty {
//                    if lastSnapshot != nil {
//                        continuation.resume(
//                            returning: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//                        )
//                        return
//                    } else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchPlaylistsPage
//                            )
//                        )
//                        return
//                    }
//                }
//
//                let docs: [PlaylistDoc] = snapshot.documents.compactMap { doc in
//                    do {
//                        let decoded = try doc.data(as: PlaylistDoc.self)
//                        return PlaylistDoc(
//                            playlistId: decoded.playlistId,
//                            title: decoded.title,
//                            description: decoded.description,
//                            coverImageURL: decoded.coverImageURL,
//                            trackCount: decoded.trackCount,
//                            createdAt: decoded.createdAt
//                        )
//                    } catch {
//                        let _ = self.errorHandler.handle(
//                            error: error,
//                            context: "\(ErrorContext.DropListFirestoreService_fetchPlaylistsPage.rawValue) | documentID: \(doc.documentID)"
//                        )
//                        return nil
//                    }
//                }
//
//                if docs.isEmpty {
//                    if lastSnapshot != nil {
//                        continuation.resume(
//                            returning: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//                        )
//                        return
//                    } else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchPlaylistsPage
//                            )
//                        )
//                        return
//                    }
//                }
//
//                let items: [LowerItem] = docs.map { playlist in
//                    let coverURL = playlist.coverImageURL.flatMap { URL(string: $0) }
//                    return LowerItem(
//                        id: playlist.playlistId,
//                        title: playlist.title,
//                        subtitle: playlist.description,
//                        coverImageURL: coverURL,
//                        thumbnailURL: nil,
//                        durationISO8601: nil,
//                        trackCount: playlist.trackCount,
//                        isTrack: false
//                    )
//                }
//
//                let last = snapshot.documents.last
//                let hasMore = snapshot.documents.count == pageSize
//
//                continuation.resume(
//                    returning: LowerSectionPage(
//                        items: items,
//                        lastDocumentSnapshot: last,
//                        hasMore: hasMore
//                    )
//                )
//            }
//        }
//    }
//
//    // MARK: - Private: Tracks Page (dropTracks)
//
//    /// Firestore использует оффлайн‑кэш по умолчанию.
//    /// Поведение getDocuments зависит от состояния сети:
//    /// • Сеть есть → online data
//    /// • Сети нет, но есть кэш → cached data
//    /// • Сети нет и кэша нет → error
//
//    private func fetchTracksPage(
//        tag: String?,
//        pageSize: Int,
//        after lastSnapshot: DocumentSnapshot?
//    ) async throws -> LowerSectionPage {
//
//        try await withCheckedThrowingContinuation { continuation in
//            var query: Query = db.collection("dropTracks")
//
//            if let tag {
//                query = query.whereField("tags", arrayContains: tag)
//            }
//
//            query = query
//                .order(by: "createdAt", descending: true)
//                .limit(to: pageSize)
//
//            if let lastSnapshot {
//                query = query.start(afterDocument: lastSnapshot)
//            }
//
//            query.getDocuments { [weak self] snapshot, error in
//                guard let self else { return }
//
//                if let error {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: error,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                guard let snapshot else {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.nilSnapshot,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                print("fetchTracksPage isFromCache = \(snapshot.metadata.isFromCache)")
//
//                if snapshot.documents.isEmpty {
//                    if lastSnapshot != nil {
//                        continuation.resume(
//                            returning: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//                        )
//                        return
//                    } else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchTracksPage
//                            )
//                        )
//                        return
//                    }
//                }
//
//                let docs: [TrackDoc] = snapshot.documents.compactMap { doc in
//                    do {
//                        var track = try doc.data(as: TrackDoc.self)
//                        track = TrackDoc(
//                            id: doc.documentID,
//                            videoId: track.videoId,
//                            title: track.title,
//                            artist: track.artist,
//                            thumbnailURL: track.thumbnailURL,
//                            durationISO8601: track.durationISO8601,
//                            tags: track.tags,
//                            playlists: track.playlists,
//                            createdAt: track.createdAt,
//                            searchKeywords: track.searchKeywords
//                        )
//                        return track
//                    } catch {
//                        let _ = self.errorHandler.handle(
//                            error: error,
//                            context: "\(ErrorContext.DropListFirestoreService_fetchTracksPage.rawValue) | tags: \(tag ?? "allTracks") | documentID: \(doc.documentID)"
//                        )
//                        return nil
//                    }
//                }
//
//                if docs.isEmpty {
//                    if lastSnapshot != nil {
//                        continuation.resume(
//                            returning: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//                        )
//                        return
//                    } else {
//                        continuation.resume(
//                            throwing: FirestoreGetServiceError(
//                                underlying: AppInternalError.emptyResult,
//                                context: .DropListFirestoreService_fetchTracksPage
//                            )
//                        )
//                        return
//                    }
//                }
//
//                let items: [LowerItem] = docs.map { track in
//                    let thumbURL = track.thumbnailURL.flatMap { URL(string: $0) }
//                    return LowerItem(
//                        id: track.videoId,
//                        title: track.title,
//                        subtitle: track.artist,
//                        coverImageURL: nil,
//                        thumbnailURL: thumbURL,
//                        durationISO8601: track.durationISO8601,
//                        trackCount: nil,
//                        isTrack: true
//                    )
//                }
//
//                let last = snapshot.documents.last
//                let hasMore = snapshot.documents.count == pageSize
//
//                continuation.resume(
//                    returning: LowerSectionPage(
//                        items: items,
//                        lastDocumentSnapshot: last,
//                        hasMore: hasMore
//                    )
//                )
//            }
//        }
//    }
//}



// MARK: - implemintation before FooterState


//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    // MARK: - Published
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private(set) var myTracks: [MyTrackCloud] = []
//
//    /// Блокирует повторный initial load / Refresh
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//
//    private var currentSelectionRequestID = UUID()
//
//    /// Авто‑обновление (как в Gallery)
//    private let autoRefreshThreshold: TimeInterval = 2 * 60 * 60
//    // private let autoRefreshThreshold: TimeInterval = 20 // для тестов
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                print(" sessionManager.statePublisher - \(state)")
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    // MARK: - Setup
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        dropListDataSource.resetCache()
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//    
//    func resetLastUpdated() {
//        lastUpdated = nil
//    }
//
//    // MARK: - Initial Load (Strict)
//
//    func fetchDataDroplist() async {
//        print("func fetchDataDroplist() before guard")
//        guard !isDropListLoaded else { return }
//        isDropListLoaded = true
//        print("func fetchDataDroplist() after guard")
//        
//        let result = await dropListDataSource.loadInitialDropList()
//
//        switch result {
//        case .success(let dropData):
//            lastUpdated = Date()
//            viewState = .contentList(dropData)
//
//        case .failure(let userError):
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    // MARK: - Retry Initial Load
//
//    func retryFetchDataDroplist() {
//        viewState = .loading
//        isDropListLoaded = false
//        Task { await fetchDataDroplist() }
//    }
//
//    // MARK: - Soft Refresh (Pull-to-Refresh + Auto Refresh)
//
//    // вопрос может ли быть кейс при котором мы вызовем refreshDropList()
//    // то есть после .success(let dropData) мы получаем case .error(let error): на DroplistContentView
//    // сможем ли мы вызвать рефреш потянув от хедара (будет ли в памяти находиться DroplistCompositView?)
//    // может стоит обнулять lastUpdated = nil как только к нам приходит case .error(let error): на DroplistContentView
//    // потому что если мы уйдем из таба и придем снова отработает .onAppear и func checkAndRefreshIfNeeded()
//    // и если lastUpdated не nil а мы при этом потеряли авторизацию то мы сразу поймаем еще одну ошибку в dropListDataSource.refreshAll()
//    // нарушив правила CloudFirestore
//    func refreshDropList() async {
//        guard !isRefreshing else { return }
//        isRefreshing = true
//        defer { isRefreshing = false }
//
//        if let newData = await dropListDataSource.refreshAll() {
//            lastUpdated = Date()
//            print("Soft refresh success — UI changed")
//            print(newData)
//            viewState = .contentList(newData)
//        } else {
//            print("Soft refresh failed — UI unchanged")
//        }
//    }
//    
//
//    // MARK: - Auto Refresh
//
//    // при case .error(let error): на DroplistContentView когда у нас успешно был вызван viewState = .contentList(dropData) до этого
//    // нужно lastUpdated = nil сразу же иначе при переходе из одной табы в другую мы вызовим .onAppear и придет ошибка dropListDataSource.refreshAll() но она не ломает UI но лог в консоль админу упадет!
//    func checkAndRefreshIfNeeded() async {
//        if let lastUpdated {
//            let elapsed = Date().timeIntervalSince(lastUpdated)
//            if elapsed > autoRefreshThreshold {
//                await refreshDropList()
//            }
//        }
//        // else: ничего не делаем, потому что initial load уже был
//    }
//    
//    
//    // MARK: - didSelectCarouselItem
//    
//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        print("func didSelectCarouselItem(_ item: CarouselItem) async")
//        guard case .contentList(let currentDropData) = viewState else {
//            print("tap currrent section")
//            return
//        }
//
//        // Создаём новый токен запроса
//        let requestID = UUID()
//        currentSelectionRequestID = requestID
//
//        // 1. Проверяем кэш
//        if let cached = dropListDataSource.cachedPage(for: item) {
//            // Проверяем, что запрос всё ещё актуален
//            guard requestID == currentSelectionRequestID else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: cached,
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//            return
//        }
//
//        // 2. Кэша нет → показываем loader
//        viewState = .contentList(
//            DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                selectedItem: item,
//                isLowerSectionLoading: true
//            )
//        )
//
//        // 3. Грузим данные
//        do {
//            let page = try await dropListDataSource.selectCarouselItem(item)
//
//            // Проверяем, что это всё ещё актуальный запрос
//            guard requestID == currentSelectionRequestID else {
//                print("⚠️ stale response for \(item.id), ignoring")
//                return
//            }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: page,
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//
//            // Проверяем актуальность
//            guard requestID == currentSelectionRequestID else { return }
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//        }
//    }
//
//    // MARK: - loadNextPage
//    
//    func loadNextPage(for item: CarouselItem) async {
//        print("DroplistViewModel: func loadNextPage")
//          guard case .contentList(let currentDropData) = viewState else { return }
//
//          do {
//              if let nextPage = try await dropListDataSource.loadNextPageIfNeeded(for: item) {
//                  let newDropData = DropData(
//                      topSection: currentDropData.topSection,
//                      carouselItems: currentDropData.carouselItems,
//                      initialLowerSection: nextPage,
//                      selectedItem: currentDropData.selectedItem, 
//                      isLowerSectionLoading: false
//                  )
//                  print(" dropListDataSource.loadNextPageIfNeeded(for: item): nextPage.items.count - \(nextPage.items.count))")
//                  viewState = .contentList(newDropData)
//              }
//          } catch {
//              let _ = dropListDataSource.handleError(error)
//          }
//      }
//
//
//    // MARK: - Handle AppSessionManager State
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//            resetLastUpdated()
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task { await fetchDataDroplist() }   // ВСЕГДА вызываем, но загрузка выполнится только один раз
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//}







// MARK: - new first implemintation with FooterState

//enum FooterState: Equatable {
//    case idle          // footer виден, но не показывает загрузку
//    case loading       // footer показывает ProgressView
//    case error(String) // footer показывает ошибку + кнопку "Повторить"
//}
//
//
//struct DropData {
//    let topSection: [TopSectionItem]
//    let carouselItems: [CarouselItem]
//    let initialLowerSection: LowerSectionPage
//    let selectedItem: CarouselItem?
//    let isLowerSectionLoading: Bool
//    let footerState: FooterState
//}



//import SwiftUI
//
//struct DroplistCompositView: View {
//    
//    let data: DropData
//    let onRefresh: () -> Void
//    let onSelectCarouselItem: (CarouselItem) -> Void
//    let onLoadNextPage: (CarouselItem) -> Void
//    let onSelectLowerItem: (LowerItem) -> Void
//    
//    @State private var selectedCarouselItem: CarouselItem?
//    
//    var body: some View {
//        ScrollViewReader { _ in
//            ScrollView {
//                VStack(spacing: 16) {
//                    topSections
//                    carouselSection
//                    lowerSectionWithFooter()
//                }
//                .padding(.vertical, 12)
//            }
//            .refreshable {
//                onRefresh()
//            }
//            .onAppear {
//                selectedCarouselItem = data.selectedItem
//            }
//        }
//    }
//}
//
//private extension DroplistCompositView {
//    
//    @ViewBuilder
//    func lowerSectionWithFooter() -> some View {
//        if data.isLowerSectionLoading {
//            VStack {
//                ProgressView()
//                Text("Загрузка...")
//                    .foregroundColor(.secondary)
//            }
//            .frame(maxWidth: .infinity, minHeight: 200)
//        }
//        else if data.initialLowerSection.items.isEmpty {
//            lowerSectionErrorPlaceholder
//        }
//        else {
//            LazyVStack(spacing: 16) {
//                ForEach(data.initialLowerSection.items) { item in
//                    lowerItemCell(item)
//                }
//                
//                // footer показываем только если есть что догружать
//                if data.initialLowerSection.hasMore {
//                    footerView
//                }
//            }
//            .padding(.horizontal)
//        }
//    }
//    
//    // MARK: - Footer
//    
//    @ViewBuilder
//    var footerView: some View {
//        switch data.footerState {
//            
//        case .idle:
//            // idle: footer виден, но не показывает загрузку.
//            // onAppear → триггер первой подгрузки.
//            HStack {
//                Spacer()
//                Color.clear
//                    .frame(height: 44)
//                    .onAppear {
//                        if let selected = selectedCarouselItem {
//                            onLoadNextPage(selected)
//                        }
//                    }
//                Spacer()
//            }
//            .padding(.vertical, 12)
//            
//        case .loading:
//            HStack {
//                Spacer()
//                ProgressView()
//                Spacer()
//            }
//            .padding(.vertical, 12)
//            
//        case .error(let message):
//            HStack {
//                Spacer()
//                VStack(spacing: 6) {
//                    Text(message)
//                        .foregroundColor(.secondary)
//                    Button("Повторить") {
//                        if let selected = selectedCarouselItem {
//                            onLoadNextPage(selected)
//                        }
//                    }
//                }
//                Spacer()
//            }
//            .padding(.vertical, 12)
//        }
//    }
//    
//    func lowerItemCell(_ item: LowerItem) -> some View {
//        Button {
//            onSelectLowerItem(item)
//        } label: {
//            HStack(spacing: 12) {
//                thumbnail(for: item)
//                
//                VStack(alignment: .leading, spacing: 4) {
//                    Text(item.title)
//                        .font(.headline)
//                        .foregroundColor(.primary)
//                    
//                    if let subtitle = item.subtitle {
//                        Text(subtitle)
//                            .font(.subheadline)
//                            .foregroundColor(.secondary)
//                    }
//                }
//                
//                Spacer()
//            }
//        }
//    }
//    
//    var lowerSectionErrorPlaceholder: some View {
//        VStack(spacing: 12) {
//            Text("Не удалось загрузить данные")
//                .font(.headline)
//                .foregroundColor(.secondary)
//            
//            Button("Повторить") {
//                if let selected = selectedCarouselItem {
//                    onSelectCarouselItem(selected)
//                }
//            }
//            .padding(.horizontal, 16)
//            .padding(.vertical, 8)
//            .background(Color.blue.opacity(0.2))
//            .cornerRadius(8)
//        }
//        .padding(.top, 40)
//    }
//}



//import SwiftUI
//import Combine
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    @Published var viewState: DropeState = .loading
//    @Published var lastUpdated: Date? = nil
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    private var cancellables = Set<AnyCancellable>()
//    private var isDropListLoaded = false
//    private var isRefreshing = false
//    private var currentSelectionRequestID = UUID()
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//        
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//    
//    // MARK: - Refresh
//    
//    func refreshDropList() async {
//        isRefreshing = true
//        defer { isRefreshing = false }
//        
//        do {
//            let dropData = try await dropListDataSource.loadInitialDropList()
//            
//            let normalized = DropData(
//                topSection: dropData.topSection,
//                carouselItems: dropData.carouselItems,
//                initialLowerSection: dropData.initialLowerSection,
//                selectedItem: dropData.selectedItem,
//                isLowerSectionLoading: false,
//                footerState: dropData.initialLowerSection.hasMore ? .idle : .idle
//            )
//            
//            viewState = .contentList(normalized)
//            
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//            viewState = .errorList("Не удалось обновить данные")
//        }
//    }
//    
//    // MARK: - Pagination
//    
//    func loadNextPage(for item: CarouselItem) async {
//        guard case .contentList(let currentDropData) = viewState else { return }
//        
//        // если больше нечего грузить — выходим
//        guard currentDropData.initialLowerSection.hasMore else { return }
//        
//        // ставим footer в состояние загрузки
//        let loadingDropData = DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: currentDropData.initialLowerSection,
//            selectedItem: currentDropData.selectedItem,
//            isLowerSectionLoading: false,
//            footerState: .loading
//        )
//        viewState = .contentList(loadingDropData)
//        
//        do {
//            // DataSource сам защищает от гонок и сам делает merge
//            if let mergedPage = try await dropListDataSource.loadNextPageIfNeeded(for: item) {
//                
//                let newDropData = DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: mergedPage,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: mergedPage.hasMore ? .idle : .idle
//                )
//                
//                viewState = .contentList(newDropData)
//                
//            } else {
//                // DataSource вернул nil → либо гонка, либо нечего грузить
//                let newDropData = DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: currentDropData.initialLowerSection,
//                    selectedItem: currentDropData.selectedItem,
//                    isLowerSectionLoading: false,
//                    footerState: .idle
//                )
//                viewState = .contentList(newDropData)
//            }
//            
//        } catch {
//            let _ = dropListDataSource.handleError(error)
//            
//            let errorDropData = DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: currentDropData.initialLowerSection,
//                selectedItem: currentDropData.selectedItem,
//                isLowerSectionLoading: false,
//                footerState: .error("Не удалось загрузить данные")
//            )
//            
//            viewState = .contentList(errorDropData)
//        }
//    }
//}
















//    func didSelectCarouselItem(_ item: CarouselItem) async {
//        guard case .contentList(let currentDropData) = viewState else { return }
//
//        do {
//            let page = try await dropListDataSource.selectCarouselItem(item)
//
//            print("func didSelectCarouselItem - fetch count - \(page.items.count) elements for \(item.id)")
//
//            let newDropData = DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: page,
//                selectedItem: item
//            )
//
//            await MainActor.run {
//                viewState = .contentList(newDropData)
//            }
//
//        } catch {
//
//            let _ = dropListDataSource.handleError(error)
//
//            await MainActor.run {
//                viewState = .contentList(
//                    DropData(
//                        topSection: currentDropData.topSection,
//                        carouselItems: currentDropData.carouselItems,
//                        initialLowerSection: LowerSectionPage(
//                            items: [],
//                            lastDocumentSnapshot: nil,
//                            hasMore: false
//                        ),
//                        selectedItem: item
//                    )
//                )
//            }
//        }
//    }



//func didSelectCarouselItem(_ item: CarouselItem) async {
//        guard case .contentList(let currentDropData) = viewState else { return }
//
//        // 1. Проверяем кэш
//        if let cached = dataSource.lowerPagesCache[item.id] {
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: cached,
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//            return
//        }
//
//        // 2. Кэша нет → показываем loader
//        viewState = .contentList(
//            DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                selectedItem: item,
//                isLowerSectionLoading: true
//            )
//        )
//
//        // 3. Грузим данные
//        do {
//            let page = try await dataSource.selectCarouselItem(item)
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: page,
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//
//        } catch {
//            let _ = dataSource.handleError(error)
//
//            viewState = .contentList(
//                DropData(
//                    topSection: currentDropData.topSection,
//                    carouselItems: currentDropData.carouselItems,
//                    initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false),
//                    selectedItem: item,
//                    isLowerSectionLoading: false
//                )
//            )
//        }
//    }


//@ViewBuilder
//var lowerSection: some View {
//
//    if data.isLowerSectionLoading {
//        VStack(spacing: 12) {
//            ProgressView()
//            Text("Загрузка...")
//                .foregroundColor(.secondary)
//        }
//        .frame(maxWidth: .infinity, minHeight: 200)
//    }
//
//    else if data.initialLowerSection.items.isEmpty {
//        VStack(spacing: 12) {
//            Text("Не удалось загрузить данные")
//            Button("Повторить") {
//                if let selected = selectedCarouselItem {
//                    onSelectCarouselItem(selected)
//                }
//            }
//        }
//        .padding(.top, 40)
//    }
//
//    else {
//        LazyVStack(spacing: 16) {
//            ForEach(data.initialLowerSection.items) { item in
//                lowerItemCell(item)
//            }
//
//            if data.initialLowerSection.hasMore {
//                footerLoader
//            }
//        }
//        .padding(.horizontal)
//    }
//}

//struct DropData {
//    let topSection: TopSectionModel
//    let carouselItems: [CarouselItem]
//    let initialLowerSection: LowerSectionPage
//    let selectedItem: CarouselItem
//    let isLowerSectionLoading: Bool
//}



// MARK: - implemintation new methods

// при смене carouselItem
// я боюсь что при смене carouselItem отработает  case .contentList(let dropData):
// будет создан новый DroplistCompositView и его selectedCarouselItem = data.carouselItems.first
// то есть данные в нижней секции изменяться а индикатор выбранного carouselItem всегда будет на первом элементе в carouselItem


//func didSelectCarouselItem(_ item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//
//    do {
//        let page = try await dropListDataSource.selectCarouselItem(item)
//
//        let newDropData = DropData(
//            topSection: currentDropData.topSection,
//            carouselItems: currentDropData.carouselItems,
//            initialLowerSection: page
//        )
//
//        await MainActor.run {
//            viewState = .contentList(newDropData)
//        }
//    } catch {
//        let message = "Не удалось загрузить данные для выбранного раздела"
//        await MainActor.run {
//            viewState = .errorList(message)
//        }
//    }
//}
//
//onSelectCarouselItem: { carouselItem in
//    Task { await viewModel.didSelectCarouselItem(carouselItem) }
//}
//
//func loadNextPage(for item: CarouselItem) async {
//    guard case .contentList(let currentDropData) = viewState else { return }
//
//    do {
//        if let nextPage = try await dropListDataSource.loadNextPageIfNeeded(for: item) {
//            let newDropData = DropData(
//                topSection: currentDropData.topSection,
//                carouselItems: currentDropData.carouselItems,
//                initialLowerSection: nextPage
//            )
//
//            await MainActor.run {
//                viewState = .contentList(newDropData)
//            }
//        } else {
//            // Нет следующей страницы — просто игнорируем
//        }
//    } catch {
//        let _ = dropListDataSource.handleError(error) // или через errorHandler
//        // UI можно не ломать, пагинация — мягкая
//    }
//}
//
//onLoadNextPage: { carouselItem in
//    Task { await viewModel.loadNextPage(for: carouselItem) }
//}





// MARK: - before fetchDataDroplist + refresh

//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    @Published var viewState: DropeState = .loading
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    private var cancellables = Set<AnyCancellable>()
//
//    private(set) var myTracks: [MyTrackCloud] = []
//    private var isDropListLoaded = false
//    private var isFetching = false
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    // MARK: - DropList initial load
//
//    func fetchDataDroplist() async {
//        guard !isDropListLoaded, !isFetching else { return }
//        isDropListLoaded = true
//        isFetching = true
//        defer { isFetching = false }
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        switch result {
//        case .success(let dropData):
//            viewState = .contentList(dropData)
//        case .failure(let userError):
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    func retryFetchDataDroplist() {
//        isDropListLoaded = false
//        Task {
//            await fetchDataDroplist()
//        }
//    }
//
//    func refreshDropList() async {
//        do {
//            let page = try await dropListDataSource.refreshCurrentItem()
//            if case .contentList(let dropData) = viewState {
//                let updated = DropData(
//                    topSections: dropData.topSections,
//                    carouselItems: dropData.carouselItems,
//                    initialLowerSection: page
//                )
//                viewState = .contentList(updated)
//            }
//        } catch {
//            // мягкий refresh — не ломаем UI, можно добавить toast/alert при необходимости
//            print("DropList refresh failed: \(error.localizedDescription)")
//        }
//    }
//
//    // MARK: - Handle AppSessionManager state
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task {
//                await fetchDataDroplist()
//            }
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//}







// MARK: - before real DropList API



//
//import Combine
//import SwiftUI
//
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//
//
//final class DroplistViewModel: ObservableObject {
//    
//    @Published var viewState: DropeState = .loading
//    
//    private let sessionManager: AppSessionManager
//    private var cancellables = Set<AnyCancellable>()
//    
//    private(set) var myTracks: [MyTrackCloud] = []
//    private var isDropListLoaded = false
//    
//    init(sessionManager: AppSessionManager) {
//        self.sessionManager = sessionManager
//        print("init HomeContentView + HomeContentViewModel")
//        
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//    
//    deinit {
//        print("deinit HomeContentView + HomeContentViewModel")
//    }
//    
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//    
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//    
//    func retry() {
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//    
//    // MARK: - DropList
//
//
//func fetchDataDroplist() {
//    guard !isDropListLoaded else { return }
//    isDropListLoaded = true
//    
//    //  вызов func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData
//    // но он не ворзвращает result - нужно возвращать result
//    loadDropList(isInitial: true) { [weak self] result in
//        switch result {
//        case .success(let dropData):
//            self?.viewState = .contentList(dropData)
//        case .failure(let error):
//            self?.viewState = .errorList(error.localizedDescription)
//        }
//    }
//}
//
//    
//    func retryFetchDataDroplist() {
//        isDropListLoaded = false
//        fetchDataDroplist()
//    }
//    
//func refreshDropList() {
//    loadDropList(isInitial: false) { [weak self] result in
//        switch result {
//        case .success(let dropData):
//            self?.viewState = .contentList(dropData)
//        case .failure(let error):
//            print("DropList refresh failed: \(error.localizedDescription)")
//        }
//    }
//}
//
//    
//    // MARK: - Handle HomeManager state
//    
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//            
//        case .loading:
//            viewState = .loading
//            
//        case .error(let message):
//            viewState = .error(message)
//            
//        case .myTracks(let tracks):
//            // Сохраняем треки, но НЕ меняем viewState
//            myTracks = tracks
//            fetchDataDroplist()
//            
//        case .contentList, .errorList:
//            break
//        }
//    }
//    
//    // MARK: - Abstract DropList API
//    
//private func loadDropList(
//    isInitial: Bool,
//    completion: @escaping (Result<DropData, Error>) -> Void
//) {
//    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
//        completion(.success(DropData(topSections: [], carouselItems: [], initialLowerSection: LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: true))))
//    }
//}
//}
















// MARK: - Shared version new implemintation 20.05

//
//// DropListFirestoreService.swift
//
//import Foundation
//import FirebaseFirestore
//import FirebaseFirestoreSwift
//
//final class DropListFirestoreService: DropListFirestoreServiceProtocol {
//
//    private let db: Firestore
//    private let errorHandler: ErrorDiagnosticsProtocol
//
//    init(
//        db: Firestore = Firestore.firestore(),
//        errorHandler: ErrorDiagnosticsProtocol
//    ) {
//        self.db = db
//        self.errorHandler = errorHandler
//    }
//
//    // MARK: - Top Sections
//
//    func fetchTopSections() async throws -> [TopSectionModel] {
//        // Пока заглушка — при реальном запросе можно повторить паттерн с withCheckedThrowingContinuation
//        return []
//    }
//
//    // MARK: - Carousel Items
//
//    func fetchCarouselItems() async throws -> [CarouselItem] {
//        // Статическая карусель (можно вынести в Firestore при желании)
//        return [
//            CarouselItem(id: "droplist",   title: "Droplist",                type: .droplist),
//            CarouselItem(id: "all_tracks", title: "All tracks for Droplist", type: .allTracks),
//            CarouselItem(id: "gym",        title: "GYM",                     type: .gym),
//            CarouselItem(id: "party",      title: "Party",                   type: .party),
//            CarouselItem(id: "rnb",        title: "R&B",                     type: .rnb)
//        ]
//    }
//
//    // MARK: - Lower Section (Initial Page)
//
//    func fetchInitialLowerPage(
//        for item: CarouselItem,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(
//                after: nil,
//                pageSize: pageSize
//            )
//
//        case .allTracks:
//            return try await fetchTracksPage(
//                tag: nil,
//                pageSize: pageSize,
//                after: nil
//            )
//
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(
//                tag: item.type.rawValue,
//                pageSize: pageSize,
//                after: nil
//            )
//        }
//    }
//
//    // MARK: - Lower Section (Next Page)
//
//    func fetchNextLowerPage(
//        for item: CarouselItem,
//        after lastSnapshot: DocumentSnapshot,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//
//        case .allTracks:
//            return try await fetchTracksPage(
//                tag: nil,
//                pageSize: pageSize,
//                after: lastSnapshot
//            )
//
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(
//                tag: item.type.rawValue,
//                pageSize: pageSize,
//                after: lastSnapshot
//            )
//        }
//    }
//
//    // MARK: - Private: Playlists Page (droplist)
//
//    private func fetchPlaylistsPage(
//        after lastSnapshot: DocumentSnapshot?,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//
//        try await withCheckedThrowingContinuation { continuation in
//            var query: Query = db.collection("droplist")
//                .order(by: "createdAt", descending: true)
//                .limit(to: pageSize)
//
//            if let lastSnapshot {
//                query = query.start(afterDocument: lastSnapshot)
//            }
//
//            query.getDocuments { [weak self] snapshot, error in
//                guard let self else { return }
//
//                if let error {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: error,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                guard let snapshot else {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.nilSnapshot,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                if snapshot.documents.isEmpty {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.emptyResult,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                let docs: [PlaylistDoc] = snapshot.documents.compactMap { doc in
//                    do {
//                        var playlist = try doc.data(as: PlaylistDoc.self)
//                        playlist = PlaylistDoc(
//                            id: doc.documentID,
//                            playlistId: playlist.playlistId,
//                            title: playlist.title,
//                            description: playlist.description,
//                            coverImageURL: playlist.coverImageURL,
//                            trackCount: playlist.trackCount,
//                            createdAt: playlist.createdAt
//                        )
//                        return playlist
//                    } catch {
//                        let _ = self.errorHandler.handle(
//                            error: error,
//                            context: "\(ErrorContext.DropListFirestoreService_fetchPlaylistsPage.rawValue) | documentID: \(doc.documentID)"
//                        )
//                        return nil
//                    }
//                }
//
//                if docs.isEmpty {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.emptyResult,
//                            context: .DropListFirestoreService_fetchPlaylistsPage
//                        )
//                    )
//                    return
//                }
//
//                let items: [LowerItem] = docs.map { playlist in
//                    let coverURL = playlist.coverImageURL.flatMap { URL(string: $0) }
//
//                    return LowerItem(
//                        id: playlist.playlistId,
//                        title: playlist.title,
//                        subtitle: playlist.description,
//                        coverImageURL: coverURL,
//                        thumbnailURL: nil,
//                        durationISO8601: nil,
//                        trackCount: playlist.trackCount,
//                        isTrack: false
//                    )
//                }
//
//                let last = snapshot.documents.last
//                let hasMore = snapshot.documents.count == pageSize
//
//                continuation.resume(
//                    returning: LowerSectionPage(
//                        items: items,
//                        lastDocumentSnapshot: last,
//                        hasMore: hasMore
//                    )
//                )
//            }
//        }
//    }
//
//    // MARK: - Private: Tracks Page (dropTracks)
//
//    private func fetchTracksPage(
//        tag: String?,
//        pageSize: Int,
//        after lastSnapshot: DocumentSnapshot?
//    ) async throws -> LowerSectionPage {
//
//        try await withCheckedThrowingContinuation { continuation in
//            var query: Query = db.collection("dropTracks")
//
//            if let tag {
//                query = query.whereField("tags", arrayContains: tag)
//            }
//
//            query = query
//                .order(by: "createdAt", descending: true)
//                .limit(to: pageSize)
//
//            if let lastSnapshot {
//                query = query.start(afterDocument: lastSnapshot)
//            }
//
//            query.getDocuments { [weak self] snapshot, error in
//                guard let self else { return }
//
//                if let error {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: error,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                guard let snapshot else {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.nilSnapshot,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                if snapshot.documents.isEmpty {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.emptyResult,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                let docs: [TrackDoc] = snapshot.documents.compactMap { doc in
//                    do {
//                        var track = try doc.data(as: TrackDoc.self)
//                        track = TrackDoc(
//                            id: doc.documentID,
//                            videoId: track.videoId,
//                            title: track.title,
//                            artist: track.artist,
//                            thumbnailURL: track.thumbnailURL,
//                            durationISO8601: track.durationISO8601,
//                            tags: track.tags,
//                            playlists: track.playlists,
//                            createdAt: track.createdAt,
//                            searchKeywords: track.searchKeywords
//                        )
//                        return track
//                    } catch {
//                        let _ = self.errorHandler.handle(
//                            error: error,
//                            context: "\(ErrorContext.DropListFirestoreService_fetchTracksPage.rawValue) | documentID: \(doc.documentID)"
//                        )
//                        return nil
//                    }
//                }
//
//                if docs.isEmpty {
//                    continuation.resume(
//                        throwing: FirestoreGetServiceError(
//                            underlying: AppInternalError.emptyResult,
//                            context: .DropListFirestoreService_fetchTracksPage
//                        )
//                    )
//                    return
//                }
//
//                let items: [LowerItem] = docs.map { track in
//                    let thumbURL = track.thumbnailURL.flatMap { URL(string: $0) }
//
//                    return LowerItem(
//                        id: track.videoId,
//                        title: track.title,
//                        subtitle: track.artist,
//                        coverImageURL: nil,
//                        thumbnailURL: thumbURL,
//                        durationISO8601: track.durationISO8601,
//                        trackCount: nil,
//                        isTrack: true
//                    )
//                }
//
//                let last = snapshot.documents.last
//                let hasMore = snapshot.documents.count == pageSize
//
//                continuation.resume(
//                    returning: LowerSectionPage(
//                        items: items,
//                        lastDocumentSnapshot: last,
//                        hasMore: hasMore
//                    )
//                )
//            }
//        }
//    }
//}
//
//
//// DropListDataSource.swift
//
//import Foundation
//import FirebaseFirestore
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
//    private var lowerPagesCache: [String: LowerSectionPage] = [:]
//    private(set) var currentItem: CarouselItem?
//
//    // MARK: - Init
//
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        errorHandler: ErrorDiagnosticsProtocol,
//        alertManager: AlertManager = .shared,
//        pageSize: Int = 20
//    ) {
//        self.firestoreService = firestoreService
//        this.errorHandler = errorHandler
//        self.alertManager = alertManager
//        self.pageSize = pageSize
//    }
//
//    // MARK: - Public API
//
//    /// Первичная загрузка Droplist:
//    /// - topSections
//    /// - carouselItems
//    /// - первая страница нижней секции
//    func loadInitialDropList(
//        defaultSelectedIndex: Int = 0
//    ) async -> Result<DropData, DropListUserFacingError> {
//        do {
//            async let topTask: [TopSectionModel] = firestoreService.fetchTopSections()
//            async let carouselTask: [CarouselItem] = firestoreService.fetchCarouselItems()
//
//            let (topSections, carouselItems) = try await (topTask, carouselTask)
//
//            guard !carouselItems.isEmpty else {
//                let message = handleError(
//                    FirestoreGetServiceError(
//                        underlying: AppInternalError.emptyResult,
//                        context: .DropListDataSource_loadInitialDropList
//                    )
//                )
//                return .failure(DropListUserFacingError(message: message))
//            }
//
//            let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//            let selected = carouselItems[index]
//            currentItem = selected
//
//            let firstPage = try await firestoreService.fetchInitialLowerPage(
//                for: selected,
//                pageSize: pageSize
//            )
//
//            lowerPagesCache[selected.id] = firstPage
//
//            let dropData = DropData(
//                topSections: topSections,
//                carouselItems: carouselItems,
//                initialLowerSection: firstPage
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
//    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//        currentItem = item
//
//        if let cached = lowerPagesCache[item.id] {
//            return cached
//        }
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        lowerPagesCache[item.id] = firstPage
//        return firstPage
//    }
//
//    func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? {
//        guard let currentPage = lowerPagesCache[item.id] else {
//            return nil
//        }
//
//        guard currentPage.hasMore,
//              let lastSnapshot = currentPage.lastDocumentSnapshot else {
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
//
//    func refreshCurrentItem() async throws -> LowerSectionPage {
//        guard let item = currentItem else {
//            throw NSError(domain: "DropListDataSource", code: -1, userInfo: [
//                NSLocalizedDescriptionKey: "No current carousel item selected"
//            ])
//        }
//
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//
//        lowerPagesCache[item.id] = firstPage
//        return firstPage
//    }
//
//    // MARK: - Error Handling
//
//    private func handleError(_ error: Error) -> String {
//        if let serviceError = error as? FirestoreGetServiceError {
//            let combinedContext =
//            "\(serviceError.context.rawValue) | \(ErrorContext.DropListDataSource_loadInitialDropList_DropListFirestoreService.rawValue)"
//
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
//
//
//// DroplistViewModel.swift
//
//import Combine
//import Foundation
//
//enum DropeState {
//    case loading
//    case error(String)
//    case myTracks([MyTrackCloud])
//    case errorList(String)
//    case contentList(DropData)
//}
//
//extension DropeState {
//    var isError: Bool {
//        switch self {
//        case .error, .errorList:
//            return true
//        default:
//            return false
//        }
//    }
//}
//
//@MainActor
//final class DroplistViewModel: ObservableObject {
//
//    @Published var viewState: DropeState = .loading
//
//    private let sessionManager: AppSessionManager
//    private let dropListDataSource: DropListDataSource
//
//    private var cancellables = Set<AnyCancellable>()
//
//    private(set) var myTracks: [MyTrackCloud] = []
//    private var isDropListLoaded = false
//    private var isFetching = false
//
//    init(
//        sessionManager: AppSessionManager,
//        dropListDataSource: DropListDataSource
//    ) {
//        self.sessionManager = sessionManager
//        self.dropListDataSource = dropListDataSource
//
//        sessionManager.statePublisher
//            .compactMap { $0 }
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleHomeManagerState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    deinit {
//        print("deinit DroplistViewModel")
//    }
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    func setRetryHandler(_ handler: GlobalRetryHandler) {
//        sessionManager.setRetryHandler(handler)
//    }
//
//    func retry() {
//        myTracks = []
//        isDropListLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    // MARK: - DropList initial load
//
//    func fetchDataDroplist() async {
//        guard !isDropListLoaded, !isFetching else { return }
//
//        isFetching = true
//        defer { isFetching = false }
//
//        let result = await dropListDataSource.loadInitialDropList()
//
//        switch result {
//        case .success(let dropData):
//            isDropListLoaded = true
//            viewState = .contentList(dropData)
//        case .failure(let userError):
//            viewState = .errorList(userError.message)
//        }
//    }
//
//    func retryFetchDataDroplist() {
//        isDropListLoaded = false
//        Task {
//            await fetchDataDroplist()
//        }
//    }
//
//    func refreshDropList() async {
//        do {
//            let page = try await dropListDataSource.refreshCurrentItem()
//            if case .contentList(let dropData) = viewState {
//                let updated = DropData(
//                    topSections: dropData.topSections,
//                    carouselItems: dropData.carouselItems,
//                    initialLowerSection: page
//                )
//                viewState = .contentList(updated)
//            }
//        } catch {
//            // мягкий refresh — не ломаем UI, можно добавить toast/alert при необходимости
//            print("DropList refresh failed: \(error.localizedDescription)")
//        }
//    }
//
//    // MARK: - Handle AppSessionManager state
//
//    private func handleHomeManagerState(_ state: DropeState) {
//        switch state {
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            myTracks = tracks
//            Task {
//                await fetchDataDroplist()
//            }
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//}











// MARK: - HomeContentViewModel


//import Foundation
//import Combine
//import SwiftUI
//import FirebaseFirestore
//
//@MainActor
//final class HomeContentViewModel: ObservableObject {
//
//    // MARK: - Published UI State
//
//    @Published var viewState: ViewState = .loading
//
//    // MARK: - Dependencies
//
//    private let sessionManager: AppSessionManager        // бывший HomeManager
//    private let managerCRUDS: CRUDSManager
//    private let dropDataSource: DropListDataSource
//
//    // MARK: - Internal State
//
//    private var cancellables = Set<AnyCancellable>()
//    private var isInitialLoaded = false
//
//    // MARK: - Init
//
//    init(
//        sessionManager: AppSessionManager,
//        managerCRUDS: CRUDSManager,
//        firestoreService: DropListFirestoreServiceProtocol
//    ) {
//        self.sessionManager = sessionManager
//        self.managerCRUDS = managerCRUDS
//        self.dropDataSource = DropListDataSource(
//            firestoreService: firestoreService,
//            pageSize: 20
//        )
//
//        observeSessionState()
//    }
//
//    deinit {
//        print("deinit HomeContentViewModel")
//    }
//
//    // MARK: - Observe AppSessionManager
//
//    private func observeSessionState() {
//        sessionManager.statePublisher
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleSessionState(state)
//            }
//            .store(in: &cancellables)
//    }
//
//    private func handleSessionState(_ state: ViewState) {
//        switch state {
//        case .loading:
//            viewState = .loading
//
//        case .error(let message):
//            viewState = .error(message)
//
//        case .myTracks(let tracks):
//            // Треки нужны только для бизнес‑логики (например, сравнение videoId)
//            // UI не показывает myTracks → не меняем viewState
//            sessionManager.cacheMyTracks(tracks)
//
//            // Первичная загрузка Droplist
//            if !isInitialLoaded {
//                Task { await self.loadInitial() }
//            }
//
//        case .contentList, .errorList:
//            break
//        }
//    }
//
//    // MARK: - Initial Load
//
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//
//    private func loadInitial() async {
//        do {
//            let dropData = try await dropDataSource.loadInitialDropList(defaultSelectedIndex: 0)
//            viewState = .contentList(dropData)
//            isInitialLoaded = true
//        } catch {
//            viewState = .errorList(error.localizedDescription)
//        }
//    }
//
//    // MARK: - Retry
//
//    func retry() {
//        isInitialLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//
//    func retryFetchDataDroplist() {
//        Task { await loadInitial() }
//    }
//
//    // MARK: - Refresh (Pull-to-Refresh)
//
//    func refreshDropList() {
//        Task {
//            do {
//                let page = try await dropDataSource.refreshCurrentItem()
//
//                guard case .contentList(let oldData) = viewState else { return }
//
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: page
//                )
//
//                viewState = .contentList(newData)
//
//            } catch {
//                print("Refresh failed: \(error.localizedDescription)")
//            }
//        }
//    }
//
//    // MARK: - Carousel Selection
//
//    func didSelectCarouselItem(_ item: CarouselItem) {
//        Task {
//            do {
//                let page = try await dropDataSource.selectCarouselItem(item)
//
//                guard case .contentList(let oldData) = viewState else { return }
//
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: page
//                )
//
//                viewState = .contentList(newData)
//
//            } catch {
//                viewState = .errorList(error.localizedDescription)
//            }
//        }
//    }
//
//    // MARK: - Pagination
//
//    func loadNextPageIfNeeded(for item: CarouselItem) {
//        Task {
//            do {
//                guard let newPage = try await dropDataSource.loadNextPageIfNeeded(for: item) else { return }
//
//                guard case .contentList(let oldData) = viewState else { return }
//
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: newPage
//                )
//
//                viewState = .contentList(newData)
//
//            } catch {
//                print("Pagination failed: \(error.localizedDescription)")
//            }
//        }
//    }
//}
//











// по этому блоку вопрсы

// 1. Смогу ли я получать из tracks выборку по запросу через APi Firebase - то есть к примеру обратится к коллекции tracks и поолучить сразу все треки которые имеют поле со значением GYM к примеру (то есть тут еще важно понимать что я бы хотел экономить на квотах при таком запросе - то есть получить при таком запросе от сети не все треки и на клиенте их отфильтровать по полям а именнно получить уже отфильрованные данные с сервера ?)
// У меня тариф Blaze - достуно ли такое APi Firebase для фильтрации данных из коллекции, сколько стоит такой запрос? ???

// 2. У меня на нижней секции для All tracks for Droplist будет стоять поисковая строка reserch - то есть я хочу через нее искать к примеру все треки по названию артиста или трека в моей коллекции(tracks)  Могу ли я получать из коллекции tracks такую выборку??? доступна ли она будет на  тарифе Blaze, сколько стоит такой запрос? И нужно понимать что у нас стоит погинация на получение данных для нижней секции - то есть нам нужно будет это учитывать при reserch - то есть нам нужно будет обращаться не к кданным которые сохранены в памяти а именно к колекции tracks! - дай мне реализацию такого функционала именно для класса который ходит в сеть по запросу!

// 3. По поводу полей в playlists нам нужно обязательно добавить поле playlistId или возможно {playlistId} (document) уже будет назван как playlistId? playlistId - это реальный id в плейлисте на моем канале youtube в котором будет лежать плейлист с треками - это нужно для того что бы пользователь имел возможность сделать дееп линк на мой плейлист в канале и послушать треки  к примеру без реклаимы и в фоне!
// продумай это!

// 4. Давай поговорим про thumbnailURL для каждого трека!
// смотри какая у нас тактика - я мсначало нахожу трек в сети составляю плэйлист на моем youtube music далее через специальную админку обращаюсь к своему плэйлисту и делаю парсинг данных о треки после чего эти данные сохраняю уже в playlists (collection) + tracks (collection) !
// вопрос вот какой - мои thumbnailURL лежат в базе но вдруг артист поменяет thumbnailURL на youtube music ? получается у меня будет не валидный thumbnailURL ? и могу ли я создать coverImageURL сам из этих картинок по thumbnailURL сохранить эту картинку(coverImage) у себя на Storage и уже на нее добавить ссылку в coverImageURL ? Это законно ?



//отлично ! я разобрал твою кодовую базу по реализации DropListDataSource и теперь мне она понятно и вприципе мне нравится ее логика! теперь прежде чем перейти к реализации сущности -  firestore: DropListFirestoreServiceProtocol ! нам нужно поговорить про нашу структуру данных в cloudFirestore и о том какие данные мы будем от туда получать и в какие модели их преобразовывать что бы отобразить на UI! Первое с чего хотелось бы начать это эще раз проговарить какие мы данные отображаем в нижней секции для каждого item в средней секции! для item средней секции Droplist мы получаем обьекты которые отображаются в ячейки нижней секции как картинка и два текстовых поля, одно из текстовых полей лежит поверх картинки а второе текстовое поле лежит под картинкой на нашем UI ячейки - по сути это один плейлист и по нажатию на эту ячейку мы переходим на View который является плеером и в нем будут отображены те музыкальные треки которые лежали в этом плэйлисте! так же нужно сказать что наш картинка плэйлиста (imageURL то что на скрин шоте - этого поля в реальности не будет) она не известна нам зарание( ну или как ты сам мне сказал лучше не хранить данные артистов с youtube music у себя в базе) и мы должны ее скомпелировать из картинок треков которые лежат  в коллекции tracks в документе каждого трека под полем thumbnailURL то есть поидее мы должны скомпелировать из этих thumbnailURL картинку для нашего плэйлиста! давай еще раз получается наш LowerItem будет иметь стрктуру как на скрн шотах (только не забудь что imageURL то что на скрин шоте - этого поля в реальности не будет)! вот из каких обектов будет состоять наша нижняя секция для item Droplist средней секции! далее как ты уже понял item средней секции All tracks for Droplist будет состоять из треков всех плйлистов что у нас есть в Droplist - и тут у меня вопрос можем ли мы получить данные для эсекции All tracks for Droplist из того же источника в CloudFirestore из которого мы получаем данные для секции Droplist как на наших сриншотах! Так же хочу сказать что поля для track в CloudeFirestore это не предел и они для продакшена будут расширины новыми полями! В идеале хотелось бы получать данные для  item средней секции такие как GYM и Party ... использую тот же источник что мы используем для  Droplist но делать выборку к примеру по полям которые мы добавим в track в CloudeFirestore то есть там будут поля по которым можно будет идентифицировать к какой категории относится трек к GYM или Party например! Давай создадим универсальную модель для LowerItem учитывая вводные которые я тебе дал + хотелось бы иметь возможность из одного источника root collection Plylists(Droplists) наполнять данными все вкладки для items горизонтальной карусели (если это возможно технически) наша структура root collection Plylists(Droplists) идеально подходит для наполнения данными ленту Droplist Но можно ли будет наполнить из источника root collection Plylists(Droplists) ленту All tracks for Droplist и другие секции? я бы хотел профессионально организовать и потимизировать структуру данных в CloudFirestore для использования в моем приложении! дай мне реализацию как професиональный разработчик для боевого приложения учитывая мои кейсы



// MARK: - ferst version code base + pagination

//droplist (collection)
//└─ {playlistId}
//    ├─ playlistId: String
//    ├─ title: String
//    ├─ description: String
//    ├─ coverImageURL: String
//    ├─ trackCount: Int
//    ├─ createdAt: Timestamp
//    └─ tracks (subcollection)
//        └─ {videoId}
//            ├─ videoId: String
//            ├─ title: String
//            ├─ artist: String
//            ├─ thumbnailURL: String
//            ├─ durationISO8601: String
//            ├─ orderIndex: Int
//            ├─ createdAt: Timestamp
//
//dropTracks (collection)
//└─ {videoId}
//    ├─ videoId: String
//    ├─ title: String
//    ├─ artist: String
//    ├─ thumbnailURL: String
//    ├─ durationISO8601: String
//    ├─ playlists: [String]
//    ├─ tags: [String]
//    ├─ createdAt: Timestamp








// MARK: -  !!! Model !!!
 
//import Foundation
//import FirebaseFirestore
//
//// Общая модель, которую будет принимать DroplistCompositView
//struct DropData {
//    let topSections: [TopSectionModel]        // верхняя секция (небольшой объём)
//    let carouselItems: [CarouselItem]         // средняя секция (категории)
//    let initialLowerSection: LowerSectionPage // первая порция для дефолтного carousel item
//}
//
//// Верхняя секция
//struct TopSectionModel: Identifiable {
//    let id: String
//    let title: String
//    let items: [TopItem]
//}
//
//struct TopItem: Identifiable, Decodable {
//    let id: String
//    let title: String
//    let imageURL: URL?
//}
//
//// Элемент карусели (категория)
//struct CarouselItem: Identifiable, Decodable, Equatable {
//    let id: String
//    let title: String
//    let type: CarouselItemType
//}
//
//enum CarouselItemType: String, Decodable {
//    case droplist
//    case allTracks
//    case gym
//    case party
//    case rnb
//    // ... другие типы
//}
//
//// Нижняя секция — одна страница результатов + курсор для следующей
//struct LowerSectionPage {
//    let items: [LowerItem]
//    let lastDocumentSnapshot: DocumentSnapshot? // Firestore cursor
//    let hasMore: Bool
//}
//
//struct LowerItem: Identifiable, Decodable {
//    let id: String
//    let title: String
//    let subtitle: String?
//    let imageURL: URL?
//    // другие поля
//}
//























// MARK: - DropListDataSource



//import Foundation
//import FirebaseFirestore
//
//protocol DropListFirestoreServiceProtocol {
//    // Верхняя секция и карусель — небольшие запросы, можно параллельно
//    func fetchTopSections() async throws -> [TopSectionModel]
//    func fetchCarouselItems() async throws -> [CarouselItem]
//    
//    // Пагинация для нижней секции: pageSize и optional cursor (DocumentSnapshot)
//    func fetchLowerItems(for carouselItem: CarouselItem,
//                         pageSize: Int,
//                         after document: DocumentSnapshot?) async throws -> (items: [LowerItem], lastSnapshot: DocumentSnapshot?, hasMore: Bool)
//}




//import Foundation
//import FirebaseFirestore
//
//final class DropListDataSource {
//    private let firestore: DropListFirestoreServiceProtocol
//    private let pageSize: Int
//    
//    init(firestore: DropListFirestoreServiceProtocol, pageSize: Int = 20) {
//        self.firestore = firestore
//        self.pageSize = pageSize
//    }
//    
//    /// Первичная загрузка: topSections + carousel + первая страница для дефолтного item
//    /// defaultSelectedIndex — индекс item в carousel, для которого нужно загрузить первую страницу (обычно 0)
//    func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData {
//        // Параллельно загружаем верх и карусель
//        async let topSectionsTask = firestore.fetchTopSections()
//        async let carouselTask = firestore.fetchCarouselItems()
//        
//        let (topSections, carouselItems) = try await (topSectionsTask, carouselTask)
//        
//        // Защита: если carousel пуст — возвращаем пустую DropData
//        guard !carouselItems.isEmpty else {
//            let emptyLower = LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//            return DropData(topSections: topSections, carouselItems: carouselItems, initialLowerSection: emptyLower)
//        }
//        
//        // Выбираем дефолтный item (по индексу или 0)
//        let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//        let defaultItem = carouselItems[index]
//        
//        // Загружаем первую страницу для defaultItem
//        let (items, lastSnapshot, hasMore) = try await firestore.fetchLowerItems(for: defaultItem, pageSize: pageSize, after: nil)
//        let lowerPage = LowerSectionPage(items: items, lastDocumentSnapshot: lastSnapshot, hasMore: hasMore)
//        
//        return DropData(topSections: topSections, carouselItems: carouselItems, initialLowerSection: lowerPage)
//    }
//    
//    /// Загрузить следующую страницу для конкретного carouselItem
//    func loadNextPage(for item: CarouselItem, after lastSnapshot: DocumentSnapshot?) async throws -> LowerSectionPage {
//        let (items, lastSnapshotNew, hasMore) = try await firestore.fetchLowerItems(for: item, pageSize: pageSize, after: lastSnapshot)
//        return LowerSectionPage(items: items, lastDocumentSnapshot: lastSnapshotNew, hasMore: hasMore)
//    }
//    
//    /// Загрузить первую страницу для выбранного carouselItem (при смене категории)
//    func loadFirstPage(for item: CarouselItem) async throws -> LowerSectionPage {
//        let (items, lastSnapshot, hasMore) = try await firestore.fetchLowerItems(for: item, pageSize: pageSize, after: nil)
//        return LowerSectionPage(items: items, lastDocumentSnapshot: lastSnapshot, hasMore: hasMore)
//    }
//}

















// MARK: - DroplistViewModel




//final class HomeContentViewModel: ObservableObject {
//    // ... существующие поля
//    
//    private let dropListDataSource: DropListDataSource
//    // Храним состояние нижней секции для текущего выбранного carouselItem
//    private var lowerSectionStateByItem: [String: LowerSectionPage] = [:] // key = carouselItem.id
//    private var currentSelectedCarouselItem: CarouselItem?
//    
//    init(homeManager: HomeManager,
//         managerCRUDS: CRUDSManager,
//         dropListFirestoreService: DropListFirestoreServiceProtocol) {
//        self.homeManager = homeManager
//        self.managerCRUDS = managerCRUDS
//        self.dropListDataSource = DropListDataSource(firestore: dropListFirestoreService, pageSize: 20)
//        // подписки...
//    }
//    
//    // MARK: - DropList (реализация через data source)
//    
//    private func performFetchDropList(
//        completion: @escaping (Result<DropData, Error>) -> Void
//    ) {
//        Task {
//            do {
//                let dropData = try await dropListDataSource.loadInitialDropList(defaultSelectedIndex: 0)
//                
//                // Сохраняем initial lower page для выбранного item
//                if let firstItem = dropData.carouselItems.first {
//                    currentSelectedCarouselItem = firstItem
//                    lowerSectionStateByItem[firstItem.id] = dropData.initialLowerSection
//                }
//                
//                await MainActor.run {
//                    completion(.success(dropData))
//                }
//            } catch {
//                await MainActor.run {
//                    completion(.failure(error))
//                }
//            }
//        }
//    }
//    
//    private func performGetDropList(
//        completion: @escaping (Result<DropData, Error>) -> Void
//    ) {
//        // getDataDroplist — мягкий refresh: если уже есть DropData, обновляем carousel/topSections and keep UI if fails
//        Task {
//            do {
//                // Попробуем обновить topSections и carousel
//                async let topSectionsTask = dropListDataSource.firestore.fetchTopSections()
//                async let carouselTask = dropListDataSource.firestore.fetchCarouselItems()
//                let (topSections, carouselItems) = try await (topSectionsTask, carouselTask)
//                
//                // Если есть текущий выбранный item — обновим его страницу (first page)
//                var initialLower = LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//                if let selected = currentSelectedCarouselItem {
//                    // Попробуем загрузить первую страницу для текущего выбранного item
//                    let page = try await dropListDataSource.loadFirstPage(for: selected)
//                    lowerSectionStateByItem[selected.id] = page
//                    initialLower = page
//                } else if let first = carouselItems.first {
//                    currentSelectedCarouselItem = first
//                    let page = try await dropListDataSource.loadFirstPage(for: first)
//                    lowerSectionStateByItem[first.id] = page
//                    initialLower = page
//                }
//                
//                let dropData = DropData(topSections: topSections, carouselItems: carouselItems, initialLowerSection: initialLower)
//                await MainActor.run {
//                    completion(.success(dropData))
//                }
//            } catch {
//                // Мягкая ошибка: не переводим UI в errorList, возвращаем failure чтобы вызывающий мог решить как показать toast
//                await MainActor.run {
//                    completion(.failure(error))
//                }
//            }
//        }
//    }
//    
//    // Вызов при прокрутке вниз: подгрузить следующую страницу
//    func loadNextPageIfNeeded(for item: CarouselItem) {
//        guard let page = lowerSectionStateByItem[item.id], page.hasMore else { return }
//        // уже загружено, берем lastSnapshot
//        let lastSnapshot = page.lastDocumentSnapshot
//        Task {
//            do {
//                let nextPage = try await dropListDataSource.loadNextPage(for: item, after: lastSnapshot)
//                // объединяем
//                var merged = page.items
//                merged.append(contentsOf: nextPage.items)
//                let newPage = LowerSectionPage(items: merged, lastDocumentSnapshot: nextPage.lastDocumentSnapshot, hasMore: nextPage.hasMore)
//                lowerSectionStateByItem[item.id] = newPage
//                
//                // Если текущий выбранный item — обновляем UI
//                if currentSelectedCarouselItem?.id == item.id {
//                    await MainActor.run {
//                        self.viewState = .contentList(DropData(topSections: [], carouselItems: [], initialLowerSection: newPage))
//                        // Примечание: лучше иметь отдельную структуру DropData для incremental updates,
//                        // здесь для простоты мы обновляем contentList с новой lower page.
//                    }
//                }
//            } catch {
//                print("Failed to load next page: \(error.localizedDescription)")
//            }
//        }
//    }
//    
//    // При смене item в карусели
//    func didSelectCarouselItem(_ item: CarouselItem) {
//        currentSelectedCarouselItem = item
//        // Если уже есть сохранённая страница — показываем её
//        if let page = lowerSectionStateByItem[item.id] {
//            viewState = .contentList(DropData(topSections: [], carouselItems: [], initialLowerSection: page))
//            return
//        }
//        // Иначе — загружаем первую страницу для этого item
//        Task {
//            do {
//                let page = try await dropListDataSource.loadFirstPage(for: item)
//                lowerSectionStateByItem[item.id] = page
//                await MainActor.run {
//                    self.viewState = .contentList(DropData(topSections: [], carouselItems: [], initialLowerSection: page))
//                }
//            } catch {
//                await MainActor.run {
//                    self.viewState = .errorList(error.localizedDescription)
//                }
//            }
//        }
//    }
//}



//func fetchLowerItems(for carouselItem: CarouselItem, pageSize: Int, after document: DocumentSnapshot?) async throws -> (items: [LowerItem], lastSnapshot: DocumentSnapshot?, hasMore: Bool) {
//    try await withCheckedThrowingContinuation { continuation in
//        var query = db.collection("lowerItems")
//            .whereField("categoryId", isEqualTo: carouselItem.id)
//            .order(by: "createdAt", descending: false)
//            .limit(to: pageSize)
//        if let doc = document {
//            query = query.start(afterDocument: doc)
//        }
//        query.getDocuments { snapshot, error in
//            if let error = error { continuation.resume(throwing: error); return }
//            guard let snapshot = snapshot else { continuation.resume(throwing: AppInternalError.nilSnapshot); return }
//            let items = snapshot.documents.compactMap { try? $0.data(as: LowerItem.self) }
//            let last = snapshot.documents.last
//            let hasMore = items.count == pageSize
//            continuation.resume(returning: (items, last, hasMore))
//        }
//    }
//}

















// MARK: - new implement

//playlists (collection)
// └─ {firestorePlaylistDocId} (document)
//     ├─ playlistId: String                // YouTube playlist ID (обязательно)
//     ├─ title: String
//     ├─ description: String?
//     ├─ curatedTags: [String]?            // категории плейлиста (опционально)
//     ├─ coverImageURL: String?            // URL на Storage (генерируется)
//     ├─ sampleThumbnails: [String]?       // первые 4 thumbnailURL (кэш)
//     ├─ trackCount: Int                   // количество треков
//     ├─ createdAt: Timestamp              // сортировка плейлистов
//     └─ tracks (subcollection)
//         └─ {videoId} (document)
//             ├─ videoId: String
//             ├─ title: String
//             ├─ artist: String
//             ├─ thumbnailURL: String
//             ├─ durationISO8601: String
//             ├─ orderIndex: Int           // порядок в плейлисте
//             ├─ createdAt: Timestamp      // сортировка внутри плейлиста
//


//tracks (collection)
// └─ {videoId} (document)
//     ├─ videoId: String
//     ├─ title: String
//     ├─ artist: String
//     ├─ thumbnailURL: String
//     ├─ durationISO8601: String
//     ├─ tags: [String]                    // ["gym","party","rnb"]
//     ├─ playlists: [String]               // список YouTube playlistId
//     ├─ createdAt: Timestamp              // сортировка и пагинация
//     ├─ searchKeywords: [String]?         // если не используем Algolia





//ROOT
//├── playlists
//│    └── {firestorePlaylistDocId}
//│         ├── playlistId (YouTube)
//│         ├── title
//│         ├── description
//│         ├── curatedTags
//│         ├── coverImageURL
//│         ├── trackCount
//│         ├── createdAt
//│         └── tracks
//│              └── {videoId}
//│                   ├── videoId
//│                   ├── title
//│                   ├── artist
//│                   ├── thumbnailURL
//│                   ├── durationISO8601
//│                   ├── orderIndex
//│                   └── createdAt
//│
//└── tracks
//     └── {videoId}
//          ├── videoId
//          ├── title
//          ├── artist
//          ├── thumbnailURL
//          ├── durationISO8601
//          ├── tags
//          ├── playlists
//          ├── createdAt
//          └── searchKeywords?






// MARK: - !!! Models (UI + Transfer) !!!




// MARK: - 1. Firestore DTO (Data Transfer Objects)
//
//
//PlaylistDoc — документ плейлиста
//
//import Foundation
//
//struct PlaylistDoc: Codable, Identifiable {
//    let id: String                     // Firestore document ID (заполняется вручную после decode)
//    let playlistId: String             // YouTube playlist ID
//    let title: String
//    let description: String?
//    let curatedTags: [String]?
//    let coverImageURL: String?
//    let sampleThumbnails: [String]?
//    let trackCount: Int
//    let createdAt: Date
//}
//
//
//
//
//PlaylistTrackDoc — документ трека внутри плейлиста
//
//struct PlaylistTrackDoc: Codable, Identifiable {
//    let id: String                     // videoId (Firestore doc ID)
//    let videoId: String
//    let title: String
//    let artist: String?
//    let thumbnailURL: String?
//    let durationISO8601: String?
//    let orderIndex: Int
//    let createdAt: Date
//}
//
//
//TrackDoc — глобальный трек (коллекция tracks)
//
//struct TrackDoc: Codable, Identifiable {
//    let id: String                     // videoId (Firestore doc ID)
//    let videoId: String
//    let title: String
//    let artist: String?
//    let thumbnailURL: String?
//    let durationISO8601: String?
//    let tags: [String]?
//    let playlists: [String]?           // YouTube playlist IDs
//    let createdAt: Date
//    let searchKeywords: [String]?      // optional (если не используем Algolia)
//}
//
//
//
// MARK: - 2. Domain Models (UI‑модели)
//
// нет поля durationISO8601 ???
//
//LowerItem — универсальная модель нижней секции
//
//import Foundation
//
//struct LowerItem: Identifiable {
//    let id: String                     // playlistId или videoId
//    let title: String
//    let subtitle: String?
//    let coverImageURL: URL?            // для плейлистов
//    let sampleThumbnails: [URL]        // для плейлистов
//    let trackCount: Int?               // для плейлистов
//    let isTrack: Bool                  // true → трек, false → плейлист
//}
//
//
//Плейлист → LowerItem
//
//LowerItem(
//    id: playlistDoc.playlistId,
//    title: playlistDoc.title,
//    subtitle: playlistDoc.description,
//    coverImageURL: URL(string: playlistDoc.coverImageURL ?? ""),
//    sampleThumbnails: playlistDoc.sampleThumbnails?.compactMap { URL(string: $0) } ?? [],
//    trackCount: playlistDoc.trackCount,
//    isTrack: false
//)
//
//
//
//Трек → LowerItem
//
//LowerItem(
//    id: trackDoc.videoId,
//    title: trackDoc.title,
//    subtitle: trackDoc.artist,
//    coverImageURL: nil,
//    sampleThumbnails: [URL(string: trackDoc.thumbnailURL ?? "")].compactMap { $0 },
//    trackCount: nil,
//    isTrack: true
//)
//
//
//
//
//
// MARK: - 3. DropData — данные для DroplistCompositView
//
//
//
//struct DropData {
//    let topSections: [TopSectionModel]        // верхняя секция
//    let carouselItems: [CarouselItem]         // средняя секция
//    let initialLowerSection: LowerSectionPage // первая страница нижней секции
//}
//
//
//
// MARK: - 4. LowerSectionPage — страница пагинации
//
//import FirebaseFirestore
//
//struct LowerSectionPage {
//    let items: [LowerItem]
//    let lastDocumentSnapshot: DocumentSnapshot?
//    let hasMore: Bool
//}
//
//
//
// MARK: - 5. CarouselItem — элементы средней секции
//
//enum CarouselItemType: String, Codable {
//    case droplist
//    case allTracks
//    case gym
//    case party
//    case rnb
//    // можно расширять
//}
//
//struct CarouselItem: Identifiable, Codable, Equatable {
//    let id: String
//    let title: String
//    let type: CarouselItemType
//}
//
//
//
//
//
// MARK: - 6. TopSectionModel — верхняя секция (как в GalleryCompositView)
//
//struct TopSectionModel: Identifiable {
//    let id: String
//    let title: String
//    let items: [TopItem]
//}
//
//struct TopItem: Identifiable {
//    let id: String
//    let title: String
//    let imageURL: URL?
//}
//





















// MARK: -  !!! DropListFirestoreServiceProtocol !!!
//
//
//import Foundation
//import FirebaseFirestore
//
//protocol DropListFirestoreServiceProtocol {
//    
//    /// Верхняя секция (баннеры, промо и т.п.)
//    func fetchTopSections() async throws -> [TopSectionModel]
//    
//    /// Элементы горизонтальной карусели (Droplist, All tracks, GYM, Party...)
//    func fetchCarouselItems() async throws -> [CarouselItem]
//    
//    /// Первая страница нижней секции для выбранного item
//    func fetchInitialLowerPage(
//        for item: CarouselItem,
//        pageSize: Int
//    ) async throws -> LowerSectionPage
//    
//    /// Следующая страница нижней секции для выбранного item
//    func fetchNextLowerPage(
//        for item: CarouselItem,
//        after lastSnapshot: DocumentSnapshot,
//        pageSize: Int
//    ) async throws -> LowerSectionPage
//}
//
//
//
//
//import Foundation
//import FirebaseFirestore
//
//final class DropListFirestoreService: DropListFirestoreServiceProtocol {
//    
//    private let db: Firestore
//    
//    init(db: Firestore = Firestore.firestore()) {
//        self.db = db
//    }
//    
//    // MARK: - Top Sections
//    
//    func fetchTopSections() async throws -> [TopSectionModel] {
//        // Здесь можно сделать реальный запрос к коллекции, например "top_sections"
//        // Пока оставим как заглушку / пример.
//        return []
//    }
//    
//    // MARK: - Carousel Items
//    
//    func fetchCarouselItems() async throws -> [CarouselItem] {
//        // В простейшем варианте карусель статична и не хранится в Firestore.
//        // Если захочешь — можно вынести в коллекцию "drop_carousel".
//        return [
//            CarouselItem(id: "droplist",   title: "Droplist",              type: .droplist),
//            CarouselItem(id: "all_tracks", title: "All tracks for Droplist", type: .allTracks),
//            CarouselItem(id: "gym",        title: "GYM",                   type: .gym),
//            CarouselItem(id: "party",      title: "Party",                 type: .party)
//        ]
//    }
//    
//    // MARK: - Lower Section (Initial Page)
//    
//    func fetchInitialLowerPage(
//        for item: CarouselItem,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(
//                after: nil,
//                pageSize: pageSize
//            )
//            
//        case .allTracks:
//            return try await fetchTracksPage(
//                tag: nil,
//                pageSize: pageSize,
//                after: nil
//            )
//            
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(
//                tag: item.type.rawValue,   // "gym", "party", "rnb"
//                pageSize: pageSize,
//                after: nil
//            )
//        }
//    }
//    
//    // MARK: - Lower Section (Next Page)
//    
//    func fetchNextLowerPage(
//        for item: CarouselItem,
//        after lastSnapshot: DocumentSnapshot,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        switch item.type {
//        case .droplist:
//            return try await fetchPlaylistsPage(
//                after: lastSnapshot,
//                pageSize: pageSize
//            )
//            
//        case .allTracks:
//            return try await fetchTracksPage(
//                tag: nil,
//                pageSize: pageSize,
//                after: lastSnapshot
//            )
//            
//        case .gym, .party, .rnb:
//            return try await fetchTracksPage(
//                tag: item.type.rawValue,
//                pageSize: pageSize,
//                after: lastSnapshot
//            )
//        }
//    }
//    
//    // MARK: - Private: Playlists Page
//    
//    private func fetchPlaylistsPage(
//        after lastSnapshot: DocumentSnapshot?,
//        pageSize: Int
//    ) async throws -> LowerSectionPage {
//        
//        var query: Query = db.collection("droplist")
//            .order(by: "createdAt", descending: true)
//            .limit(to: pageSize)
//        
//        if let lastSnapshot {
//            query = query.start(afterDocument: lastSnapshot)
//        }
//        
//        let snapshot = try await query.getDocuments()
//        
//        let docs: [PlaylistDoc] = snapshot.documents.compactMap { doc in
//            do {
//                var playlist = try doc.data(as: PlaylistDoc.self)
//                // Пробрасываем Firestore ID в модель
//                playlist = PlaylistDoc(
//                    id: doc.documentID,
//                    playlistId: playlist.playlistId,
//                    title: playlist.title,
//                    description: playlist.description,
//                    curatedTags: playlist.curatedTags,
//                    coverImageURL: playlist.coverImageURL,
//                    sampleThumbnails: playlist.sampleThumbnails,
//                    trackCount: playlist.trackCount,
//                    createdAt: playlist.createdAt
//                )
//                return playlist
//            } catch {
//                print("Playlist decode error: \(error)")
//                return nil
//            }
//        }
//        
//        let items: [LowerItem] = docs.map { playlist in
//            let coverURL = playlist.coverImageURL.flatMap { URL(string: $0) }
//            let thumbs: [URL] = (playlist.sampleThumbnails ?? [])
//                .compactMap { URL(string: $0) }
//            
//            return LowerItem(
//                id: playlist.playlistId,          // бизнес-ID (YouTube)
//                title: playlist.title,
//                subtitle: playlist.description,
//                coverImageURL: coverURL,
//                sampleThumbnails: thumbs,
//                trackCount: playlist.trackCount,
//                isTrack: false
//            )
//        }
//        
//        let last = snapshot.documents.last
//        let hasMore = snapshot.documents.count == pageSize
//        
//        return LowerSectionPage(
//            items: items,
//            lastDocumentSnapshot: last,
//            hasMore: hasMore
//        )
//    }
//    
//    // MARK: - Private: Tracks Page (All / by Tag)
//    
//    private func fetchTracksPage(
//        tag: String?,
//        pageSize: Int,
//        after lastSnapshot: DocumentSnapshot?
//    ) async throws -> LowerSectionPage {
//        
//        var query: Query = db.collection("dropTracks")
//
//        if let tag {
//            query = query.whereField("tags", arrayContains: tag)
//        }
//        
//        query = query
//            .order(by: "createdAt", descending: true)
//            .limit(to: pageSize)
//        
//        if let lastSnapshot {
//            query = query.start(afterDocument: lastSnapshot)
//        }
//        
//        let snapshot = try await query.getDocuments()
//        
//        let docs: [TrackDoc] = snapshot.documents.compactMap { doc in
//            do {
//                var track = try doc.data(as: TrackDoc.self)
//                track = TrackDoc(
//                    id: doc.documentID,
//                    videoId: track.videoId,
//                    title: track.title,
//                    artist: track.artist,
//                    thumbnailURL: track.thumbnailURL,
//                    durationISO8601: track.durationISO8601,
//                    tags: track.tags,
//                    playlists: track.playlists,
//                    createdAt: track.createdAt,
//                    searchKeywords: track.searchKeywords
//                )
//                return track
//            } catch {
//                print("Track decode error: \(error)")
//                return nil
//            }
//        }
//        
//        let items: [LowerItem] = docs.map { track in
//            let thumbURL = track.thumbnailURL.flatMap { URL(string: $0) }
//            
//            return LowerItem(
//                id: track.videoId,
//                title: track.title,
//                subtitle: track.artist,
//                coverImageURL: nil,
//                sampleThumbnails: thumbURL.map { [$0] } ?? [],
//                trackCount: nil,
//                isTrack: true
//            )
//        }
//        
//        let last = snapshot.documents.last
//        let hasMore = snapshot.documents.count == pageSize
//        
//        return LowerSectionPage(
//            items: items,
//            lastDocumentSnapshot: last,
//            hasMore: hasMore
//        )
//    }
//}
//













// MARK: - !!! DropListDataSource !!! 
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
//    // MARK: - Dependencies
//    
//    private let firestoreService: DropListFirestoreServiceProtocol
//    private let pageSize: Int
//    
//    // MARK: - Cached State
//    
//    /// Кэш страниц нижней секции для каждого carouselItem.id
//    private var lowerPagesCache: [String: LowerSectionPage] = [:]
//    
//    /// Текущий выбранный item карусели
//    private(set) var currentItem: CarouselItem?
//    
//    // MARK: - Init
//    
//    init(
//        firestoreService: DropListFirestoreServiceProtocol,
//        pageSize: Int = 20
//    ) {
//        self.firestoreService = firestoreService
//        self.pageSize = pageSize
//    }
//    
//    // MARK: - Public API
//    
//    /// Первичная загрузка:
//    /// - topSections
//    /// - carouselItems
//    /// - первая страница нижней секции для defaultSelectedIndex
//    func loadInitialDropList(defaultSelectedIndex: Int = 0) async throws -> DropData {
//        
//        // Загружаем верхнюю секцию и карусель параллельно
//        async let topTask = firestoreService.fetchTopSections()
//        async let carouselTask = firestoreService.fetchCarouselItems()
//        
//        let (topSections, carouselItems) = try await (topTask, carouselTask)
//        
//        guard !carouselItems.isEmpty else {
//            // Если нет элементов карусели — возвращаем пустую структуру
//            let emptyPage = LowerSectionPage(items: [], lastDocumentSnapshot: nil, hasMore: false)
//            return DropData(
//                topSections: topSections,
//                carouselItems: carouselItems,
//                initialLowerSection: emptyPage
//            )
//        }
//        
//        // Определяем дефолтный item
//        let index = min(max(0, defaultSelectedIndex), carouselItems.count - 1)
//        let selected = carouselItems[index]
//        currentItem = selected
//        
//        // Загружаем первую страницу нижней секции
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: selected,
//            pageSize: pageSize
//        )
//        
//        // Кэшируем
//        lowerPagesCache[selected.id] = firstPage
//        
//        return DropData(
//            topSections: topSections,
//            carouselItems: carouselItems,
//            initialLowerSection: firstPage
//        )
//    }
//    
//    /// Смена item в карусели
//    func selectCarouselItem(_ item: CarouselItem) async throws -> LowerSectionPage {
//        currentItem = item
//        
//        // Если есть кэш — возвращаем мгновенно
//        if let cached = lowerPagesCache[item.id] {
//            return cached
//        }
//        
//        // Иначе загружаем первую страницу
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//        
//        lowerPagesCache[item.id] = firstPage
//        return firstPage
//    }
//    
//    /// Пагинация — загрузка следующей страницы
//    func loadNextPageIfNeeded(for item: CarouselItem) async throws -> LowerSectionPage? {
//        
//        guard let currentPage = lowerPagesCache[item.id] else {
//            // Нет первой страницы — значит UI вызвал пагинацию слишком рано
//            return nil
//        }
//        
//        guard currentPage.hasMore else {
//            // Больше страниц нет
//            return nil
//        }
//        
//        guard let lastSnapshot = currentPage.lastDocumentSnapshot else {
//            // Нет курсора — странно, но защищаемся
//            return nil
//        }
//        
//        // Загружаем следующую страницу
//        let nextPage = try await firestoreService.fetchNextLowerPage(
//            for: item,
//            after: lastSnapshot,
//            pageSize: pageSize
//        )
//        
//        // Объединяем
//        let mergedItems = currentPage.items + nextPage.items
//        
//        let mergedPage = LowerSectionPage(
//            items: mergedItems,
//            lastDocumentSnapshot: nextPage.lastDocumentSnapshot,
//            hasMore: nextPage.hasMore
//        )
//        
//        // Обновляем кэш
//        lowerPagesCache[item.id] = mergedPage
//        
//        return mergedPage
//    }
//    
//    /// Мягкий refresh (pull‑to‑refresh)
//    /// Обновляет только текущий item
//    func refreshCurrentItem() async throws -> LowerSectionPage {
//        guard let item = currentItem else {
//            throw NSError(domain: "DropListDataSource", code: -1, userInfo: [
//                NSLocalizedDescriptionKey: "No current carousel item selected"
//            ])
//        }
//        
//        let firstPage = try await firestoreService.fetchInitialLowerPage(
//            for: item,
//            pageSize: pageSize
//        )
//        
//        lowerPagesCache[item.id] = firstPage
//        return firstPage
//    }
//}
//







// MARK: - HomeContentViewModel


//import Foundation
//import Combine
//import SwiftUI
//import FirebaseFirestore
//
//@MainActor
//final class HomeContentViewModel: ObservableObject {
//    
//    // MARK: - Published UI State
//    
//    @Published var viewState: ViewState = .loading
//    
//    // MARK: - Dependencies
//    
//    private let sessionManager: AppSessionManager        // бывший HomeManager
//    private let managerCRUDS: CRUDSManager
//    private let dropDataSource: DropListDataSource
//    
//    // MARK: - Internal State
//    
//    private var cancellables = Set<AnyCancellable>()
//    private var isInitialLoaded = false
//    
//    // MARK: - Init
//    
//    init(
//        sessionManager: AppSessionManager,
//        managerCRUDS: CRUDSManager,
//        firestoreService: DropListFirestoreServiceProtocol
//    ) {
//        self.sessionManager = sessionManager
//        self.managerCRUDS = managerCRUDS
//        self.dropDataSource = DropListDataSource(
//            firestoreService: firestoreService,
//            pageSize: 20
//        )
//        
//        observeSessionState()
//    }
//    
//    deinit {
//        print("deinit HomeContentViewModel")
//    }
//    
//    // MARK: - Observe AppSessionManager
//    
//    private func observeSessionState() {
//        sessionManager.statePublisher
//            .receive(on: DispatchQueue.main)
//            .sink { [weak self] state in
//                self?.handleSessionState(state)
//            }
//            .store(in: &cancellables)
//    }
//    
//    private func handleSessionState(_ state: ViewState) {
//        switch state {
//        case .loading:
//            viewState = .loading
//            
//        case .error(let message):
//            viewState = .error(message)
//            
//        case .myTracks(let tracks):
//            // Треки нужны только для бизнес‑логики (например, сравнение videoId)
//            // UI не показывает myTracks → не меняем viewState
//            sessionManager.cacheMyTracks(tracks)
//            
//            // Первичная загрузка Droplist
//            if !isInitialLoaded {
//                Task { await self.loadInitial() }
//            }
//            
//        case .contentList, .errorList:
//            break
//        }
//    }
//    
//    // MARK: - Initial Load
//    
//    func setupViewModel() {
//        viewState = .loading
//        sessionManager.start()
//        sessionManager.observe()
//    }
//    
//    private func loadInitial() async {
//        do {
//            let dropData = try await dropDataSource.loadInitialDropList(defaultSelectedIndex: 0)
//            viewState = .contentList(dropData)
//            isInitialLoaded = true
//        } catch {
//            viewState = .errorList(error.localizedDescription)
//        }
//    }
//    
//    // MARK: - Retry
//    
//    func retry() {
//        isInitialLoaded = false
//        viewState = .loading
//        sessionManager.retry()
//    }
//    
//    func retryFetchDataDroplist() {
//        Task { await loadInitial() }
//    }
//    
//    // MARK: - Refresh (Pull-to-Refresh)
//    
//    func refreshDropList() {
//        Task {
//            do {
//                let page = try await dropDataSource.refreshCurrentItem()
//                
//                guard case .contentList(let oldData) = viewState else { return }
//                
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: page
//                )
//                
//                viewState = .contentList(newData)
//                
//            } catch {
//                print("Refresh failed: \(error.localizedDescription)")
//            }
//        }
//    }
//    
//    // MARK: - Carousel Selection
//    
//    func didSelectCarouselItem(_ item: CarouselItem) {
//        Task {
//            do {
//                let page = try await dropDataSource.selectCarouselItem(item)
//                
//                guard case .contentList(let oldData) = viewState else { return }
//                
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: page
//                )
//                
//                viewState = .contentList(newData)
//                
//            } catch {
//                viewState = .errorList(error.localizedDescription)
//            }
//        }
//    }
//    
//    // MARK: - Pagination
//    
//    func loadNextPageIfNeeded(for item: CarouselItem) {
//        Task {
//            do {
//                guard let newPage = try await dropDataSource.loadNextPageIfNeeded(for: item) else { return }
//                
//                guard case .contentList(let oldData) = viewState else { return }
//                
//                let newData = DropData(
//                    topSections: oldData.topSections,
//                    carouselItems: oldData.carouselItems,
//                    initialLowerSection: newPage
//                )
//                
//                viewState = .contentList(newData)
//                
//            } catch {
//                print("Pagination failed: \(error.localizedDescription)")
//            }
//        }
//    }
//}
//





// MARK: - !!! DroplistCompositView !!!


//import SwiftUI
//
//struct DroplistCompositView: View {
//    
//    let data: DropData
//    let onRefresh: () -> Void
//    let onSelectCarouselItem: (CarouselItem) -> Void
//    let onLoadNextPage: (CarouselItem) -> Void
//    let onSelectLowerItem: (LowerItem) -> Void
//    
//    @State private var selectedCarouselItem: CarouselItem?
//    
//    var body: some View {
//        ScrollViewReader { proxy in
//            ScrollView {
//                VStack(spacing: 16) {
//                    
//                    // MARK: - Top Sections
//                    topSections
//                    
//                    // MARK: - Carousel
//                    carouselSection
//                    
//                    // MARK: - Lower Section (Vertical List)
//                    lowerSection
//                }
//                .padding(.vertical, 12)
//            }
//            .refreshable {
//                onRefresh()
//            }
//            .onAppear {
//                if selectedCarouselItem == nil {
//                    selectedCarouselItem = data.carouselItems.first
//                }
//            }
//        }
//    }
//}
//
//// MARK: - Top Sections
//
//private extension DroplistCompositView {
//    var topSections: some View {
//        VStack(spacing: 12) {
//            ForEach(data.topSections) { section in
//                VStack(alignment: .leading, spacing: 8) {
//                    Text(section.title)
//                        .font(.headline)
//                        .padding(.horizontal)
//                    
//                    ScrollView(.horizontal, showsIndicators: false) {
//                        HStack(spacing: 12) {
//                            ForEach(section.items) { item in
//                                TopSectionItemView(item: item)
//                            }
//                        }
//                        .padding(.horizontal)
//                    }
//                }
//            }
//        }
//    }
//}
//
//// MARK: - Carousel Section
//
//private extension DroplistCompositView {
//    var carouselSection: some View {
//        ScrollView(.horizontal, showsIndicators: false) {
//            HStack(spacing: 12) {
//                ForEach(data.carouselItems) { item in
//                    carouselItem(item)
//                }
//            }
//            .padding(.horizontal)
//        }
//    }
//    
//    func carouselItem(_ item: CarouselItem) -> some View {
//        let isSelected = selectedCarouselItem?.id == item.id
//        
//        return Text(item.title)
//            .font(.subheadline.weight(.medium))
//            .padding(.horizontal, 14)
//            .padding(.vertical, 8)
//            .background(
//                RoundedRectangle(cornerRadius: 12)
//                    .fill(isSelected ? Color.blue.opacity(0.2) : Color.gray.opacity(0.15))
//            )
//            .overlay(
//                RoundedRectangle(cornerRadius: 12)
//                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 1.5)
//            )
//            .onTapGesture {
//                guard selectedCarouselItem?.id != item.id else { return }
//                selectedCarouselItem = item
//                onSelectCarouselItem(item)
//            }
//    }
//}
//
//// MARK: - Lower Section (Vertical List)
//
//private extension DroplistCompositView {
//    var lowerSection: some View {
//        LazyVStack(spacing: 16) {
//            ForEach(data.initialLowerSection.items) { item in
//                lowerItemCell(item)
//                    .onAppear {
//                        triggerPaginationIfNeeded(item)
//                    }
//            }
//        }
//        .padding(.horizontal)
//    }
//    
//    func lowerItemCell(_ item: LowerItem) -> some View {
//        Button {
//            onSelectLowerItem(item)
//        } label: {
//            HStack(spacing: 12) {
//                
//                // MARK: - Thumbnail / Cover
//                thumbnail(for: item)
//                
//                // MARK: - Texts
//                VStack(alignment: .leading, spacing: 4) {
//                    Text(item.title)
//                        .font(.headline)
//                        .foregroundColor(.primary)
//                    
//                    if let subtitle = item.subtitle {
//                        Text(subtitle)
//                            .font(.subheadline)
//                            .foregroundColor(.secondary)
//                    }
//                }
//                
//                Spacer()
//            }
//        }
//    }
//    
//    @ViewBuilder
//    func thumbnail(for item: LowerItem) -> some View {
//        if item.isTrack {
//            // Single thumbnail
//            AsyncImage(url: item.sampleThumbnails.first) { img in
//                img.resizable().scaledToFill()
//            } placeholder: {
//                Color.gray.opacity(0.2)
//            }
//            .frame(width: 60, height: 60)
//            .clipShape(RoundedRectangle(cornerRadius: 8))
//            
//        } else {
//            // Playlist cover
//            AsyncImage(url: item.coverImageURL) { img in
//                img.resizable().scaledToFill()
//            } placeholder: {
//                Color.gray.opacity(0.2)
//            }
//            .frame(width: 60, height: 60)
//            .clipShape(RoundedRectangle(cornerRadius: 8))
//        }
//    }
//    
//    func triggerPaginationIfNeeded(_ item: LowerItem) {
//        guard let selected = selectedCarouselItem else { return }
//        
//        let thresholdIndex = data.initialLowerSection.items.count - 5
//        
//        if let index = data.initialLowerSection.items.firstIndex(where: { $0.id == item.id }),
//           index >= thresholdIndex {
//            onLoadNextPage(selected)
//        }
//    }
//}
//





// MARK: - AppSessionManager


//import Foundation
//import Combine
//import FirebaseAuth
//import FirebaseFirestore
//
///// Главный менеджер сессии приложения.
///// Отвечает за:
///// - Firebase Auth (анонимная авторизация)
///// - Firestore listener (myTracks)
///// - глобальные ошибки
///// - retry‑механику
///// - единый реактивный statePublisher
/////
///// Это SSOT (Single Source of Truth) для HomeContentViewModel.
//@MainActor
//final class AppSessionManager {
//    
//    // MARK: - Published State
//    
//    private let stateSubject = PassthroughSubject<ViewState, Never>()
//    var statePublisher: AnyPublisher<ViewState, Never> {
//        stateSubject.eraseToAnyPublisher()
//    }
//    
//    // MARK: - Dependencies
//    
//    private let authService: AuthServiceProtocol
//    private let firestoreService: FirestoreTracksServiceProtocol
//    
//    // MARK: - Internal State
//    
//    private var cancellables = Set<AnyCancellable>()
//    private var isObserving = false
//    private var isRetrying = false
//    
//    // MARK: - Init
//    
//    init(
//        authService: AuthServiceProtocol,
//        firestoreService: FirestoreTracksServiceProtocol
//    ) {
//        self.authService = authService
//        self.firestoreService = firestoreService
//    }
//    
//    deinit {
//        print("deinit AppSessionManager")
//    }
//    
//    // MARK: - Public API
//    
//    func start() {
//        stateSubject.send(.loading)
//    }
//    
//    /// Запускает реактивную цепочку:
//    /// Auth → Firestore listener → ViewState
//    func observe() {
//        guard !isObserving else { return }
//        isObserving = true
//        
//        observeSession()
//    }
//    
//    /// Глобальный retry (после ошибки)
//    func retry() {
//        guard !isRetrying else { return }
//        isRetrying = true
//        
//        stateSubject.send(.loading)
//        
//        // Сбрасываем Firestore listener
//        firestoreService.cancelListener()
//        
//        // Перезапускаем цепочку
//        observeSession()
//        
//        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
//            self.isRetrying = false
//        }
//    }
//    
//    /// Кэшируем myTracks (если нужно)
//    func cacheMyTracks(_ tracks: [BookCloud]) {
//        // Здесь можно хранить в памяти, если потребуется
//    }
//    
//    // MARK: - Core Reactive Chain
//    
//    private func observeSession() {
//        
//        authService.authenticate()
//            .flatMap { [weak self] resultOrNil -> AnyPublisher<ViewState, Never> in
//                guard let self = self else {
//                    return Just(.error(AppInternalError.entityDeallocated.localizedDescription))
//                        .eraseToAnyPublisher()
//                }
//                
//                // user == nil → переходное состояние
//                guard let result = resultOrNil else {
//                    self.firestoreService.cancelListener()
//                    return Just(.loading).eraseToAnyPublisher()
//                }
//                
//                switch result {
//                    
//                case .success(let userId):
//                    let path = "users/\(userId)/data"
//                    
//                    let publisher: AnyPublisher<Result<[BookCloud], Error>, Never> =
//                        self.firestoreService.observeCollection(at: path)
//                    
//                    return publisher
//                        .map { result in
//                            switch result {
//                            case .success(let books):
//                                return .myTracks(books)
//                                
//                            case .failure(let error):
//                                return self.handleError(
//                                    error,
//                                    context: .AppSessionManager_observeBooks_firestoreService
//                                )
//                            }
//                        }
//                        .eraseToAnyPublisher()
//                    
//                case .failure(let error):
//                    return Just(
//                        self.handleError(
//                            error,
//                            context: .AppSessionManager_authService_authenticate
//                        )
//                    )
//                    .eraseToAnyPublisher()
//                }
//            }
//            .sink { [weak self] state in
//                self?.stateSubject.send(state)
//            }
//            .store(in: &cancellables)
//    }
//    
//    // MARK: - Error Handling
//    
//    private func handleError(_ error: Error, context: ErrorContext) -> ViewState {
//        print("🔥 AppSessionManager Error [\(context.rawValue)]: \(error.localizedDescription)")
//        
//        // Firestore listener должен быть сброшен
//        firestoreService.cancelListener()
//        
//        // Показываем глобальную ошибку
//        return .error(error.localizedDescription)
//    }
//}
//
