import XCTest
import PreferansEngine

@MainActor
final class OnboardingLocalizationUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testRussianIntroductionThroughTheLobby() {
        checkIntroduction(language: "ru", titles: [
            "Классический преферанс — удобно и понятно", "Сыграйте полную раздачу",
            "Приглашайте друзей по коду комнаты", "Следите за пулей", "Клуб «Преферанс»"
        ])
    }

    func testUkrainianIntroductionThroughTheLobby() {
        checkIntroduction(language: "uk", titles: [
            "Класичний преферанс — зручно та зрозуміло", "Зіграйте повну роздачу",
            "Запрошуйте друзів за кодом кімнати", "Стежте за кулею", "Клуб «Преферанс»"
        ])
    }

    func testUkrainianBotProfileUsesLocalizedLabels() {
        let app = XCUIApplication()
        app.launchArguments += [UITestFlags.disableAnimations, "-settings.appLanguage", "uk",
                                "-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA"]
        app.launch()
        let profile = app.buttons[UIIdentifiers.lobbyBotProfile(index: 1)]
        XCTAssertTrue(profile.waitForExistence(timeout: 3))
        XCTAssertEqual(profile.label, "Налаштування бота")
        XCTAssertEqual(profile.value as? String, "Обережний, Експерт")

        profile.tap()
        let beginner = app.buttons["Початківець"]
        XCTAssertTrue(beginner.waitForExistence(timeout: 3))
        for label in ["Досвідчений", "Експерт", "Обережний", "Гнучкий", "Сміливий"] {
            XCTAssertTrue(app.buttons[label].exists, "Missing translated option: \(label)")
        }
        for label in ["Casual", "Seasoned", "Expert", "Careful", "Adaptive", "Bold"] {
            XCTAssertFalse(app.buttons[label].exists, "Unexpected English option: \(label)")
        }
        MatchScreenshotRecorder(testCase: self, app: app).capture(name: "bot-profile-menu-uk", force: true)
        beginner.tap()
        XCTAssertTrue(beginner.waitForNonExistence(timeout: 3))
        XCTAssertEqual(profile.value as? String, "Обережний, Початківець")
    }

    private func checkIntroduction(language: String, titles: [String]) {
        let app = XCUIApplication()
        app.launchArguments += [
            UITestFlags.showOnboarding, UITestFlags.disableAnimations,
            "-settings.appLanguage", language,
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ru" ? "ru_RU" : "uk_UA",
        ]
        app.launch()
        let recorder = MatchScreenshotRecorder(testCase: self, app: app)
        for index in titles.indices {
            let title = app.staticTexts[UIIdentifiers.onboardingSlideTitle(index)]
            XCTAssertTrue(title.waitForExistence(timeout: 2))
            XCTAssertEqual(title.label, titles[index])
            let description = app.staticTexts[UIIdentifiers.onboardingSlideDescription(index)]
            XCTAssertTrue(description.exists)
            XCTAssertFalse(description.label.isEmpty)
            if index == titles.count - 1 {
                XCTAssertFalse(description.label.contains("США"))
                XCTAssertFalse(description.label.contains("$"))
                XCTAssertTrue(description.label.contains(language == "uk" ? "п’ять безкоштовних пуль" : "пять бесплатных пуль"))
                XCTAssertTrue(app.buttons["onboarding.exploreClub"].exists)
            }
            recorder.capture(name: "onboarding-\(language)-page-\(index + 1)", force: true)
            let next = app.buttons[UIIdentifiers.onboardingContinue]
            XCTAssertTrue(next.isHittable)
            next.tap()
        }
        XCTAssertTrue(app.otherElements[UIIdentifiers.screenLobby].waitForExistence(timeout: 2))
    }
}
