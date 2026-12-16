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

    /// Saisit une dépense depuis l'onglet Argent.
    private func addExpense(_ amount: String, category: String) {
        tab("Argent")
        app.navigationBars["Argent"].buttons["Ajouter une opération"].waitAndTap()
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

    /// Premier lancement complet en une fois : prénom, rêve, métier, revenu, jour de paie,
    /// habitudes, dépenses du mois, ton, puis le plan.
    func testAssistantOnboardingBuildsLifePlan() {
        launch(onboarded: false)
        require(app.staticTexts["Pour commencer, comment tu t'appelles ?"], "RISE doit commencer par le prénom")
        app.textFields["Ton prénom"].firstMatch.waitAndTap()
        app.typeText("Awa")
        app.buttons["Envoyer"].waitAndTap()
        require(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Awa' AND label CONTAINS 'accomplir'")).firstMatch, "RISE doit appeler la personne par son prénom")
        app.buttons["Ouvrir mon commerce"].waitAndTap()

        let cost = app.textFields["Coût du rêve"].firstMatch
        cost.waitAndTap()
        for digit in "3000000" { app.typeText(String(digit)); usleep(150_000) }
        app.buttons["3 ans"].waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Plus tard"].waitAndTap()
        app.buttons["Salarié(e)"].waitAndTap()

        let income = app.textFields["Revenu mensuel"].firstMatch
        income.waitAndTap()
        for digit in "500000" { app.typeText(String(digit)); usleep(150_000) }
        app.buttons["Continuer"].waitAndTap()
        require(app.staticTexts[AssistantText.paydayQuestion], "Une personne salariée doit donner son jour de paie")
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Non, aucune"].waitAndTap()

        // Dépenses du mois : loyer 100 000 et alimentation 150 000, il reste 250 000.
        app.textFields["Loyer par mois"].firstMatch.waitAndTap()
        for digit in "100000" { app.typeText(String(digit)); usleep(150_000) }
        app.textFields["Montant : Alimentation"].firstMatch.waitAndTap()
        for digit in "150000" { app.typeText(String(digit)); usleep(150_000) }
        require(amountText("250", "000"), "Le reste du revenu doit être calculé")
        app.buttons["Continuer"].waitAndTap()
        require(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tu prévois' AND label CONTAINS '250'")).firstMatch, "RISE doit résumer les dépenses prévues")
        app.buttons["Franc et direct"].waitAndTap()

        // 3 000 000 sur 36 mois = 83 334 par mois, soit 17 % d'un revenu de 500 000.
        require(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '83' AND label CONTAINS '17 %'")).firstMatch, "Le plan doit être calculé")
        app.buttons["C'est parti"].waitAndTap()

        require(app.staticTexts["Reste à dépenser ce mois"], "L'accueil doit s'afficher")
        require(button(containing: "Ouvrir mon commerce"), "Le rêve doit apparaître sur l'accueil")
    }

    /// Premier lancement avec une habitude : après les 4 questions, « Continuer » mène au résumé,
    /// puis la conversation reprend (dépenses du mois, ton, plan) jusqu'à l'accueil.
    func testOnboardingWithHabitContinuesToPlan() {
        launch(onboarded: false)
        app.buttons["Passer"].waitAndTap()
        app.buttons["Voyager"].waitAndTap()
        app.textFields["Coût du rêve"].firstMatch.waitAndTap()
        for digit in "600000" { app.typeText(String(digit)); usleep(150_000) }
        app.buttons["1 an"].waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Plus tard"].waitAndTap()
        app.buttons["Étudiant(e)"].waitAndTap()
        app.buttons["Je préfère ne pas le dire"].waitAndTap()
        app.buttons["Oui, j'en ai une"].waitAndTap()

        button(containing: "Paris sportifs").waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Plusieurs fois par semaine"].waitAndTap()
        app.buttons["Plus de 5 ans"].waitAndTap()
        require(app.staticTexts["Pour continuer, réponds à : le montant (question 3), ton objectif (question 4)."], "Il faut dire ce qui manque")
        XCTAssertFalse(app.buttons["Continuer"].isEnabled, "« Continuer » doit être grisé tant qu'il manque une réponse")
        // L'objectif avant le montant : le clavier pourrait ensuite masquer les pastilles.
        app.buttons["Arrêter"].waitAndTap()
        let field = app.textFields["Montant dépensé"].firstMatch
        field.waitAndTap()
        for digit in "25000" { app.typeText(String(digit)); usleep(150_000) }
        XCTAssertTrue(app.buttons["Continuer"].isEnabled)
        app.buttons["Continuer"].waitAndTap()
        require(app.buttons["Commencer mon parcours"], "« Continuer » doit mener au résumé")
        app.buttons["Commencer mon parcours"].waitAndTap()

        app.buttons["Je le ferai plus tard"].waitAndTap()
        app.buttons["Doux et bienveillant"].waitAndTap()
        app.buttons["C'est parti"].waitAndTap()
        require(app.staticTexts["Reste à dépenser ce mois"], "L'accueil doit s'afficher")
    }

    /// « J'ai envie de dépenser » : RISE comprend la phrase, on renonce, la victoire apparaît sur l'accueil.
    func testSpendingUrgeRenouncedBecomesVictory() {
        launch()
        // Sans habitude suivie, « L'envie me prend » ouvre directement la discussion sur la dépense.
        app.buttons["L'envie me prend"].waitAndTap()
        let field = app.textFields["Mon envie"].firstMatch
        field.waitAndTap()
        app.typeText("Sortie ce soir 25000")
        app.buttons["Envoyer"].waitAndTap()
        app.buttons["C'est une envie"].waitAndTap()
        app.buttons["J'y renonce"].waitAndTap()
        require(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Bravo' AND label CONTAINS '25'")).firstMatch, "RISE doit féliciter")
        app.buttons["Fermer"].firstMatch.waitAndTap()
        require(app.staticTexts["Mes victoires ce mois-ci"], "Le tableau des victoires doit apparaître")
    }

    /// Saisie rapide depuis l'accueil : montant, puis un toucher sur la catégorie enregistre.
    func testQuickExpenseFromHomeInThreeGestures() {
        launch()
        app.buttons["Ajouter une dépense"].waitAndTap()
        typeAmount("18500")
        let category = button(containing: "Alimentation")
        require(category, "Les catégories doivent rester visibles pendant la saisie")
        category.waitAndTap()

        require(app.staticTexts["Dernières opérations"], "La feuille de saisie doit se fermer après le choix de la catégorie")
        XCTAssertTrue(amountText("18", "500").waitForExistence(timeout: 5), "La dépense doit apparaître sur l'accueil")

        tab("Argent")
        require(amountText("18", "500"), "La dépense doit apparaître dans l'historique")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Alimentation'")).firstMatch.exists)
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

        XCTAssertTrue(app.navigationBars["Argent"].waitForExistence(timeout: 5))
        XCTAssertFalse(amountText("30", "000").exists, "La dépense abandonnée ne doit pas être enregistrée")
    }

    /// Choisit une habitude et répond aux 4 questions depuis l'onglet Recovery.
    private func setUpHabit(_ name: String, amount: String) {
        tab("Recovery")
        app.buttons["Choisir une habitude"].waitAndTap()
        button(containing: name).waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Plusieurs fois par semaine"].waitAndTap()
        app.buttons["1 à 3 ans"].waitAndTap()
        // L'objectif avant le montant : le clavier pourrait ensuite masquer les pastilles. « par semaine » est le choix par défaut.
        app.buttons["Arrêter"].waitAndTap()
        let field = app.textFields["Montant dépensé"].firstMatch
        field.waitAndTap()
        for digit in amount { app.typeText(String(digit)); usleep(200_000) }
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Commencer mon parcours"].waitAndTap()
    }

    func testQuickQuestionnaireEstimatesPastSpending() {
        launch()
        setUpHabit("Alcool", amount: "10000")
        // 10 000 par semaine = 43 334 par mois ; 1 à 3 ans retenus comme 24 mois = 1 040 000.
        require(amountText("1", "040"), "Le montant déjà dépensé doit apparaître dans Recovery")
        require(button(containing: "L'envie me prend de boire"), "Le vocabulaire doit s'adapter à l'addiction")
    }

    func testUrgeResistedIsCounted() {
        launch()
        setUpHabit("Paris sportifs", amount: "5000")
        button(containing: "L'envie me prend de parier").waitAndTap()
        // Mode SOS : un exercice proposé, la boîte à outils, puis « L'envie est passée ».
        require(app.staticTexts["Si tu cèdes maintenant"], "Les conséquences doivent être rappelées")
        require(button(containing: "Commencer :"), "Un exercice doit être proposé en premier")
        button(containing: "L'envie est passée").waitAndTap()
        button(containing: "J'ai tenu bon").waitAndTap()
        XCTAssertTrue(app.staticTexts["Bravo, tu as tenu bon."].waitForExistence(timeout: 5))
        app.buttons["Fermer"].firstMatch.waitAndTap()

        XCTAssertTrue(app.staticTexts["1 sur 1"].waitForExistence(timeout: 5), "L'envie surmontée doit être comptée")
    }

    /// Habitude sans argent : pas de montant au questionnaire, un exercice de la boîte à outils, et une rechute sans honte.
    func testEatingHabitToolboxAndRelapse() {
        launch()
        tab("Recovery")
        app.buttons["Choisir une habitude"].waitAndTap()
        button(containing: "Grignotage").waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Tous les jours"].waitAndTap()
        app.buttons["6 mois à 1 an"].waitAndTap()
        app.buttons["Nuit"].waitAndTap()
        app.buttons["Réduire"].waitAndTap()
        XCTAssertFalse(app.textFields["Montant dépensé"].exists, "Pas de montant pour l'alimentation")
        app.buttons["Mieux dormir"].waitAndTap()
        app.buttons["Continuer"].waitAndTap()
        app.buttons["Commencer mon parcours"].waitAndTap()

        button(containing: "L'envie me prend de manger").waitAndTap()
        button(containing: "Un grand verre d'eau").waitAndTap()
        app.buttons["Démarrer"].waitAndTap()
        button(containing: "L'envie est retombée").waitAndTap()
        app.buttons["Oui, ça m'a aidé"].waitAndTap()
        button(containing: "J'ai mangé").waitAndTap()
        app.buttons["Enregistrer"].waitAndTap()
        require(app.staticTexts["Ajustons ton plan"], "Une rechute doit proposer d'ajuster le plan, sans juger")
        app.buttons["Fermer"].firstMatch.waitAndTap()
        require(app.staticTexts["Sans craquer sur le régime"], "Le compteur doit parler d'alimentation")
    }

    func testHomeBudgetCardOpensBudgets() {
        launch()
        app.staticTexts["Reste à dépenser ce mois"].waitAndTap()
        XCTAssertTrue(app.navigationBars["Argent"].waitForExistence(timeout: 5))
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

/// Phrases de RISE vérifiées par les tests d'interface (la cible de test ne voit pas le code de l'app).
private enum AssistantText {
    static let paydayQuestion = "Quel jour tombe ta paie ? Ce jour-là, je serai là pour t'aider à tenir bon et à mettre de côté d'abord."
}
