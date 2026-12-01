import XCTest
import PreferansEngine
import StoreKitTest

@MainActor
final class AccessibilityContractTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testLobbyAndGameExposeStableAutomationRoots() {
        let app = XCUIApplication()
        app.disableUITestAnimations()
        app.launch()
        let robot = MatchUIRobot(app: app)

        robot.waitForElement(UIIdentifiers.appRoot)
        robot.waitForElement(UIIdentifiers.screenLobby)
        XCTAssertFalse(app.buttons[UIIdentifiers.onlineCreateRoom].exists,
                       "Inactive modes must not expose invisible actionable controls")

        robot.startLocalTable()
        robot.waitForElement(UIIdentifiers.screenGame)
        robot.waitForPhase("Ready")
        robot.waitForElement(UIIdentifiers.buttonStartDeal)
    }

    func testOnlineControlsBelongToVisibleOnlineMode() {
        let app = XCUIApplication()
        app.disableUITestAnimations()
        app.launchEnvironment["PREFERANS_ROOM_WORKER_URL"] = "http://127.0.0.1:18777"
        app.launch()
        let online = app.buttons[UIIdentifiers.lobbyModeOnline]
        XCTAssertTrue(online.waitForExistence(timeout: 2) && online.isHittable)
        online.tap()
        XCTAssertFalse(app.buttons[UIIdentifiers.lobbyStartLocalTable].exists)
        XCTAssertTrue(app.textFields[UIIdentifiers.onlineDisplayNameField].exists)
        XCTAssertTrue(app.buttons[UIIdentifiers.onlineRegisterAsGuest].exists)
        XCTAssertFalse(app.buttons[UIIdentifiers.onlineCreateRoom].exists)
        XCTAssertFalse(app.textFields[UIIdentifiers.onlineJoinRoomCode].exists)
    }

    func testSettingsExposeStableLanguageControl() {
        let app = XCUIApplication()
        app.disableUITestAnimations()
        app.launch()
        let robot = MatchUIRobot(app: app)

        robot.waitForElement(UIIdentifiers.screenLobby)
        let settingsButton = app.buttons[UIIdentifiers.lobbySettingsButton]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 3))
        settingsButton.tap()

        robot.waitForElement(UIIdentifiers.screenSettings)
        robot.waitForElement(UIIdentifiers.settingsLanguagePicker)
        XCTAssertFalse(app.buttons["privacy.tracking.request"].exists,
                       "A non-tracking build must not offer an ATT request")
        let deleteAccount = app.buttons[UIIdentifiers.onlineDeleteAccount]
        XCTAssertTrue(deleteAccount.waitForExistence(timeout: 3))
        XCTAssertTrue(deleteAccount.isEnabled, "Lobby settings must expose server-backed account deletion")
        deleteAccount.tap()
        XCTAssertTrue(
            app.staticTexts["Delete online account?"].waitForExistence(timeout: 3),
            "Permanent deletion consequences were not presented"
        )
        app.buttons["Cancel"].tap()
    }

    func testOnboardingCompletesWithoutTrackingPermission() {
        let app = XCUIApplication()
        app.launchArguments += [UITestFlags.showOnboarding]
        app.disableUITestAnimations()
        app.launch()
        let robot = MatchUIRobot(app: app)
        robot.waitForElement(UIIdentifiers.screenOnboarding)
        for index in 0..<5 {
            XCTAssertTrue(app.staticTexts[UIIdentifiers.onboardingSlideTitle(index)].waitForExistence(timeout: 2))
            XCTAssertFalse(app.staticTexts["The iOS tracking permission may appear during first launch. You can continue even if you decline."].exists)
            app.buttons[UIIdentifiers.onboardingContinue].tap()
        }
        robot.waitForElement(UIIdentifiers.screenLobby)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testOnboardingClubOpensOfferBeforeSignIn() {
        let app = XCUIApplication()
        app.launchArguments += [UITestFlags.showOnboarding]
        app.launchEnvironment["PREFERANS_ROOM_WORKER_URL"] = "http://127.0.0.1:18778"
        app.disableUITestAnimations()
        app.launch()

        let next = app.buttons[UIIdentifiers.onboardingContinue]
        for index in 0..<4 {
            XCTAssertTrue(app.staticTexts[UIIdentifiers.onboardingSlideTitle(index)].waitForExistence(timeout: 3))
            next.tap()
        }
        let club = app.buttons["onboarding.exploreClub"]
        XCTAssertTrue(club.waitForExistence(timeout: 3))
        club.tap()
        XCTAssertTrue(app.staticTexts["club.headline"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "One membership covers the table")).firstMatch.exists)
        XCTAssertFalse(app.textFields[UIIdentifiers.onlineDisplayNameField].exists)
        XCTAssertFalse(app.buttons["club.subscribe"].exists)
    }

    func testSettingsHasClubBeforeSigningIn() {
        let app = XCUIApplication()
        app.disableUITestAnimations()
        app.launch()

        app.buttons[UIIdentifiers.lobbySettingsButton].tap()
        let offer = app.buttons["settings.club"]
        XCTAssertTrue(offer.waitForExistence(timeout: 3))
        offer.tap()

        XCTAssertTrue(app.staticTexts["club.headline"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["club.subscribe"].exists)
        MatchScreenshotRecorder(testCase: self, app: app).capture(name: "club-offer-settings", force: true)
    }

    func testInviteCanOpenOnlineLobbyDuringFirstLaunchTour() {
        let app = XCUIApplication()
        app.launchArguments += [UITestFlags.showOnboarding]
        app.launchEnvironment["PREFERANS_ROOM_WORKER_URL"] = "http://127.0.0.1:18778"
        app.disableUITestAnimations()
        app.launch()

        XCTAssertTrue(app.staticTexts[UIIdentifiers.onboardingSlideTitle(0)].waitForExistence(timeout: 3))
        app.open(URL(string: "com.mixandmatch.preferans://table/join/ABCD1234")!)

        XCTAssertTrue(app.textFields[UIIdentifiers.onlineDisplayNameField].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "ABCD1234")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts[UIIdentifiers.onboardingSlideTitle(0)].exists)
    }

    func testClubReviewPaywallShowsStoreKitPriceAndRestore() throws {
        let store = try SKTestSession(configurationFileNamed: "PreferansClub")
        store.resetToDefaultState()
        store.clearTransactions()
        defer { store.clearTransactions(); store.resetToDefaultState() }

        let app = XCUIApplication()
        app.launchArguments += ["-uiTestClubReview", UITestFlags.theme, "clubhouse",
                                "-settings.appLanguage", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.disableUITestAnimations()
        app.launch()

        let subscribe = app.buttons["club.subscribe"]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 10))
        XCTAssertTrue(subscribe.isHittable)
        XCTAssertTrue(subscribe.label.contains("$4.99 / month"))
        XCTAssertTrue(app.buttons["club.restore"].exists)
        MatchScreenshotRecorder(testCase: self, app: app).capture(name: "preferans-club-monthly-review", force: true)
    }

    func testClubPaywallUsesUkrainianAndRussianCopy() throws {
        let store = try SKTestSession(configurationFileNamed: "PreferansClub")
        store.resetToDefaultState()
        store.clearTransactions()
        defer { store.clearTransactions(); store.resetToDefaultState() }

        for (language, locale, heading, buttonTitle) in [
            ("uk", "uk_UA", "Місце для кожного друга", "Підписатися"),
            ("ru", "ru_RU", "Место для каждого друга", "Подписаться")
        ] {
            let app = XCUIApplication()
            app.launchArguments += ["-uiTestClubReview", "-settings.appLanguage", language,
                                    "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.disableUITestAnimations()
            app.launch()

            let subscribe = app.buttons["club.subscribe"]
            XCTAssertTrue(subscribe.waitForExistence(timeout: 10))
            XCTAssertEqual(app.staticTexts["club.headline"].label, heading)
            XCTAssertTrue(subscribe.label.contains(buttonTitle))
            XCTAssertTrue(app.buttons["club.restore"].exists)
            app.terminate()
        }
    }
}
