import XCTest

/// Meldet sich mit den Demodaten an und fotografiert jede Seite in Hell und Dunkel.
/// Zugang kommt ausschließlich aus Umgebungsvariablen (TEST_RUNNER_FM_SERVER, _FM_USER, _FM_PASSWORD, _FM_SHOT_DIR).
@MainActor
final class ScreenshotTourTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() {
        continueAfterFailure = true
    }

    func testTourLight() throws { try tour(style: "light") }
    func testTourDark() throws { try tour(style: "dark") }

    private func tour(style: String) throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if style == "dark" { app.launchArguments += ["-AppleInterfaceStyle", "Dark"] }
        app.launch()

        guard let server = env["FM_SERVER"], let user = env["FM_USER"], let password = env["FM_PASSWORD"] else {
            XCTFail("FM_SERVER, FM_USER und FM_PASSWORD fehlen"); return
        }
        let serverField = app.textFields["login.server"]
        if serverField.waitForExistence(timeout: 10) {
            shot(app, "login", style)
            serverField.tap()
            serverField.clearAndType(server)
            app.textFields["login.user"].tap()
            app.textFields["login.user"].typeText(user)
            app.secureTextFields["login.password"].tap()
            app.secureTextFields["login.password"].typeText(password)
            app.secureTextFields["login.password"].typeText("\n")
            shot(app, "login-ausgefuellt", style)
            app.buttons["login.submit"].tap()
        }
        let angemeldet = app.tabBars.buttons["Übersicht"].waitForExistence(timeout: 25)
        if !angemeldet { shot(app, "login-fehlgeschlagen", style) }
        XCTAssertTrue(angemeldet, "Anmeldung fehlgeschlagen")
        guard angemeldet else { return }
        settle()
        shot(app, "dashboard", style)
        app.swipeUp(); settle(); shot(app, "dashboard-unten", style)

        app.tabBars.buttons["Buchungen"].tap(); settle(); shot(app, "buchungen", style)
        app.tabBars.buttons["Erfassen"].tap(); settle(); shot(app, "erfassen", style)
        app.tabBars.buttons["Verlauf"].tap(); settle(); shot(app, "verlauf", style)

        let pages = ["Konten", "Kategorien", "Wiederkehrend", "Rechnungen", "Belege", "Steuer", "Kunden",
                     "Lieferanten", "Projekte", "Import", "Protokoll", "Updates", "Benutzer", "Konto"]
        for page in pages {
            app.tabBars.buttons["Mehr"].tap()
            let cell = app.buttons[page].exists ? app.buttons[page] : app.staticTexts[page]
            var tries = 0
            while !cell.exists && tries < 4 { app.swipeUp(); tries += 1 }
            guard cell.waitForExistence(timeout: 3) else { shot(app, "fehlt-\(page.lowercased())", style); continue }
            cell.tap(); settle(); shot(app, page.lowercased(), style)
        }
        app.tabBars.buttons["Mehr"].tap(); settle(); shot(app, "mehr", style)
    }

    private func settle() { Thread.sleep(forTimeInterval: 2.0) }

    private func shot(_ app: XCUIApplication, _ name: String, _ style: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(name)-\(style)"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = env["FM_SHOT_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(style).png"))
        }
    }
}

private extension XCUIElement {
    func clearAndType(_ text: String) {
        if let current = value as? String, !current.isEmpty, current != "z. B. raspberrypi.local" {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        typeText(text)
    }
}
