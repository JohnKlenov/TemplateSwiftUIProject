// PagesCache.swift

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


// cache который мы будем remove: cache -  (case: allTracks, gym, party, rnb)
// cache который мы не будем remove: cachePermanent - (case: droplist, topDropItem) так как эти списки будут неизменны





// MARK: - Важно что бы id для все кэшей были уникальными это важно для верхней секции где могут меняться ячейки


// что нужно удалять из кэша при обновлении главного экрана!
//список всех треков allTracks + ячейки droplist + ячейки DropTop + списки треков из фильтрова gym, party, rnb, оп артистам из allTracks и так далее.

// ???? что если в будущем каталоге будет открыт экран allTracks или gym мы перешли на главный экран обновились и заетм опять вернулись на каталог с открытым allTracks  ????



// у нас вместо LowerSectionPage для DropTop struct DropTopPage и отдельный DropTopPagesCache
// может можно интегрировать его в PagesCache
// или оставить как есть и при этом удалять его кэш при обновлении главного экрана






// MARK: - revision

// смена revision в DropListDataSource происходит в func loadInitialDropList через func replaceTemporaryCache
// в func refreshAll() через func replaceTemporaryCache
// в func resetForRetry() через func reset() при глобальном retry() в droplist


// ты сказал: Архитектуру можно использовать в production
// но
//Есть один важный нюанс: revision защищает от записи в устаревшую версию кэша, но не от двух параллельных запросов, работающих в одной и той же версии.
//В твоём случае ArtistsViewModel ограничивает повторную пагинацию через paginationState, поэтому для одного экземпляра ViewModel повторный запуск пагинации защищён.
//Но это не глобальная блокировка для всех возможных экземпляров ViewModel.
//Но важно: это не гарантия отсутствия абсолютно всех гонок. Это надёжная защита от конкретного класса проблем — когда старый запрос пытается записать данные после сброса или обновления временного кэша.


// TODO: Reactive Data Updates Architecture

//
// Проблема:
//
// Сейчас ViewModel обнаруживает изменение данных через revision
// преимущественно при повторном появлении экрана.
//
// Если данные обновляются, пока экран остаётся открытым,
// ViewModel не получает уведомление об изменении revision
// и продолжает отображать ранее загруженные данные.
//
// Текущая реализация не считается критической проблемой:
// при следующем появлении экрана изменение revision будет
// обнаружено через checkForDataUpdates().
//
// Предполагаемое решение:
//
// В будущем рассмотреть реактивный механизм наблюдения
// за изменениями revision в PagesCache.
//
// Основная идея:
//
// 1. PagesCache остаётся единственным источником revision.
// 2. При изменении revision PagesCache отправляет уведомление
//    всем заинтересованным подписчикам.
// 3. ViewModel получает уведомление и при необходимости
//    загружает актуальные данные.
// 4. Обновление экрана происходит автоматически,
//    даже если экран всё время остаётся открытым.
//
// Возможная реализация:
// AsyncStream<Int> или другой механизм наблюдения
// за изменениями состояния.
//
// Важное архитектурное направление:
//
// В дальнейшем рассмотреть более масштабный рефакторинг
// управления асинхронными запросами.
//
// Цель — централизовать:
// - Запуск и отмену запросов.
// - Определение актуальности результатов.
// - Защиту UI от устаревших ответов.
// - Синхронизацию запросов с изменениями revision.
// - Обработку одновременных Refresh, Retry и Pagination.
//
// Желательно прийти к архитектуре, в которой ViewModel
// не приходится самостоятельно реализовывать большое
// количество проверок конкурентности в каждом методе.
//
// Важно:
// Реактивные уведомления сами по себе не заменяют защиту
// кэша и проверку актуальности результатов запросов.
// Даже после внедрения реактивного механизма необходимо
// сохранить гарантии целостности PagesCache.
//
// Предпочтительная технология:
// Swift Concurrency (Actor, Task, AsyncStream, @MainActor).
//
// До проведения такого рефакторинга оставить текущую
// реализацию revision, currentRequestID и проверок
// актуальности результатов без изменений.
//
// ============================================================

import Foundation

// MARK: - PagesCache

actor PagesCache {

    // MARK: - Cached State

    private var temporaryCache: [String: LowerSectionPage] = [:]
    private var permanentCache: [String: LowerSectionPage] = [:]

    private var loadingKeys: Set<String> = []

    // MARK: - Revision

    private var revision: Int = 0

    func currentRevision() -> Int {
        revision
    }

    // MARK: - Read

    func get(
        _ key: any PageCacheKey
    ) -> LowerSectionPage? {

        if key.isPermanentCache {
            return permanentCache[key.cacheKey]
        }

        return temporaryCache[key.cacheKey]
    }

    /// Возвращает страницу и её revision в одном обращении к actor.
    func getSnapshot(
        _ key: any PageCacheKey
    ) -> (page: LowerSectionPage, revision: Int)? {

        guard let page = get(key) else {
            return nil
        }

        return (page, revision)
    }

    // MARK: - Write

    //    @discardableResult
    // Позволяет при необходимости не использовать возвращаемое
    // значение метода без предупреждения компилятора.
    // При этом результат по-прежнему можно сохранить и проверить.
    
    /// Запись временного кэша только для той версии,
    /// в которой начиналась загрузка.
    @discardableResult
    func set(
        _ key: any PageCacheKey,
        page: LowerSectionPage,
        expectedRevision: Int
    ) -> Bool {

        if key.isPermanentCache {
            permanentCache[key.cacheKey] = page
            return true
        }

        guard revision == expectedRevision else {
            return false
        }

        temporaryCache[key.cacheKey] = page
        return true
    }

    // MARK: - Replace Temporary Cache

    /// Атомарно создаёт новую версию временного кэша,
    /// очищает старые страницы и сохраняет первую страницу Droplist.
    ///
    /// Если revision уже изменился во время загрузки,
    /// операция не выполняется.
    @discardableResult
    func replaceTemporaryCache(
        with key: any PageCacheKey,
        page: LowerSectionPage,
        expectedRevision: Int
    ) -> Int? {

        guard revision == expectedRevision else {
            return nil
        }

        revision += 1
        temporaryCache.removeAll()

        if key.isPermanentCache {
            permanentCache[key.cacheKey] = page
        } else {
            temporaryCache[key.cacheKey] = page
        }

        return revision
    }

    // MARK: - Remove

    func remove(
        _ key: any PageCacheKey
    ) {

        if key.isPermanentCache {
            permanentCache.removeValue(forKey: key.cacheKey)
        } else {
            temporaryCache.removeValue(forKey: key.cacheKey)
        }
    }

    // MARK: - Reset

    /// Инвалидирует запросы старой версии
    /// и очищает временный кэш.
    func reset() {
        revision += 1
        temporaryCache.removeAll()
    }

//    /// Инвалидирует запросы старой версии
//    /// и очищает оба кэша.
//    func resetAll() {
//        revision += 1
//        temporaryCache.removeAll()
//        permanentCache.removeAll()
//    }

    // MARK: - Contains

    func contains(
        _ key: any PageCacheKey
    ) -> Bool {

        if key.isPermanentCache {
            return permanentCache[key.cacheKey] != nil
        }

        return temporaryCache[key.cacheKey] != nil
    }

    // MARK: - Loading

    func beginLoading(
        _ key: any PageCacheKey
    ) -> Bool {

        guard !loadingKeys.contains(key.cacheKey) else {
            return false
        }

        loadingKeys.insert(key.cacheKey)
        return true
    }

    func endLoading(
        _ key: any PageCacheKey
    ) {
        loadingKeys.remove(key.cacheKey)
    }
}







// MARK: - !!!!!! before add new implemintation in PagesCache + DataRefreshStateStore (Revision from cash) !!!!!!!





//import Foundation
//
//actor PagesCache {
//
//    private var temporaryCache: [String: LowerSectionPage] = [:]
//    private var permanentCache: [String: LowerSectionPage] = [:]
//
//    // Защита от параллельной пагинации одного списка.
//    private var loadingKeys: Set<String> = []
//
//    // MARK: - Get
//
//    func get(
//        _ key: some PageCacheKey
//    ) -> LowerSectionPage? {
//        if key.isPermanentCache {
//            return permanentCache[key.cacheKey]
//        }
//
//        return temporaryCache[key.cacheKey]
//    }
//
//    // =================================================
//    // MARK: - Cache
//    // =================================================
//
////    func set(
////        _ key: some PageCacheKey,
////        page: LowerSectionPage
////    ) {
////        if key.isPermanentCache {
////            permanentCache[key.cacheKey] = page
////        } else {
////            temporaryCache[key.cacheKey] = page
////        }
////
////        // Выводим All Tracks после каждого обновления кэша.
////        #if DEBUG
////        if key.cacheKey == "allTracks" {
////            printAllTracks(page)
////        }
////        #endif
////    }
//    // MARK: - Set
//
//    
//    func set(
//        _ key: some PageCacheKey,
//        page: LowerSectionPage
//    ) {
//        if key.isPermanentCache {
//            permanentCache[key.cacheKey] = page
//        } else {
//            temporaryCache[key.cacheKey] = page
//        }
//    }
//
//    // MARK: - Remove
//
//    func remove(
//        _ key: some PageCacheKey
//    ) {
//        temporaryCache.removeValue(forKey: key.cacheKey)
//        permanentCache.removeValue(forKey: key.cacheKey)
//    }
//
//    // MARK: - Reset
//
//    /// Очищает временный кэш.
//    /// Постоянный кэш экранов деталей сохраняется.
//    func reset() {
//        temporaryCache.removeAll()
//    }
//
//    /// Полностью очищает оба хранилища.
//    func resetAll() {
//        temporaryCache.removeAll()
//        permanentCache.removeAll()
//        loadingKeys.removeAll()
//    }
//
//    // MARK: - Contains
//
//    func contains(
//        _ key: some PageCacheKey
//    ) -> Bool {
//        if key.isPermanentCache {
//            return permanentCache[key.cacheKey] != nil
//        }
//
//        return temporaryCache[key.cacheKey] != nil
//    }
//
//    // MARK: - Pagination Lock
//
//    func beginLoading(
//        _ key: some PageCacheKey
//    ) -> Bool {
//        guard !loadingKeys.contains(key.cacheKey) else {
//            return false
//        }
//
//        loadingKeys.insert(key.cacheKey)
//        return true
//    }
//
//    func endLoading(
//        _ key: some PageCacheKey
//    ) {
//        loadingKeys.remove(key.cacheKey)
//    }
//    
//    // =================================================
//    // MARK: - Debug
//    // =================================================
////
////    #if DEBUG
////    private func printAllTracks(
////        _ page: LowerSectionPage
////    ) {
////        print("""
////
////        =================================================
////        ALL TRACKS CACHE
////        Total tracks: \(page.items.count)
////        Has more: \(page.hasMore)
////        =================================================
////
////        """)
////
////        for (index, item) in page.items.enumerated() {
////            print("""
////            [\(index + 1)]
////            ID: \(item.id)
////            Title: \(item.title)
////            Artist: \(item.subtitle ?? "nil")
////            Tag: \(item.tag ?? "nil")
////            -------------------------------------------------
////            """)
////        }
////
////        print("""
////        =================================================
////        END ALL TRACKS CACHE
////        =================================================
////        """)
////    }
////    #endif
//}














//import Foundation
//
//// MARK: - PagesCache
//
//actor PagesCache {
//
//    // MARK: - Cached State
//
//    private var temporaryCache: [String: LowerSectionPage] = [:]
//    private var permanentCache: [String: LowerSectionPage] = [:]
//
//    private var loadingKeys: Set<String> = []
//
//    // MARK: - Revision
//
//    private var revision: Int = 0
//
//    func currentRevision() -> Int {
//        revision
//    }
//
//    // MARK: - Read
//
//    func get(
//        _ key: any PageCacheKey
//    ) -> LowerSectionPage? {
//
//        if key.isPermanentCache {
//            return permanentCache[key.cacheKey]
//        }
//
//        return temporaryCache[key.cacheKey]
//    }
//
//    /// Возвращает страницу и её revision в одном обращении к actor.
//    func getSnapshot(
//        _ key: any PageCacheKey
//    ) -> (page: LowerSectionPage, revision: Int)? {
//
//        guard let page = get(key) else {
//            return nil
//        }
//
//        return (page, revision)
//    }
//
//    // MARK: - Write
//
//    /// Запись временного кэша только для той версии,
//    /// в которой начиналась загрузка.
//    @discardableResult
//    func set(
//        _ key: any PageCacheKey,
//        page: LowerSectionPage,
//        expectedRevision: Int
//    ) -> Bool {
//
//        if key.isPermanentCache {
//            permanentCache[key.cacheKey] = page
//            return true
//        }
//
//        guard revision == expectedRevision else {
//            return false
//        }
//
//        temporaryCache[key.cacheKey] = page
//        return true
//    }
//
//    // MARK: - Replace Temporary Cache
//
//    /// Атомарно создаёт новую версию временного кэша,
//    /// очищает старые страницы и сохраняет первую страницу Droplist.
//    ///
//    /// Если revision уже изменился во время загрузки,
//    /// операция не выполняется.
//    @discardableResult
//    func replaceTemporaryCache(
//        with key: any PageCacheKey,
//        page: LowerSectionPage,
//        expectedRevision: Int
//    ) -> Int? {
//
//        guard revision == expectedRevision else {
//            return nil
//        }
//
//        revision += 1
//        temporaryCache.removeAll()
//
//        if key.isPermanentCache {
//            permanentCache[key.cacheKey] = page
//        } else {
//            temporaryCache[key.cacheKey] = page
//        }
//
//        return revision
//    }
//
//    // MARK: - Remove
//
//    func remove(
//        _ key: any PageCacheKey
//    ) {
//
//        if key.isPermanentCache {
//            permanentCache.removeValue(forKey: key.cacheKey)
//        } else {
//            temporaryCache.removeValue(forKey: key.cacheKey)
//        }
//    }
//
//    // MARK: - Reset
//
//    /// Инвалидирует запросы старой версии
//    /// и очищает временный кэш.
//    func reset() {
//        revision += 1
//        temporaryCache.removeAll()
//    }
//
//    /// Инвалидирует запросы старой версии
//    /// и очищает оба кэша.
//    func resetAll() {
//        revision += 1
//        temporaryCache.removeAll()
//        permanentCache.removeAll()
//    }
//
//    // MARK: - Contains
//
//    func contains(
//        _ key: any PageCacheKey
//    ) -> Bool {
//
//        if key.isPermanentCache {
//            return permanentCache[key.cacheKey] != nil
//        }
//
//        return temporaryCache[key.cacheKey] != nil
//    }
//
//    // MARK: - Loading
//
//    func beginLoading(
//        _ key: any PageCacheKey
//    ) -> Bool {
//
//        guard !loadingKeys.contains(key.cacheKey) else {
//            return false
//        }
//
//        loadingKeys.insert(key.cacheKey)
//        return true
//    }
//
//    func endLoading(
//        _ key: any PageCacheKey
//    ) {
//        loadingKeys.remove(key.cacheKey)
//    }
//}











// MARK: - Instead of `DropTopPage`, use a generic `LowerSectionPage`, and merge `DropTopPagesCache` with `PagesCache`.

/// Атомарный кэш страниц через actor — предотвращает race conditions
//actor PagesCache {
//
//    // Временный кэш — очищается при обновлении главного экрана.
//    private var temporaryCache: [String: LowerSectionPage] = [:]
//
//    // Постоянный кэш — сохраняется при обновлении главного экрана.
//    private var permanentCache: [String: LowerSectionPage] = [:]
//
//    // =================================================
//    // MARK: Cache
//    // =================================================
//
//    func get(
//        _ item: CarouselItemType
//    ) -> LowerSectionPage? {
//
//        let key = item.cacheKey
//
//        return item.isPermanentCache
//            ? permanentCache[key]
//            : temporaryCache[key]
//    }
//
//    func set(
//        _ item: CarouselItemType,
//        page: LowerSectionPage
//    ) {
//
//        let key = item.cacheKey
//
//        if item.isPermanentCache {
//            permanentCache[key] = page
//        } else {
//            temporaryCache[key] = page
//        }
//    }
//
//    func remove(_ item: CarouselItemType) {
//        let key = item.cacheKey
//
//        temporaryCache.removeValue(forKey: key)
//        permanentCache.removeValue(forKey: key)
//    }
//
//    // =================================================
//    // MARK: Reset
//    // =================================================
//
//    /// Очищает временный кэш, сохраняя страницы деталей.
//    func reset() {
//        temporaryCache.removeAll()
//    }
//
//    /// Полностью очищает оба кэша.
//    func resetAll() {
//        temporaryCache.removeAll()
//        permanentCache.removeAll()
//    }
//
//    func contains(_ item: CarouselItemType) -> Bool {
//        let key = item.cacheKey
//
//        return item.isPermanentCache
//            ? permanentCache[key] != nil
//            : temporaryCache[key] != nil
//    }
//}


// MARK: -  before removing versioning DataRefreshStateStore.

//actor PagesCache {
//    private var cache: [String: LowerSectionPage] = [:]
//
//    func get(_ id: String) -> LowerSectionPage? { cache[id] }
//    func set(_ id: String, page: LowerSectionPage) { cache[id] = page }
//    func remove(_ id: String) { cache.removeValue(forKey: id) }
//    func reset() { cache.removeAll() }
//    func contains(_ id: String) -> Bool { cache[id] != nil }
//}

