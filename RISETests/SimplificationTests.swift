import Foundation
import SwiftData
import Testing
@testable import RISE

@Suite("Version simplifiée 1.2")
struct SimplificationTests {
    @Test("Saisie rapide : les catégories les plus utilisées passent en premier, sinon l'ordre des réglages")
    func categoriesByUsage() {
        let items = [(name: "Alimentation", order: 0, uses: 2), (name: "Transport", order: 1, uses: 9), (name: "Santé", order: 2, uses: 0), (name: "Loisirs", order: 3, uses: 2)]
        let ordered = CategoryOrdering.byUsage(items, count: { $0.uses }, sortOrder: { $0.order }).map(\.name)
        #expect(ordered == ["Transport", "Alimentation", "Loisirs", "Santé"])
        let fresh = CategoryOrdering.byUsage(items, count: { _ in 0 }, sortOrder: { $0.order }).map(\.name)
        #expect(fresh == ["Alimentation", "Transport", "Santé", "Loisirs"])
    }

    @Test("L'accueil montre les 5 dernières opérations, sans les versements automatiques de réserve")
    @MainActor
    func homeRecentEntries() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let now = Date.now
        for day in 0..<7 {
            context.insert(LedgerEntry(amount: Int64(1_000 * (day + 1)), kind: .expense, date: now.addingTimeInterval(TimeInterval(-86_400 * day)), title: "Dépense \(day)"))
        }
        context.insert(LedgerEntry(amount: 50_000, kind: .provisionDeposit, date: now, title: "Loyer"))
        try context.save()
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        let home = SnapshotBuilder().home(userName: "", entries: entries, budgetLines: [], provisions: [], goals: [], urges: [], plan: nil)
        #expect(home.recentEntries.map(\.title) == ["Dépense 0", "Dépense 1", "Dépense 2", "Dépense 3", "Dépense 4"])
    }
}

@Suite("Accueil de départ simplifié")
struct OnboardingDefaultsTests {
    @Test("Seuil d'alerte par défaut : 50 000 FCFA, rien pour les autres monnaies")
    func defaultAlertAmount() {
        #expect(SeedDataService.defaultAlertAmount(for: .xof) == 50_000)
        #expect(SeedDataService.defaultAlertAmount(for: .xaf) == 50_000)
        #expect(SeedDataService.defaultAlertAmount(for: .eur) == nil)
    }

    @Test("Le seuil par défaut n'est créé qu'une fois, et jamais s'il existe déjà un seuil")
    @MainActor
    func defaultAlertRuleOnce() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try SeedDataService.addDefaultAlertRuleIfNeeded(in: context, currency: .xof)
        try SeedDataService.addDefaultAlertRuleIfNeeded(in: context, currency: .xof)
        try context.save()
        let rules = try context.fetch(FetchDescriptor<AlertRule>())
        #expect(rules.map(\.amount) == [50_000])
    }
}

@Suite("Assistant RISE : plan de vie")
struct LifePlanTests {
    @Test("Effort mensuel arrondi au supérieur, nul si le rêve est déjà financé")
    func monthlyTarget() {
        #expect(LifePlan.monthlyTarget(cost: 3_000_000, months: 36) == 83_334)
        #expect(LifePlan.monthlyTarget(cost: 1_200_000, months: 12) == 100_000)
        #expect(LifePlan.monthlyTarget(cost: 1_000_000, saved: 1_000_000, months: 12) == 0)
        #expect(LifePlan.monthlyTarget(cost: 1_000_000, months: 0) == 0)
    }

    @Test("Le plan donne la part du revenu et prévient si l'effort est trop lourd")
    func planText() {
        let doable = AssistantVoice.plan(dream: "Ouvrir mon commerce", cost: 3_000_000, horizon: .threeYears, income: 500_000, tone: .gentle, currency: .xof)
        #expect(doable.contains("83"))
        #expect(doable.contains("17 %"))
        #expect(doable.contains("faisable"))
        let heavy = AssistantVoice.plan(dream: "Maison", cost: 12_000_000, horizon: .oneYear, income: 500_000, tone: .direct, currency: .xof)
        #expect(heavy.contains("200 %"))
        #expect(heavy.contains("couper des dépenses"))
        let noIncome = AssistantVoice.plan(dream: "Voyage", cost: 600_000, horizon: .oneYear, income: 0, tone: .gentle, currency: .xof)
        #expect(!noIncome.contains("%"))
    }

    @Test("Un seul rêve à la fois, visible sur l'accueil avec sa photo")
    @MainActor
    func singleLifeGoal() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        try LifeGoalActions.setLifeGoal(name: "Voyager", cost: 600_000, targetDate: nil, photoData: nil, in: context)
        try LifeGoalActions.setLifeGoal(name: "Ouvrir mon commerce", cost: 3_000_000, targetDate: DreamHorizon.threeYears.targetDate(), photoData: Data([1, 2, 3]), in: context)
        try context.save()
        let goals = try context.fetch(FetchDescriptor<SavingsGoal>())
        #expect(goals.count == 2)
        #expect(goals.filter(\.isLifeGoal).map(\.name) == ["Ouvrir mon commerce"])
        let home = SnapshotBuilder().home(userName: "", entries: [], budgetLines: [], provisions: [], goals: goals, urges: [], plan: nil)
        #expect(home.lifeGoal?.name == "Ouvrir mon commerce")
        #expect(home.lifeGoal?.photoData == Data([1, 2, 3]))
        #expect(home.lifeGoal?.systemImage == "storefront")
    }

    @Test("Le ton change la phrase de RISE sur l'accueil")
    func homeLineTone() {
        #expect(AssistantVoice.homeLine(progress: 0.6, tone: .gentle) != AssistantVoice.homeLine(progress: 0.6, tone: .direct))
        #expect(AssistantVoice.homeLine(progress: 1, tone: .gentle).contains("bravo"))
    }
}

@Suite("1.4 étape 1 : inscription complète")
struct FullOnboardingTests {
    private let calendar = Calendar.rise

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func defaults() -> UserDefaults {
        let name = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Seules les personnes salariées donnent un jour de paie")
    func paydayOnlyForSalaried() {
        #expect(Occupation.salaried.hasPayday)
        #expect(Occupation.allCases.filter(\.hasPayday) == [.salaried])
    }

    @Test("Jour de paie : le 31 tombe le dernier jour des mois courts")
    func paydayDate() {
        #expect(Payday.date(day: 31, inMonthOf: day(2027, 2, 10), calendar: calendar) == calendar.startOfDay(for: day(2027, 2, 28)))
        #expect(Payday.date(day: 25, inMonthOf: day(2026, 12, 1), calendar: calendar) == calendar.startOfDay(for: day(2026, 12, 25)))
        #expect(Payday.date(day: 0, inMonthOf: day(2026, 12, 1), calendar: calendar) == nil)
        #expect(Payday.key(for: day(2026, 12, 5), calendar: calendar) == "2026-12-05")
    }

    @Test("« Tiens bon » : le jour de paie et les deux jours suivants, même à cheval sur deux mois")
    func paydayWindow() {
        #expect(Payday.currentWindowStart(day: 25, now: day(2026, 12, 24), calendar: calendar) == nil)
        #expect(Payday.currentWindowStart(day: 25, now: day(2026, 12, 25), calendar: calendar) == calendar.startOfDay(for: day(2026, 12, 25)))
        #expect(Payday.currentWindowStart(day: 25, now: day(2026, 12, 27, hour: 23), calendar: calendar) != nil)
        #expect(Payday.currentWindowStart(day: 25, now: day(2026, 12, 28), calendar: calendar) == nil)
        // Paie le 31 : le 30 novembre, puis encore le 1er et le 2 décembre.
        #expect(Payday.currentWindowStart(day: 31, now: day(2026, 12, 2), calendar: calendar) == calendar.startOfDay(for: day(2026, 11, 30)))
        #expect(Payday.currentWindowStart(day: 31, now: day(2026, 12, 3), calendar: calendar) == nil)
        #expect(Payday.currentWindowStart(day: 0, now: day(2026, 12, 3), calendar: calendar) == nil)
    }

    @Test("Notification du jour de paie, avec le prénom, et le 28 pour les paies de fin de mois")
    func paydayNotification() {
        let d = defaults()
        #expect(!NotificationService.plannedNotifications(defaults: d).contains { $0.id == NotificationService.Identifier.payday })
        d.set(25, forKey: SettingsKey.payday)
        d.set("Awa", forKey: SettingsKey.userName)
        let planned = NotificationService.plannedNotifications(defaults: d).first { $0.id == NotificationService.Identifier.payday }
        #expect(planned?.components == DateComponents(day: 25, hour: 8, minute: 0))
        #expect(planned?.body.contains("Awa") == true)
        d.set(31, forKey: SettingsKey.payday)
        let endOfMonth = NotificationService.plannedNotifications(defaults: d).first { $0.id == NotificationService.Identifier.payday }
        #expect(endOfMonth?.components.day == 28)
        #expect(endOfMonth?.title == "Ta paie arrive : tiens bon")
        d.set(false, forKey: SettingsKey.paydayReminderEnabled)
        #expect(!NotificationService.plannedNotifications(defaults: d).contains { $0.id == NotificationService.Identifier.payday })
    }

    @Test("Plan du mois : total loyer compris, et ce qui reste du revenu")
    func monthlyPlanTotals() {
        var plan = MonthlyPlan(rent: 100_000, rentPaidYearly: true, expenses: PlannedExpense.suggestions)
        #expect(plan.monthlyTotal == 100_000)
        plan.expenses[0].amount = 150_000
        #expect(plan.filledExpenses.count == 1)
        #expect(plan.monthlyTotal == 250_000)
        #expect(plan.remaining(income: 500_000) == 250_000)
        #expect(plan.remaining(income: 200_000) == -50_000)
        #expect(plan.remaining(income: 0) == nil)
        #expect(MonthlyPlan().isEmpty)
        let text = AssistantVoice.expensesSummary(plan, income: 200_000, tone: .direct, currency: .xof)
        #expect(text.contains("dépasse"))
    }

    @Test("Diagramme des dépenses : loyer, chaque dépense remplie, et ce qui reste du revenu")
    func monthlyPlanSlices() {
        var expenses = PlannedExpense.suggestions
        expenses[0].amount = 150_000 // Alimentation
        expenses.append(PlannedExpense(name: "Alimentation", symbol: "tag", amount: 10_000, isCustom: true))
        let plan = MonthlyPlan(rent: 100_000, rentPaidYearly: true, expenses: expenses)
        let slices = plan.slices(income: 500_000)
        #expect(slices.map(\.name) == ["Loyer (réserve)", "Alimentation", "Il reste"])
        #expect(slices.map(\.amount) == [100_000, 160_000, 240_000])
        #expect(slices.map(\.color) == [.gold, .emerald, .emerald])
        #expect(plan.slices(income: 200_000).map(\.name) == ["Loyer (réserve)", "Alimentation"], "Pas de part « Il reste » quand le plan dépasse le revenu")
        #expect(plan.slices(income: 0).count == 2)
    }

    @Test("Les dépenses prévues deviennent les budgets du mois ; le loyer annuel devient une réserve automatique")
    @MainActor
    func applyMonthlyPlan() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let now = day(2026, 12, 16)
        var expenses = PlannedExpense.suggestions
        expenses[0].amount = 150_000 // Alimentation
        if let family = expenses.firstIndex(where: { $0.name == PlannedExpense.familyCategory }) { expenses[family].amount = 40_000 }
        expenses.append(PlannedExpense(name: "Tontine", symbol: "tag", amount: 25_000, isCustom: true))
        try SeedDataService.applyMonthlyPlan(MonthlyPlan(rent: 100_000, rentPaidYearly: true, expenses: expenses), in: context, now: now, calendar: calendar)

        let lines = try context.fetch(FetchDescriptor<BudgetLine>())
        let byName = Dictionary(uniqueKeysWithValues: lines.compactMap { line in line.category.map { ($0.name, line.amount) } })
        #expect(byName == ["Alimentation": 150_000, PlannedExpense.familyCategory: 40_000, "Tontine": 25_000])
        #expect(lines.allSatisfy { $0.startMonth == "2026-12" })

        let rent = try #require(try context.fetch(FetchDescriptor<Provision>()).first)
        #expect(rent.name == "Loyer annuel")
        #expect(rent.monthlyAmount == 100_000)
        #expect(rent.totalAmount == 1_200_000)
        #expect(rent.autoDeposit)

        // Loyer payé chaque mois : simple ligne « Logement », pas de réserve.
        let other = try ModelContainerFactory.makeInMemory()
        try SeedDataService.applyMonthlyPlan(MonthlyPlan(rent: 80_000), in: other.mainContext, now: now, calendar: calendar)
        #expect(try other.mainContext.fetchCount(FetchDescriptor<Provision>()) == 0)
        let housing = try other.mainContext.fetch(FetchDescriptor<BudgetLine>()).first { $0.category?.name == "Logement" }
        #expect(housing?.amount == 80_000)
    }

    @Test("Carte du jour de paie : propose l'effort du mois pour le rêve, disparaît une fois traitée ou versée")
    func paydayCard() {
        let builder = SnapshotBuilder()
        let now = day(2026, 12, 25)
        let goalID = UUID()
        let dream = LifeGoalItem(id: goalID, name: "Voyager", systemImage: "airplane", saved: 0, target: 1_200_000,
                                 targetDate: day(2027, 12, 1), photoData: nil)
        let item = builder.paydayItem(day: 25, handled: "", lifeGoal: dream, entries: [], now: now)
        #expect(item?.suggestedAmount == 100_000)
        #expect(builder.paydayItem(day: 25, handled: "2026-12-25", lifeGoal: dream, entries: [], now: now) == nil)
        let deposit = EntryValue(amount: 100_000, kind: .savingDeposit, date: now, goalID: goalID)
        #expect(builder.paydayItem(day: 25, handled: "", lifeGoal: dream, entries: [deposit], now: now) == nil)
        #expect(builder.paydayItem(day: 10, handled: "", lifeGoal: dream, entries: [], now: now) == nil)
    }
}

@Suite("1.4 étape 2 : L'envie me prend")
struct UrgeToolboxTests {
    @Test("Procrastination et alimentation : pas d'argent, un moment à la place du montant")
    func nonFinancialHabits() {
        #expect(!AddictionKind.eating.isFinancial)
        #expect(!AddictionKind.procrastination.isFinancial)
        #expect(AddictionKind.sportsBetting.isFinancial)
        var answers = AddictionAnswers(addiction: .eating, frequency: .daily, duration: .oneToThreeYears, mode: .reduce)
        #expect(!answers.isComplete)
        #expect(answers.missingAnswers == ["le moment (question 3)"])
        answers.moment = .night
        #expect(answers.isComplete, "Aucun montant n'est demandé pour l'alimentation")
        #expect(AddictionKind.eating.urgeChoice == "L'envie me prend de manger")
        #expect(AddictionKind.procrastination.urgeChoice == "L'envie me prend de remettre à plus tard")
        #expect(AddictionKind.sportsBetting.urgeChoice == "L'envie me prend de parier")
    }

    @Test("Manger tard : les conséquences sur le sommeil ne sont rappelées que le soir et la nuit")
    func consequencesByMoment() {
        #expect(AddictionKind.eating.consequences(at: .night).contains { $0.contains("sommeil") })
        #expect(!AddictionKind.eating.consequences(at: .morning).contains { $0.contains("Manger tard") })
        for kind in AddictionKind.allCases {
            #expect(!kind.consequences(at: .afternoon).isEmpty)
            #expect(UrgeExercise.toolbox(for: kind).count >= 8, "Plusieurs exercices pour chaque habitude")
            #expect(UrgeExercise.toolbox(for: kind).contains(.callPartner))
        }
        #expect(UrgeExercise.toolbox(for: .procrastination).first == .fiveMinutes)
        #expect(UrgeExercise.toolbox(for: .eating).contains(.hungerCheck))
        #expect(!UrgeExercise.toolbox(for: .eating).contains(.wait24h), "Attendre 24 h ne concerne que les dépenses")
    }

    @Test("Exercice proposé : d'abord ce qui a aidé, calme la nuit, ce qui n'a pas aidé en dernier")
    func recommender() {
        let base = ExerciseRecommender.ordered(for: .alcohol, at: .afternoon, history: [])
        #expect(base == UrgeExercise.toolbox(for: .alcohol))
        let night = ExerciseRecommender.ordered(for: .alcohol, at: .night, history: [])
        #expect(Array(night.prefix(3)) == [.urgeSurfing, .breathing, .grounding])
        #expect(night.last == .physicalChallenge)
        let history = [
            ExerciseRecommender.Past(exercise: .callPartner, helped: 1),
            ExerciseRecommender.Past(exercise: .callPartner, helped: 1),
            ExerciseRecommender.Past(exercise: .prosCons, helped: 1),
            ExerciseRecommender.Past(exercise: .urgeSurfing, helped: -1),
        ]
        let learned = ExerciseRecommender.ordered(for: .alcohol, at: .afternoon, history: history)
        #expect(Array(learned.prefix(2)) == [.callPartner, .prosCons])
        #expect(learned.last == .urgeSurfing)
        #expect(Set(learned) == Set(UrgeExercise.toolbox(for: .alcohol)), "Aucun exercice ne disparaît")
    }

    @Test("Vraie faim ou faim émotionnelle")
    func hungerCheck() {
        #expect(HungerCheckView.isPhysicalHunger([true, true, false, false]))
        #expect(!HungerCheckView.isPhysicalHunger([true, true, true, true]), "Une émotion soudaine fait pencher vers la faim émotionnelle")
        #expect(!HungerCheckView.isPhysicalHunger([false, false, true, false]))
    }

    @Test("Appel du partenaire : seulement avec un vrai numéro")
    func partnerPhone() {
        #expect(UrgeFlowView.phoneURL("+223 76 12 34 56")?.absoluteString == "tel:+22376123456")
        #expect(UrgeFlowView.phoneURL("Maman") == nil)
    }

    @Test("Alimentation : une rechute remet le compteur à zéro, la meilleure série reste, aucune dépense n'est créée")
    @MainActor
    func nonFinancialRelapse() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let calendar = Calendar.rise
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 10))!
        let relapse = calendar.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 23))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 10))!
        let plan = try RecoveryActions.createPlan(
            AddictionAnswers(addiction: .eating, frequency: .daily, duration: .oneToThreeYears, mode: .reduce, moment: .night, goalTitle: "Mieux dormir"),
            startDate: start, in: context
        )
        #expect(plan.category == nil)
        #expect(plan.goalTitle == "Mieux dormir")
        #expect(plan.riskMoment == .night)
        let urge = UrgeLog(date: relapse, intensity: 3, mood: .tired, pauseCompleted: true, outcome: .bet, avoidedAmount: 0)
        urge.exerciseRaw = UrgeExercise.glassOfWater.rawValue
        context.insert(urge)
        urge.plan = plan
        try context.save()

        let snapshot = SnapshotBuilder().recovery(entries: [], urges: try context.fetch(FetchDescriptor<UrgeLog>()), plan: plan, now: now)
        #expect(snapshot.summary.daysWithoutBet == 4)
        #expect(snapshot.longestStreak == 20)
        #expect(snapshot.events.contains { $0.kind == .bet && $0.detail.contains("J'ai mangé") })
        #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 0)
    }
}

@Suite("Jauge des dépenses et coach")
struct SpendingGaugeAndCoachTests {
    @Test("Jauge : budgets prévus tant que rien n'est dépensé, puis dépenses par catégorie, réserves et « Il reste »")
    func spendingShares() {
        let builder = SnapshotBuilder()
        let now = Date.now
        let food = UUID(), transport = UUID(), unknown = UUID()
        let month = builder.calendar.monthKey(for: now)
        let lines = [BudgetLineValue(categoryID: food, amount: 150_000, startMonth: month), BudgetLineValue(categoryID: transport, amount: 50_000, startMonth: month)]
        let names: [UUID: (name: String, color: CategoryColorToken)] = [food: ("Alimentation", .emerald), transport: ("Transport", .amber)]

        let (planned, isPlanned) = builder.spendingShares(entries: [], budgetLines: lines, categories: names, provisionDeposits: 0, remaining: 200_000, now: now)
        #expect(isPlanned)
        #expect(planned.map(\.name) == ["Alimentation", "Transport"])

        let entries = [
            EntryValue(amount: 30_000, kind: .expense, date: now, categoryID: food),
            EntryValue(amount: 5_000, kind: .expense, date: now, categoryID: unknown),
        ]
        let (spent, isPlannedNow) = builder.spendingShares(entries: entries, budgetLines: lines, categories: names, provisionDeposits: 20_000, remaining: 145_000, now: now)
        #expect(!isPlannedNow)
        #expect(spent.map(\.name) == ["Il reste", "Alimentation", "Mis de côté (réserves)", "Autres dépenses"])
        #expect(spent.map(\.amount) == [145_000, 30_000, 20_000, 5_000])
    }

    @Test("Coach : la détresse est repérée avant d'appeler le modèle, et le secours propose un exercice")
    func coachSafety() {
        #expect(CoachSafety.isDistress("J'ai plus envie de vivre"))
        #expect(!CoachSafety.isDistress("J'ai envie de parier ce soir"))
        let context = CoachContext(addiction: .eating, name: "Grignotage", mode: .reduce, frequency: .daily, monthlyCost: 0, pastSpending: 0,
                                   daysWithout: 3, longestStreak: 5, nextMilestone: 7, urgesTotal: 2, urgesOvercome: 1, avoidedAmount: 0,
                                   weeklyLimit: nil, spentThisWeek: 0, riskiestSlot: nil, frequentMood: nil, goalName: nil, goalRemaining: nil)
        #expect(CoachSafety.fallback(context: context, currency: .xof).contains("Un grand verre d'eau"))
        #expect(CoachSafety.explain(CoachSafety.EmptyAnswer()).contains("Code"))
    }
}

// MARK: - Version 1.4 finale (étapes 3, 4, 5 et profils)

@Suite("1.4 · Niveau de dépendance, bilans et coach")
@MainActor
struct DependencyAndCoachTests {
    func input(_ frequency: UsageFrequency?, _ duration: UsageDuration?, relapses: Int = 0, urges: Int = 0, days: Int = 0, kind: AddictionKind = .sportsBetting) -> DependencyInput {
        DependencyInput(addiction: kind, frequency: frequency, duration: duration, relapsesLast7Days: relapses, urgesLast7Days: urges, daysWithout: days)
    }

    @Test("Niveau : léger, modéré ou fort selon le questionnaire et la semaine")
    func levels() {
        #expect(DependencyAssessor.level(input(.lessOften, .underSixMonths, days: 40)) == .light)
        #expect(DependencyAssessor.level(input(.severalPerWeek, .oneToThreeYears)) == .moderate)
        #expect(DependencyAssessor.level(input(.daily, .overFiveYears, relapses: 3)) == .severe)
        // Une longue série fait baisser le niveau.
        #expect(DependencyAssessor.level(input(.daily, .oneToThreeYears, days: 35)) == .light)
    }

    @Test("Réévaluation chaque semaine")
    func weekly() {
        let now = Date.now
        #expect(DependencyAssessor.isDue(lastAssessed: nil, now: now))
        #expect(!DependencyAssessor.isDue(lastAssessed: now.addingTimeInterval(-3 * 86_400), now: now))
        #expect(DependencyAssessor.isDue(lastAssessed: now.addingTimeInterval(-8 * 86_400), now: now))
    }

    @Test("Dépendance forte : appeler son partenaire passe en premier")
    func severeToolbox() {
        let ordered = ExerciseRecommender.ordered(for: .sportsBetting, at: .afternoon, history: [], level: .severe)
        #expect(ordered.first == .callPartner)
        #expect(ExerciseRecommender.ordered(for: .sportsBetting, at: .afternoon, history: []).first != .callPartner)
    }

    @Test("Bilan de la semaine : semaine tenue sous la limite, RISE propose de la baisser de 20 %")
    func weeklyReview() {
        let review = WeeklyReview.make(level: .light, previous: .moderate, urges: [], relapses: 0, exercises: [ExerciseRecommender.Past(exercise: .grounding, helped: 1)],
                                       mode: .reduce, weeklyLimit: 10_000, spentThisWeek: 5_000, hasPartner: true, ifThenPlan: "")
        #expect(review.suggestedWeeklyLimit == 8_000)
        #expect(review.bestExercise == .grounding)
        #expect(review.trend.contains("Tu reprends la main"))
    }

    @Test("Bilan du soir : chiffres du jour calculés par RISE")
    func nightly() {
        let now = Date.now
        let yesterday = now.addingTimeInterval(-86_400 * 2)
        let summary = NightlySummary.make(
            entries: [EntryValue(amount: 2_000, kind: .expense, date: now), EntryValue(amount: 5_000, kind: .expense, date: yesterday)],
            urges: [UrgeValue(date: now, intensity: 3, mood: .calm, outcome: .resisted, avoidedAmount: 1_000, alternative: ""),
                    UrgeValue(date: now, intensity: 3, mood: .calm, outcome: .bet, avoidedAmount: 0, alternative: "")],
            spending: [(date: now, renounced: true, amount: 3_000)],
            streakDays: 0, now: now
        )
        #expect(summary.spentToday == 2_000)
        #expect(summary.urgesHeld == 1)
        #expect(summary.relapses == 1)
        #expect(summary.keptToday == 4_000)
        #expect(summary.fallbackLine(name: "Awa", tone: .gentle).contains("Awa"))
    }

    @Test("Coach : prénom, ton grand frère, niveau et mémoire du profil dans les consignes")
    func personalPrompt() {
        var context = CoachContext(addiction: .sportsBetting, name: "Paris sportifs", mode: .stop, frequency: .daily, monthlyCost: 60_000, pastSpending: 0,
                                   daysWithout: 3, longestStreak: 5, nextMilestone: 7, urgesTotal: 2, urgesOvercome: 1, avoidedAmount: 0,
                                   weeklyLimit: nil, spentThisWeek: 0, riskiestSlot: nil, frequentMood: nil, goalName: nil, goalRemaining: nil)
        context.userName = "Awa"
        context.tone = .direct
        context.level = .severe
        context.dreamName = "Ma boutique"
        context.partnerName = "Moussa"
        context.payday = 25
        let text = CoachPrompt.instructions(context: context, currency: .xof)
        #expect(text.contains("Awa"))
        #expect(text.contains("grand frère"))
        #expect(text.contains("priorité à la sécurité"))
        #expect(text.contains("Ma boutique"))
        #expect(text.contains("Moussa"))
        #expect(text.contains("le 25 du mois"))
        #expect(CoachSafety.distressReply(name: "Awa", partner: "Moussa").contains("Appelle Moussa"))
    }

    @Test("Bilan du soir programmé à 21 h 30, et ouvre l'Accueil")
    func eveningNotification() {
        let name = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let evening = NotificationService.plannedNotifications(defaults: defaults).first { $0.id == NotificationService.Identifier.evening }
        #expect(evening?.components == DateComponents(hour: 21, minute: 30))
        #expect(AppRoute(notificationIdentifier: NotificationService.Identifier.evening) == .home)
        defaults.removePersistentDomain(forName: name)
    }
}

@Suite("1.4 · Coffre et « Faire grandir »")
@MainActor
struct VaultAndGrowthTests {
    @Test("Dates de déblocage : 48 h, 1 mois, 6 mois, date du rêve")
    func unlockDates() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(VaultLock.hours48.unlockDate(from: start, dreamDate: nil) == start.addingTimeInterval(48 * 3600))
        let dream = start.addingTimeInterval(400 * 86_400)
        #expect(VaultLock.dreamDate.unlockDate(from: start, dreamDate: dream) == dream)
        #expect(VaultLock.dreamDate.unlockDate(from: start, dreamDate: nil) == VaultLock.sixMonths.unlockDate(from: start, dreamDate: nil))
    }

    @Test("Mettre à l'abri crée un versement d'épargne, puis le retrait le rend")
    func putAsideAndWithdraw() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let context = container.mainContext
        let now = Date.now
        let deposit = VaultActions.putAside(amount: 25_000, lock: .hours48, dreamDate: nil, source: .urge, in: context, now: now)
        var entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(entries.count == 1)
        #expect(entries.first?.kind == .savingDeposit)
        #expect(entries.first?.uuid == deposit.entryID)
        #expect(VaultActions.summary([deposit], now: now) == VaultSummary(locked: 25_000, available: 0, nextUnlock: deposit.unlockDate, count: 1))
        let later = now.addingTimeInterval(49 * 3600)
        #expect(VaultActions.summary([deposit], now: later).available == 25_000)
        VaultActions.withdraw(deposit, in: context, now: later)
        entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(entries.filter { $0.kind == .savingWithdrawal }.count == 1)
        #expect(VaultActions.summary([deposit], now: later).count == 0)
    }

    @Test("Simulation : 1 an au profil prudent, fourchette basse ≤ centrale ≤ haute")
    func growth() {
        let projection = GrowthSimulator.project(initial: 100_000, monthly: 0, years: 1, profile: .prudent)
        #expect(projection.invested == 100_000)
        #expect((102_900...103_100).contains(projection.mid))
        #expect(projection.low <= projection.mid && projection.mid <= projection.high)
        // Jamais moins d'un an.
        #expect(GrowthSimulator.project(initial: 0, monthly: 1_000, years: 0, profile: .balanced).invested == 12_000)
        #expect(GrowthSimulator.project(initial: 100_000, monthly: 0, years: 1, profile: .balanced).low < 100_000)
    }

    @Test("« Faire grandir » : 90 jours sans jeu pour les parieurs, fermé si la dépendance est forte")
    func gate() {
        if case .locked(_, let daysLeft) = GrowthGate.status(habits: [GrowthGate.Habit(addiction: .sportsBetting, daysWithout: 30, level: .moderate)]) {
            #expect(daysLeft == 60)
        } else {
            Issue.record("Un parieur à 30 jours ne doit pas encore accéder à « Faire grandir »")
        }
        #expect(GrowthGate.status(habits: [GrowthGate.Habit(addiction: .sportsBetting, daysWithout: 120, level: .light)]) == .open)
        #expect(GrowthGate.status(habits: [GrowthGate.Habit(addiction: .shopping, daysWithout: 2, level: .moderate)]) == .open)
        if case .locked(_, let daysLeft) = GrowthGate.status(habits: [GrowthGate.Habit(addiction: .alcohol, daysWithout: 200, level: .severe)]) {
            #expect(daysLeft == nil)
        } else {
            Issue.record("Une dépendance forte doit fermer « Faire grandir »")
        }
    }

    @Test("Sauvegarde : coffre et niveau de dépendance restaurés")
    func backup() throws {
        let source = try ModelContainerFactory.makeInMemory()
        let plan = RecoveryPlan(addiction: .gambling)
        plan.level = .severe
        plan.previousLevelRaw = DependencyLevel.moderate.rawValue
        plan.levelAssessedAt = Date(timeIntervalSince1970: 1_800_000_000)
        source.mainContext.insert(plan)
        VaultActions.putAside(amount: 10_000, lock: .oneMonth, dreamDate: nil, source: .manual, note: "Test", in: source.mainContext)
        let suite = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let data = try BackupService.encode(BackupService.makeBackup(from: source.mainContext, defaults: defaults))

        let target = try ModelContainerFactory.makeInMemory()
        try BackupService.restore(BackupService.decode(data), into: target.mainContext, defaults: defaults)
        let restoredPlan = try #require(try target.mainContext.fetch(FetchDescriptor<RecoveryPlan>()).first)
        #expect(restoredPlan.level == .severe)
        #expect(restoredPlan.previousLevel == .moderate)
        let vault = try target.mainContext.fetch(FetchDescriptor<VaultDeposit>())
        #expect(vault.count == 1)
        #expect(vault.first?.note == "Test")
        defaults.removePersistentDomain(forName: suite)
    }
}

@Suite("1.4 · Blocage et profils")
@MainActor
struct BlockingAndProfileTests {
    @Test("Sites : listes par habitude, adresses saisies nettoyées, sans doublon")
    func sites() {
        #expect(BlockingList.sites(for: .sportsBetting).contains("1xbet.com"))
        #expect(BlockingList.customSites("https://www.Exemple.com/page\npas un site\n") == ["exemple.com"])
        let all = BlockingList.allSites(for: [.sportsBetting, .gambling], custom: "winamax.fr")
        #expect(all.filter { $0 == "winamax.fr" }.count == 1)
    }

    @Test("Profils : enregistrement, liste et suppression dans un dossier à part")
    func profiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("rise-profils-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try ModelContainerFactory.makeInMemory()
        let suite = "rise.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set("Awa", forKey: SettingsKey.userName)
        container.mainContext.insert(LedgerEntry(amount: 1_000, kind: .expense, title: "Pain"))
        try container.mainContext.save()
        try ProfileStore.save(BackupService.makeBackup(from: container.mainContext, defaults: defaults), in: directory)
        let list = ProfileStore.list(in: directory)
        #expect(list.count == 1)
        #expect(list.first?.name == "Awa")
        #expect(list.first?.entries == 1)
        ProfileStore.delete(try #require(list.first))
        #expect(ProfileStore.list(in: directory).isEmpty)
        #expect(ProfileSwitcher.resetKeys.contains(SettingsKey.userName))
        #expect(ProfileSwitcher.resetKeys.contains(SettingsKey.onboardingCompleted))
        defaults.removePersistentDomain(forName: suite)
    }
}
