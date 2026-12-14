import XCTest

/// Parcours réels dans l'interface, sur simulateur, avec une base vide à chaque lancement.
/// Les vérifications portent sur ce que l'utilisateur voit à l'écran.
final class RISEUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(onboarded: Bool = true) {
        app.launchArguments = ["-uiTesting", "YES"]
        if onboarded { app.launchArguments += ["-onboardingCompleted", "YES"] }
        app.launch()
    }

    private func tab(_ name: String) {
        app.tabBars.buttons[name].waitAndTap()
    }

    /// Saisit une dépense depuis l'onglet Dépenses.
    private func addExpense(_ amount: String, category: String) {
        tab("Dépenses")
        app.navigationBars["Dépenses"].buttons["Ajouter une opération"].waitAndTap()
        // Catégorie d'abord : le clavier numérique pourrait ensuite la masquer.
        let categoryButton = button(containing: category)
        XCTAssertTrue(categoryButton.waitForExistence(timeout: 5))
        categoryButton.waitAndTap()
        typeAmount(amount)
        app.navigationBars.buttons["Enregistrer"].waitAndTap()
    }

    /// Tape un montant chiffre par chiffre : le champ insère les séparateurs de milliers pendant la saisie.
    private func typeAmount(_ digits: String) {
        amountField.waitAndTap()
        let keyboard = app.keyboards.firstMatch.waitForExistence(timeout: 3)
        for digit in digits {
            if keyboard {
                app.keyboards.keys[String(digit)].tap()
            } else {
                app.typeText(String(digit))
                usleep(300_000)
            }
        }
    }

    /// Vérifie un élément ; en cas d'échec, affiche l'arborescence de l'écran pour le diagnostic.
    private func require(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 5) {
        if !element.waitForExistence(timeout: timeout) { print("HIERARCHY-DUMP\n" + app.debugDescription) }
        XCTAssertTrue(element.exists, message)
    }

    private var amountField: XCUIElement {
        app.descendants(matching: .any)["Montant"].firstMatch
    }

    private func button(containing fragment: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    /// Texte affichant un montant, quel que soit l'espace utilisé entre les milliers (ex. 18 500).
    private func amountText(_ thousands: String, _ units: String) -> XCUIElement {
        // Les lignes touchables regroupent leurs textes dans le libellé du bouton : on cherche dans tous les éléments.
        app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", ".*\\b\(thousands).\(units)\\b.*")).firstMatch
    }

    func testOnboardingWithExampleBudget() {
        launch(onboarded: false)
        app.buttons["Commencer"].waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        button(containing: "Partir d'un exemple").waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        // En mode test, la demande d'autorisation des notifications est ignorée.
        app.buttons["Terminer"].waitAndTap()

        XCTAssertTrue(app.staticTexts["Solde budgétaire restant"].waitForExistence(timeout: 5))
        XCTAssertTrue(amountText("761", "667").exists, "Le budget d'exemple (761 667) doit apparaître sur l'accueil")
    }

    func testExpenseAppearsInHistoryBudgetAndHome() {
        launch()
        addExpense("18500", category: "Alimentation")

        require(amountText("18", "500"), "La dépense doit apparaître dans l'historique")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Alimentation'")).firstMatch.exists)

        tab("Accueil")
        XCTAssertTrue(amountText("18", "500").waitForExistence(timeout: 5), "Le consommé de l'accueil doit inclure la dépense")
    }

    func testAlertThresholdOffersReflection() {
        launch()
        app.buttons["Paramètres"].firstMatch.waitAndTap()
        button(containing: "Seuils d'alerte").waitAndTap()
        app.navigationBars["Seuils d'alerte"].buttons["Nouveau seuil"].waitAndTap()
        XCTAssertTrue(amountField.waitForExistence(timeout: 5))
        typeAmount("20000")
        app.navigationBars.buttons["Enregistrer"].waitAndTap()
        require(amountText("20", "000"), "Le seuil doit apparaître dans la liste")
        app.navigationBars["Seuils d'alerte"].buttons.element(boundBy: 0).waitAndTap()
        app.navigationBars["Paramètres"].buttons["OK"].waitAndTap()

        addExpense("30000", category: "Alimentation")
        let skip = app.buttons["Ne pas enregistrer"]
        require(skip, "Le moment de réflexion doit s'afficher au-dessus du seuil")
        skip.waitAndTap()
        app.navigationBars.buttons["Annuler"].waitAndTap()

        XCTAssertTrue(app.navigationBars["Dépenses"].waitForExistence(timeout: 5))
        XCTAssertFalse(amountText("30", "000").exists, "La dépense abandonnée ne doit pas être enregistrée")
    }

    func testUrgeResistedIsCounted() {
        launch()
        tab("Recovery")
        button(containing: "J'ai envie de parier").waitAndTap()
        app.buttons["Je me sens prêt à continuer"].waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        button(containing: "Marcher 10 minutes").waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        button(containing: "L'envie est passée").waitAndTap()
        app.buttons["Enregistrer"].waitAndTap()
        XCTAssertTrue(app.staticTexts["Bravo, tu as tenu bon."].waitForExistence(timeout: 5))
        app.buttons["Fermer"].firstMatch.waitAndTap()

        XCTAssertTrue(app.staticTexts["1 sur 1"].waitForExistence(timeout: 5), "L'envie surmontée doit être comptée")
    }

    func testHomeBudgetCardOpensBudgets() {
        launch()
        app.staticTexts["Solde budgétaire restant"].waitAndTap()
        XCTAssertTrue(app.navigationBars["Dépenses"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Budgets"].isSelected, "Le mode Budgets doit être affiché")
    }
}

extension XCUIElement {
    /// Attend que l'élément apparaisse (lancement, animation de feuille) avant de le toucher.
    func waitAndTap(timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: timeout), "Élément introuvable : \(self)", file: file, line: line)
        tap()
    }
}
