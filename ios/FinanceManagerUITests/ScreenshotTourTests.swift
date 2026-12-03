import XCTest

/// Meldet sich mit den Demodaten an und fotografiert jede Seite in Hell und Dunkel.
/// Zugang kommt ausschließlich aus Umgebungsvariablen (TEST_RUNNER_FM_SERVER, _FM_USER, _FM_PASSWORD, _FM_SHOT_DIR).
@MainActor
final class ScreenshotTourTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() {
        continueAfterFailure = true
    }

    func testTour1Light() throws { try tour(style: "light") }
    func testTour2Dark() throws { try tour(style: "dark") }

    private func tour(style: String) throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        // Hell/Dunkel stellt der Workflow über `simctl ui … appearance` ein.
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
            // Der erste Verbindungsaufbau im frisch gestarteten Simulator scheitert gelegentlich: bis zu dreimal versuchen.
            for versuch in 1...3 {
                app.buttons["login.submit"].tap()
                if app.tabBars.buttons["Übersicht"].waitForExistence(timeout: 15) { break }
                shot(app, "login-versuch\(versuch)", style)
            }
        }
        let angemeldet = app.tabBars.buttons["Übersicht"].waitForExistence(timeout: 10)
        if !angemeldet { shot(app, "login-fehlgeschlagen", style) }
        XCTAssertTrue(angemeldet, "Anmeldung fehlgeschlagen")
        guard angemeldet else { return }
        dismissPasswordPrompt(app)
        settle()
        shot(app, "dashboard", style)
        for teil in 1...5 {
            app.swipeUp(); Thread.sleep(forTimeInterval: 1.0); shot(app, "dashboard-teil\(teil)", style)
        }

        tapTab(app, "Buchungen"); settle(); Thread.sleep(forTimeInterval: 2.0); shot(app, "buchungen", style)
        tapTab(app, "Erfassen"); settle(); shot(app, "erfassen", style)
        tapTab(app, "Verlauf"); settle(); shot(app, "verlauf", style)

        let pages = ["Konten", "Kategorien", "Wiederkehrend", "Rechnungen", "Belege", "Steuer", "Kunden",
                     "Lieferanten", "Projekte", "Import", "Protokoll", "Updates", "Benutzer", "Konto"]
        for page in pages {
            tapTab(app, "Mehr")
            let cell = app.buttons[page].exists ? app.buttons[page] : app.staticTexts[page]
            var tries = 0
            while !cell.exists && tries < 4 { app.swipeUp(); tries += 1 }
            guard cell.waitForExistence(timeout: 3) else { shot(app, "fehlt-\(page.lowercased())", style); continue }
            cell.tap(); settle(); shot(app, page.lowercased(), style)
        }
        tapTab(app, "Mehr"); settle(); shot(app, "mehr", style)

        // Blätter und Zusatzansichten, die der Rundgang sonst nicht öffnet.
        tapTab(app, "Übersicht"); settle()
        sheet(app, style, "Dashboard anpassen", name: "blatt-dashboard-anpassen")
        tapTab(app, "Buchungen"); settle()
        sheet(app, style, "Filter", name: "blatt-buchungen-filter")
        sheet(app, style, "Exportieren", name: "menue-buchungen-export")
        morePage(app, style, "Benutzer", then: "Benutzer", name: "blatt-benutzer-anlegen")
        morePage(app, style, "Konto", then: "Passwort ändern", name: "blatt-passwort")
        morePage(app, style, "Konto", then: "Profil bearbeiten", name: "blatt-profil")
        morePage(app, style, "Belege", then: nil, name: "belege-leer")
        morePage(app, style, "Suche", then: nil, name: "suche", search: "Gehalt")
    }

    /// Tippt einen Knopf der aktuellen Seite, fotografiert das Blatt und schließt es wieder.
    private func sheet(_ app: XCUIApplication, _ style: String, _ label: String, name: String) {
        let button = app.buttons[label].firstMatch
        guard button.waitForExistence(timeout: 3) else { shot(app, "fehlt-\(name)", style); return }
        button.tap(); settle(); shot(app, name, style)
        for title in ["Abbrechen", "Schließen"] where app.buttons[title].exists { app.buttons[title].tap(); settle(); return }
        app.swipeDown(velocity: .fast); settle()
        if app.buttons["Abbrechen"].exists { app.buttons["Abbrechen"].tap() }
    }

    private func morePage(_ app: XCUIApplication, _ style: String, _ page: String, then label: String?, name: String, search: String? = nil) {
        tapTab(app, "Mehr")
        let cell = app.buttons[page].exists ? app.buttons[page] : app.staticTexts[page]
        var tries = 0
        while !cell.exists && tries < 4 { app.swipeUp(); tries += 1 }
        guard cell.waitForExistence(timeout: 3) else { shot(app, "fehlt-\(name)", style); return }
        cell.tap(); settle()
        if let search {
            let field = app.searchFields.firstMatch
            if field.waitForExistence(timeout: 3) { field.tap(); field.typeText(search); settle() }
            shot(app, name, style)
            return
        }
        if let label { sheet(app, style, label, name: name) } else { shot(app, name, style) }
    }

    /// Tippt per Koordinate; das normale `tap()` scheitert in der Reiterleiste gelegentlich am Scroll-zu-sichtbar.
    private func tapTab(_ app: XCUIApplication, _ title: String) {
        app.tabBars.buttons[title].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Schließt die System-Abfrage „Passwort sichern?“, die nach der Anmeldung im Simulator erscheinen kann.
    private func dismissPasswordPrompt(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let titles = ["Not Now", "Nicht jetzt"]
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            // Je nach iOS-Version gehört die Abfrage zur App oder zur Systemoberfläche.
            for host in [app, springboard] {
                for title in titles where host.buttons[title].exists {
                    host.buttons[title].tap()
                    Thread.sleep(forTimeInterval: 1.0)
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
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
