import Foundation
import XCTest
@testable import PreferansApp

private final class ClubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let handler = Self.handler else { throw URLError(.badServerResponse) }
            let (status, data) = try handler(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class ClubMembershipTests: XCTestCase {
    private var session: URLSession!
    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ClubURLProtocol.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() {
        session.invalidateAndCancel()
        ClubURLProtocol.handler = nil
        super.tearDown()
    }
    private var api: ClubAPI { ClubAPI(baseURL: URL(string: "https://club.example.test")!, session: session) }

    func testLocalStoreKitTransactionsDoNotReachTheAppleServerAPI() {
        XCTAssertEqual(ClubStoreEnvironment(.production), .production)
        XCTAssertEqual(ClubStoreEnvironment(.sandbox), .sandbox)
        XCTAssertNil(ClubStoreEnvironment(.xcode))
    }

    func testStatusUsesAuthenticatedServerRatherThanLocalQuota() async throws {
        ClubURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/v2/club")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer session")
            return (200, Data(#"{"enabled":true,"purchasesAvailable":true,"isSubscribed":false,"freeLimit":5,"freeRemaining":2,"resetsAt":"2026-11-01T00:00:00.000Z","requiresAppleSignIn":false,"appAccountToken":"00000000-0000-5000-a000-000000000001"}"#.utf8))
        }
        let status = try await api.request(sessionToken: "session")
        XCTAssertEqual(status.freeRemaining, 2)
        XCTAssertEqual(status.freeLimit, 5)
        XCTAssertNotNil(status.appAccountToken)
        XCTAssertNotNil(status.resetsAt)
    }

    func testOldWorkerDisablesPurchasesInsteadOfPretendingToSellAccess() async throws {
        ClubURLProtocol.handler = { _ in (404, Data()) }
        let status = try await api.request(sessionToken: "session")
        XCTAssertFalse(status.enabled)
    }

    func testBackendFailureDoesNotGrantMembership() async {
        ClubURLProtocol.handler = { _ in (503, Data(#"{"error":"Apple verification unavailable"}"#.utf8)) }
        do {
            _ = try await api.request(sessionToken: "session")
            XCTFail("Unverified membership must not be granted")
        } catch { XCTAssertTrue(error.localizedDescription.contains("Apple verification unavailable")) }
    }

    @MainActor
    func testLogoutClearsAccountSpecificStatus() async {
        ClubURLProtocol.handler = { _ in (200, Data(#"{"enabled":false}"#.utf8)) }
        let membership = ClubMembership(api: api)
        await membership.connect(sessionToken: "session")
        XCTAssertNotNil(membership.status)
        membership.disconnect()
        XCTAssertNil(membership.status)
        XCTAssertNil(membership.product)
        XCTAssertNil(membership.errorText)
    }

    @MainActor
    func testUnavailableBackendCannotOpenCheckoutOrRestore() async {
        ClubURLProtocol.handler = { _ in (200, Data(#"{"enabled":false}"#.utf8)) }
        let membership = ClubMembership(api: api)
        await membership.connect(sessionToken: "session")
        await membership.purchase()
        await membership.restore()
        XCTAssertNil(membership.product)
        XCTAssertFalse(membership.isBusy)
        XCTAssertNil(membership.notice)
    }
}
