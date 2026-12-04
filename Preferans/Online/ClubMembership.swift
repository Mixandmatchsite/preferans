import Foundation
import StoreKit
import SwiftUI
import CardGameUI

enum ClubStoreEnvironment: String, Sendable {
    case production = "Production"
    case sandbox = "Sandbox"

    init?(_ environment: AppStore.Environment) {
        switch environment {
        case .production: self = .production
        case .sandbox: self = .sandbox
        default: return nil
        }
    }
}

struct ClubStatus: Decodable, Equatable {
    var enabled: Bool
    var productID: String?
    var appAccountToken: UUID?
    var isSubscribed: Bool?
    var expiresAt: Date?
    var freeLimit: Int?
    var freeRemaining: Int?
    var quotaEnforced: Bool?
    var resetsAt: Date?
    var requiresAppleSignIn: Bool?
    var purchasesAvailable: Bool?
}

struct ClubAPI {
    var baseURL: URL = AppIdentifiers.roomWorkerBaseURL
    var session: URLSession = .shared

    func request(sessionToken: String, transaction: StoreKit.Transaction? = nil) async throws -> ClubStatus {
        var request = URLRequest(url: baseURL.appendingPathComponent(transaction == nil ? "v2/club" : "v2/club/transactions"))
        request.timeoutInterval = 20
        request.setValue("Bearer \(sessionToken)", forHTTPHeaderField: "Authorization")
        if let transaction {
            guard let environment = ClubStoreEnvironment(transaction.environment),
                  AppIdentifiers.clubStoreEnvironment == environment else {
                throw URLError(.unsupportedURL)
            }
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode([
                "transactionID": String(transaction.originalID),
                "environment": environment.rawValue
            ])
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        // Older deployed workers do not expose billing. Never present a working
        // checkout until the backend can validate and honor the purchase.
        if http.statusCode == 404 { return ClubStatus(enabled: false) }
        guard (200..<300).contains(http.statusCode) else {
            struct ServerError: Decodable { var error: String }
            throw NSError(domain: "PreferansClub", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: (try? JSONDecoder().decode(ServerError.self, from: data).error) ?? ClubCopy.text(.unavailable)])
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: value) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: value) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Club date"))
        }
        return try decoder.decode(ClubStatus.self, from: data)
    }
}

@MainActor
final class ClubMembership: ObservableObject {
    static let shared = ClubMembership()
    static let productID = "com.mixandmatch.preferans.club.monthly"
    @Published private(set) var status: ClubStatus?
    @Published private(set) var product: Product?
    @Published private(set) var isLoading = false
    @Published private(set) var isBusy = false
    @Published private(set) var errorText: String?
    @Published private(set) var notice: String?
    private var sessionToken: String?
    private var updates: Task<Void, Never>?
    private var requestGeneration = 0
    private let api: ClubAPI

    init(api: ClubAPI = ClubAPI()) {
        self.api = api
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                guard case let .verified(transaction) = result,
                      transaction.productID == Self.productID else { continue }
                await self?.deliver(transaction)
            }
        }
    }

    #if DEBUG
    // On-device QA only. Do not log account or transaction identifiers.
    static func reportSandboxStoreKit() async {
        let storefront = await Storefront.current?.countryCode ?? "unknown"
        let paymentsAllowed = AppStore.canMakePayments
        print("CLUB_STOREKIT storefront=\(storefront) paymentsAllowed=\(paymentsAllowed)")
        do {
            let products = try await Product.products(for: [Self.productID])
            let periods = products.map { product in
                product.subscription.map { "\($0.subscriptionPeriod.value) \($0.subscriptionPeriod.unit)" } ?? "none"
            }
            let monthly = products.contains(where: isMonthlyClubProduct)
            print("CLUB_STOREKIT count=\(products.count) monthly=\(monthly) periods=\(periods)")
        } catch {
            let failure = error as NSError
            print("CLUB_STOREKIT requestError=\(failure.domain):\(failure.code)")
        }
    }
    #endif

    private static func isMonthlyClubProduct(_ product: Product) -> Bool {
        product.id == Self.productID && product.type == .autoRenewable &&
        product.subscription?.subscriptionPeriod.unit == .month &&
        product.subscription?.subscriptionPeriod.value == 1
    }

    deinit { updates?.cancel() }

    func disconnect() {
        requestGeneration += 1
        sessionToken = nil
        status = nil
        product = nil
        isLoading = false
        notice = nil
        errorText = nil
    }

    func connect(sessionToken: String?) async {
        if self.sessionToken != sessionToken {
            self.sessionToken = sessionToken
            status = nil
            product = nil
            notice = nil
            errorText = nil
        }
        await refresh()
    }

    func refresh() async {
        requestGeneration += 1
        let generation = requestGeneration
        guard let token = sessionToken else { status = nil; product = nil; isLoading = false; return }
        isLoading = true
        defer { if generation == requestGeneration { isLoading = false } }
        do {
            let loaded = try await api.request(sessionToken: token)
            guard sessionToken == token, generation == requestGeneration else { return }
            status = loaded
            errorText = nil
            product = nil
            if loaded.enabled && loaded.requiresAppleSignIn == false && loaded.purchasesAvailable == true
                && AppIdentifiers.clubStoreEnvironment != nil {
                let products = try await Product.products(for: [Self.productID])
                guard sessionToken == token, generation == requestGeneration else { return }
                product = products.first(where: Self.isMonthlyClubProduct)
                // Picks up an unfinished purchase or purchase made on another
                // device without requiring the user to buy a second time.
                for await entitlement in StoreKit.Transaction.currentEntitlements {
                    guard sessionToken == token, generation == requestGeneration else { return }
                    if case let .verified(transaction) = entitlement, transaction.productID == Self.productID {
                        await deliver(transaction, expectedSession: token)
                    }
                }
            }
        } catch {
            guard sessionToken == token, generation == requestGeneration else { return }
            product = nil
            errorText = error.localizedDescription
        }
    }

    func purchase() async {
        guard !isBusy, let product, status?.enabled == true, status?.purchasesAvailable == true,
              status?.requiresAppleSignIn == false, let token = status?.appAccountToken,
              let expectedSession = sessionToken else { return }
        isBusy = true
        errorText = nil
        notice = nil
        defer { isBusy = false }
        do {
            let result = try await product.purchase(options: [.appAccountToken(token)])
            guard sessionToken == expectedSession else { return }
            switch result {
            case let .success(.verified(transaction)):
                await deliver(transaction, expectedSession: expectedSession)
            case .success(.unverified):
                errorText = ClubCopy.text(.unverified)
            case .pending:
                notice = ClubCopy.text(.pending)
            case .userCancelled:
                break
            @unknown default:
                errorText = ClubCopy.text(.unavailable)
            }
        } catch { if sessionToken == expectedSession { errorText = error.localizedDescription } }
    }

    func restore() async {
        guard !isBusy, status?.enabled == true, status?.requiresAppleSignIn == false,
              AppIdentifiers.clubStoreEnvironment != nil,
              let expectedSession = sessionToken else { return }
        isBusy = true
        notice = nil
        errorText = nil
        defer { isBusy = false }
        do {
            try await AppStore.sync()
            guard sessionToken == expectedSession else { return }
            await refresh()
            guard sessionToken == expectedSession, status?.enabled == true else { return }
            if errorText == nil { notice = ClubCopy.text(status?.isSubscribed == true ? .restored : .noSubscription) }
        } catch { if sessionToken == expectedSession { errorText = error.localizedDescription } }
    }

    private func deliver(_ transaction: StoreKit.Transaction, expectedSession: String? = nil) async {
        guard let token = sessionToken, expectedSession == nil || token == expectedSession,
              status?.enabled == true, status?.purchasesAvailable == true,
              let account = status?.appAccountToken, let environment = ClubStoreEnvironment(transaction.environment),
              AppIdentifiers.clubStoreEnvironment == environment else { return }
        guard transaction.appAccountToken == account else {
            errorText = ClubCopy.text(.wrongAccount)
            return
        }
        do {
            let verified = try await api.request(sessionToken: token, transaction: transaction)
            guard sessionToken == token else { return }
            status = verified
            guard verified.enabled else {
                product = nil
                errorText = ClubCopy.text(.checkoutUnavailable)
                return
            }
            errorText = nil
            // Finish only after the server has durably associated the purchase.
            await transaction.finish()
        } catch {
            guard sessionToken == token else { return }
            errorText = error.localizedDescription
        }
    }
}

enum ClubCopy {
    enum Key { case title, bots, terms, privacy, explanation, tableNeedsAccess, subscribed, remaining, signIn, signInHere, unavailable, notLaunched, accessCheckFailed, checkoutUnavailable, subscribe, restore, manage, legal, renewal, pending, unverified, wrongAccount, restored, noSubscription, reset, refresh, join, headline, unlimited, unlimitedDetail, oneTable, oneTableDetail, fiveFree, fiveFreeDetail, monthly, loading }
    static var sandboxNotice: String {
        switch AppLanguage.current {
        case .en: return "Sandbox: purchases are tests. Test tables and accounts are separate."
        case .ru: return "Sandbox: покупки тестовые. Столы и аккаунты работают отдельно от обычной игры."
        case .uk: return "Sandbox: покупки тестові. Столи й акаунти працюють окремо від звичайної гри."
        }
    }

    static func text(_ key: Key) -> String {
        let values: (String, String, String)
        switch key {
        case .title: values = ("Preferans Club", "Клуб «Преферанс»", "Клуб «Преферанс»")
        case .join: values = ("Join Preferans Club", "Вступить в клуб «Преферанс»", "Вступити до клубу «Преферанс»")
        case .headline: values = ("A seat for every friend.", "Место для каждого друга", "Місце для кожного друга")
        case .unlimited: values = ("Unlimited online pulkas", "Онлайн-пули без лимита", "Онлайн-пулі без ліміту")
        case .unlimitedDetail: values = ("Play as many tables as you like with Club.", "С Club садитесь за стол сколько угодно.", "З Club сідайте за стіл скільки завгодно.")
        case .oneTable: values = ("One membership covers the table", "Одна подписка на весь стол", "Одна підписка на весь стіл")
        case .oneTableDetail: values = ("If one seated player has Club, everyone at that table plays without using free pulkas.", "Если у одного игрока за столом есть Club, остальные играют, не расходуя бесплатные пули.", "Якщо один гравець за столом має Club, решта грає, не витрачаючи безкоштовні пулі.")
        case .fiveFree: values = ("Five free online pulkas a month", "Пять бесплатных онлайн-пуль в месяц", "П’ять безкоштовних онлайн-пуль на місяць")
        case .fiveFreeDetail: values = ("No subscription needed for your first five. Offline games with bots are always free.", "Первые пять пуль без подписки. Офлайн-игра с ботами всегда бесплатна.", "Перші п’ять пуль без підписки. Офлайн-гра з ботами завжди безкоштовна.")
        case .monthly: values = ("month", "месяц", "місяць")
        case .loading: values = ("Checking Club access…", "Проверяем доступ к Club…", "Перевіряємо доступ до Club…")
        case .bots: values = ("Play with bots free, without limits or ads.", "С ботами бесплатно, без ограничений и рекламы.", "З ботами безкоштовно, без обмежень і реклами.")
        case .explanation: values = ("5 online pulkas each month. If any seated player has Club, the entire table plays without using free entries. Only the first deal counts; reconnecting is free.", "5 онлайн-пуль в месяц. Если у любого игрока за столом есть Club, весь стол играет без расходования лимита. Считается только первая раздача; переподключение бесплатно.", "5 онлайн-пуль на місяць. Якщо будь-хто за столом має Club, увесь стіл грає без витрачання ліміту. Рахується лише перша роздача; повторне підключення безкоштовне.")
        case .tableNeedsAccess: values = ("To start, each player needs a free entry, or one player needs Club.", "Для старта у каждого игрока должна остаться бесплатная пуля или у одного из игроков должен быть Club.", "Для старту кожен гравець має мати безкоштовну пульку або один із гравців має мати Club.")
        case .subscribed: values = ("Club active. Your whole table is covered.", "Club активен. Весь ваш стол играет бесплатно.", "Club активний. Увесь ваш стіл грає безкоштовно.")
        case .remaining: values = ("Free pulkas remaining", "Осталось бесплатных пуль", "Залишилося безкоштовних пуль")
        case .signIn: values = ("Sign in with Apple in the lobby for your monthly allowance or to subscribe. Guests can join a Club member’s table.", "Войдите через Apple в лобби для ежемесячного лимита или подписки. Гости могут играть за столом подписчика Club.", "Увійдіть через Apple в лобі для щомісячного ліміту або підписки. Гості можуть грати за столом підписника Club.")
        case .signInHere: values = ("Sign in with Apple to check whether Club is available for your account.", "Войдите через Apple, чтобы проверить, доступен ли клуб для вашего аккаунта.", "Увійдіть через Apple, щоб перевірити, чи доступний клуб для вашого акаунта.")
        case .unavailable: values = ("Subscriptions are not available yet. Your existing online access is unchanged.", "Подписка пока недоступна. Текущий доступ к онлайн-игре не изменён.", "Підписка поки недоступна. Поточний доступ до онлайн-гри не змінено.")
        case .notLaunched: values = ("Club subscriptions are not enabled yet. You can still play online as usual.", "Покупка подписки ещё не включена. Вы можете играть онлайн как обычно.", "Покупку підписки ще не ввімкнено. Ви можете грати онлайн як і раніше.")
        case .accessCheckFailed: values = ("Could not check Club access. Try again.", "Не удалось проверить доступ к клубу. Попробуйте ещё раз.", "Не вдалося перевірити доступ до клубу. Спробуйте ще раз.")
        case .checkoutUnavailable: values = ("Purchases are temporarily unavailable. Use your remaining free entries or join a Club member’s table.", "Покупки временно недоступны. Используйте оставшиеся бесплатные пули или играйте за столом подписчика Club.", "Покупки тимчасово недоступні. Використовуйте решту безкоштовних пуль або грайте за столом підписника Club.")
        case .subscribe: values = ("Subscribe", "Подписаться", "Підписатися")
        case .restore: values = ("Restore purchases", "Восстановить покупки", "Відновити покупки")
        case .manage: values = ("Manage subscription", "Управление подпиской", "Керування підпискою")
        case .legal: values = ("Deleting your game account does not cancel an Apple subscription. Cancel it in Manage subscription.", "Удаление игрового аккаунта не отменяет подписку Apple. Отменить её можно в управлении подпиской.", "Видалення ігрового акаунта не скасовує підписку Apple. Скасуйте її в керуванні підпискою.")
        case .renewal: values = ("Monthly auto-renewing subscription. Payment is charged to your Apple Account. Renews unless canceled at least 24 hours before the current period ends. Manage or cancel in App Store account settings. The purchase screen shows your local price.", "Ежемесячная подписка с автопродлением. Оплата с аккаунта Apple. Продлевается, если не отменить минимум за 24 часа до конца периода. Управление и отмена в настройках App Store. На экране покупки указана местная цена.", "Щомісячна підписка з автоподовженням. Оплата з акаунта Apple. Подовжується, якщо не скасувати щонайменше за 24 години до завершення періоду. Керування та скасування в налаштуваннях App Store. На екрані покупки вказана місцева ціна.")
        case .pending: values = ("Purchase pending Apple approval. You have not unlocked Club yet.", "Покупка ожидает подтверждения Apple. Club ещё не активирован.", "Покупка очікує підтвердження Apple. Club ще не активовано.")
        case .unverified: values = ("Apple could not verify this purchase. Try Restore purchases.", "Не удалось проверить покупку Apple. Попробуйте восстановить покупки.", "Не вдалося перевірити покупку Apple. Спробуйте відновити покупки.")
        case .wrongAccount: values = ("Sign in to the Preferans account used for this subscription.", "Войдите в аккаунт Preferans, на который оформлена подписка.", "Увійдіть в акаунт Preferans, на який оформлено підписку.")
        case .restored: values = ("Subscription restored.", "Подписка восстановлена.", "Підписку відновлено.")
        case .noSubscription: values = ("No active Club subscription found for this account.", "У этого аккаунта нет активной подписки Club.", "Цей акаунт не має активної підписки Club.")
        case .terms: values = ("Terms of Use", "Условия использования", "Умови використання")
        case .privacy: values = ("Privacy Policy", "Политика конфиденциальности", "Політика конфіденційності")
        case .reset: values = ("Allowance resets (UTC)", "Лимит обновится (UTC)", "Ліміт оновиться (UTC)")
        case .refresh: values = ("Refresh access", "Обновить доступ", "Оновити доступ")
        }
        switch AppLanguage.current { case .en: return values.0; case .ru: return values.1; case .uk: return values.2 }
    }
}
