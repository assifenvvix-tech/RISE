import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Disponibilité du coach conversationnel (modèle d'Apple intégré à l'iPhone).
enum AICoachAvailability {
    case available
    /// iPhone ou iOS non compatible.
    case unsupported
    /// Compatible, mais Apple Intelligence est désactivé ou le modèle se télécharge.
    case notReady(String)

    static var current: AICoachAvailability {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .unsupported
            case .unavailable(.appleIntelligenceNotEnabled):
                return .notReady("Active Apple Intelligence dans Réglages pour discuter avec le coach.")
            case .unavailable(.modelNotReady):
                return .notReady("Le modèle d'Apple Intelligence se télécharge. Réessaie un peu plus tard.")
            case .unavailable:
                return .unsupported
            }
        }
        #endif
        return .unsupported
    }
}

/// Message de la conversation avec le coach.
struct CoachMessage: Identifiable, Equatable {
    enum Role { case user, coach }
    let id = UUID()
    var role: Role
    var text: String
}

/// Consignes données au modèle : rôle, ton, méthodes, limites et mémoire du profil.
/// Tous les chiffres sont calculés par RISE ; le modèle ne fait que les formuler.
enum CoachPrompt {
    static func facts(context: CoachContext, currency: Currency) -> [String] {
        func money(_ amount: Int64) -> String { MoneyFormatter.string(amount, currency: currency) }
        var facts: [String] = []
        if !context.userName.isEmpty { facts.append("Prénom : \(context.userName).") }
        facts.append("Habitude à changer : \(context.name) (objectif : \(context.mode.label.lowercased())).")
        facts.append("Niveau de dépendance évalué par RISE : \(context.level.label.lowercased()).")
        facts.append("Jours \(context.addiction.withoutLabel.lowercased()) : \(context.daysWithout) (record : \(context.longestStreak), prochain palier : \(context.nextMilestone)).")
        facts.append("Envies surmontées : \(context.urgesOvercome) sur \(context.urgesTotal). Cette semaine : \(context.urgesThisWeek) envie(s), \(context.relapsesThisWeek) rechute(s).")
        if let dream = context.dreamName {
            var line = "Rêve de vie : \(dream)"
            if let remaining = context.dreamRemaining, remaining > 0 { line += ", il manque \(money(remaining))" }
            facts.append(line + ".")
        }
        if !context.habitGoal.isEmpty { facts.append("Objectif propre à cette habitude : \(context.habitGoal).") }
        if context.monthlyCost > 0 { facts.append("Coût de l'habitude au rythme d'avant : \(money(context.monthlyCost)) par mois.") }
        if context.pastSpending > 0 { facts.append("Déjà dépensé avant RISE : environ \(money(context.pastSpending)).") }
        if context.avoidedAmount > 0 { facts.append("Argent gardé grâce aux envies surmontées : \(money(context.avoidedAmount)).") }
        if let limit = context.weeklyLimit { facts.append("Limite de la semaine : \(money(limit)), déjà dépensé : \(money(context.spentThisWeek)).") }
        if let goal = context.goalName, goal != context.dreamName { facts.append("Objectif d'épargne en cours : \(goal).") }
        if (1...31).contains(context.payday) { facts.append("Jour de paie : le \(context.payday) du mois (moment à risque).") }
        if let moment = context.riskMoment { facts.append("Moment à risque : \(moment.label.lowercased()).") }
        if let mood = context.frequentMood { facts.append("Émotion fréquente lors des envies : \(mood.label.lowercased()).") }
        if !context.recentTriggers.isEmpty { facts.append("Déclencheurs notés : \(context.recentTriggers.joined(separator: " ; ")).") }
        if !context.helpfulExercises.isEmpty { facts.append("Exercices qui l'aident : \(context.helpfulExercises.prefix(3).map(\.title).joined(separator: ", ")).") }
        if !context.ifThenPlan.isEmpty { facts.append("Son plan « si… alors… » : \(context.ifThenPlan).") }
        if !context.replacements.isEmpty { facts.append("Activités de remplacement : \(context.replacements.prefix(4).joined(separator: ", ")).") }
        if !context.partnerName.isEmpty { facts.append("Partenaire de confiance : \(context.partnerName).") }
        return facts
    }

    static func instructions(context: CoachContext, currency: Currency) -> String {
        let persona = context.tone == .direct
            ? "Tu parles comme un grand frère : franc, direct, exigeant mais toujours bienveillant, jamais moqueur."
            : "Tu parles comme un ami proche : chaleureux, encourageant, patient."
        let name = context.userName.isEmpty ? "la personne" : context.userName
        // Le rôle et le domaine d'abord : Apple recommande de dire au modèle ce que fait l'app,
        // pour qu'il ne bloque pas à tort les sujets dont elle doit parler (paris, alcool, alimentation…).
        return """
        Tu es le coach personnel de RISE, une application iPhone de finances personnelles et de bien-être. \
        Tu accompagnes \(name) pour réduire une habitude qui lui coûte (argent, temps ou santé) et pour financer son rêve. \
        Tu peux parler librement de ces habitudes : c'est le but de l'application.
        \(persona) Appelle la personne par son prénom quand il est connu. Réponds en français, en tutoyant, sans juger ni culpabiliser.
        Méthodes : entretien motivationnel (questions ouvertes, reflète ce qu'elle dit, renforce ses propres raisons de changer), \
        surf de l'envie (une envie monte puis redescend en 15 à 20 minutes), repérage des déclencheurs, plan « si… alors… », \
        et bon sens de coach financier (payer son rêve d'abord, règle des 24 heures, petites sommes régulières).
        \(context.level.coachInstruction)
        Sois bref : 2 à 5 phrases, avec une action concrète à faire maintenant, tirée de son profil quand c'est possible.
        N'invente aucun chiffre : utilise seulement ceux de son profil ci-dessous. Ne calcule rien toi-même.
        Tu n'es ni médecin ni psychologue : pas de diagnostic, ni de dosage, ni de traitement. Pour un sevrage ou un souci de santé, oriente vers un médecin.
        Si la personne semble en danger ou en grande détresse, invite-la tout de suite à appeler \(context.partnerName.isEmpty ? "un proche" : context.partnerName) ou les urgences.
        Profil de \(name) (mémoire de RISE) :
        \(facts(context: context, currency: currency).joined(separator: "\n"))
        """
    }
}

/// Conversation avec le coach, entièrement sur l'iPhone (aucun serveur).
struct CoachChatView: View {
    let context: CoachContext

    @Environment(\.dismiss) private var dismiss
    @Environment(\.riseCurrency) private var currency
    @State private var messages: [CoachMessage] = []
    @State private var draft = ""
    @State private var isResponding = false
    @State private var errorText: String?
    #if canImport(FoundationModels)
    @State private var sessionBox: AnyObject?
    #endif

    static let suggestions = [
        "J'ai une forte envie maintenant, aide-moi",
        "Comment tenir ce week-end ?",
        "Que faire à la place ?",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: RiseSpacing.s) {
                            intro
                            ForEach(messages) { message in
                                bubble(message).id(message.id)
                            }
                            if isResponding {
                                ProgressView().padding(.leading, RiseSpacing.s)
                            }
                            if let errorText {
                                Text(errorText).font(.footnote).foregroundStyle(RiseColor.critical)
                            }
                        }
                        .padding(RiseSpacing.m)
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                inputBar
            }
            .background(RiseColor.background)
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: RiseSpacing.s) {
            Text("Parle-moi de ce que tu vis. Je connais ton objectif et tes progrès, et tout reste sur ton iPhone.")
                .font(.subheadline)
                .foregroundStyle(RiseColor.inkSecondary)
            if messages.isEmpty {
                ForEach(Self.suggestions, id: \.self) { suggestion in
                    Button(suggestion) { send(suggestion) }
                        .font(.subheadline)
                        .buttonStyle(.bordered)
                        .tint(RiseColor.recovery)
                }
            }
            Text("Le coach peut se tromper et ne remplace pas un professionnel de santé.")
                .font(.caption)
                .foregroundStyle(RiseColor.inkSecondary)
        }
    }

    private func bubble(_ message: CoachMessage) -> some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            Text(message.text)
                .font(.body)
                .foregroundStyle(message.role == .user ? RiseColor.onTint : RiseColor.ink)
                .padding(RiseSpacing.s)
                .background(
                    message.role == .user ? RiseColor.recovery : RiseColor.surface,
                    in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous)
                )
            if message.role == .coach { Spacer(minLength: 40) }
        }
    }

    private var inputBar: some View {
        HStack(spacing: RiseSpacing.s) {
            TextField("Écris ton message", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(RiseSpacing.s)
                .background(RiseColor.surface, in: RoundedRectangle(cornerRadius: RiseRadius.control, style: .continuous))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
            }
            .tint(RiseColor.recovery)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isResponding)
            .accessibilityLabel("Envoyer")
        }
        .padding(RiseSpacing.s)
        .background(RiseColor.background)
    }

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isResponding else { return }
        draft = ""
        errorText = nil
        messages.append(CoachMessage(role: .user, text: trimmed))
        isResponding = true
        Task {
            defer { isResponding = false }
            if CoachSafety.isDistress(trimmed) {
                // Détresse : RISE répond lui-même, sans attendre le modèle.
                messages.append(CoachMessage(role: .coach, text: CoachSafety.distressReply(name: context.userName, partner: context.partnerName)))
                return
            }
            do {
                let answer = try await respondWithRetry(to: trimmed)
                messages.append(CoachMessage(role: .coach, text: answer))
            } catch {
                // Réponse de secours calculée par RISE, et la vraie raison de l'échec, pour pouvoir la corriger.
                messages.append(CoachMessage(role: .coach, text: CoachSafety.fallback(context: context, currency: currency)))
                errorText = CoachSafety.explain(error)
            }
        }
    }

    /// Une seconde tentative avec une conversation neuve : elle règle les cas où l'historique devient trop long.
    private func respondWithRetry(to prompt: String) async throws -> String {
        do {
            return try await respond(to: prompt)
        } catch {
            #if canImport(FoundationModels)
            sessionBox = nil
            #endif
            return try await respond(to: prompt)
        }
    }

    private func respond(to prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session: LanguageModelSession
            if let existing = sessionBox as? LanguageModelSession {
                session = existing
            } else {
                // Garde-fous assouplis pour du texte : sans cela, le modèle bloque souvent les mots « pari », « alcool »…
                // RISE garde ses propres protections (consignes ci-dessus, détection de détresse avant l'envoi).
                let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
                session = LanguageModelSession(model: model, instructions: CoachPrompt.instructions(context: context, currency: currency))
                sessionBox = session
            }
            // Le message est encadré, comme le recommande Apple pour une saisie libre.
            let response = try await session.respond(to: "La personne t'écrit : « \(prompt) ». Réponds-lui comme son coach.")
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw CoachSafety.EmptyAnswer() }
            return text
        }
        #endif
        throw CancellationError()
    }
}

/// Protections et secours du coach, calculés par RISE (sans modèle d'IA).
enum CoachSafety {
    struct EmptyAnswer: Error {}

    static let distressWords = ["suicide", "me suicider", "me tuer", "en finir", "mourir", "plus envie de vivre", "me faire du mal", "me scarifier"]

    static func isDistress(_ text: String) -> Bool {
        let lower = text.lowercased()
        return distressWords.contains { lower.contains($0) }
    }

    /// Réponse de détresse personnalisée : le prénom et le partenaire de confiance, quand RISE les connaît.
    static func distressReply(name: String, partner: String) -> String {
        let who = name.isEmpty ? "" : "\(name), "
        let call = partner.isEmpty ? "ton partenaire de confiance ou un proche" : partner
        return "\(who)ce que tu ressens compte, et tu n'as pas à le porter seul. Appelle \(call) maintenant, et si tu es en danger, appelle les urgences de ton pays ou un médecin. Parler à quelqu'un, tout de suite, c'est le plus important."
    }

    /// Réponse de secours quand le modèle ne répond pas : le conseil le plus utile du coach à règles.
    static func fallback(context: CoachContext, currency: Currency) -> String {
        let tip = CoachService().tips(for: context, currency: currency).first { $0.kind != .money } ?? CoachService().tips(for: context, currency: currency).first
        let exercise = UrgeExercise.toolbox(for: context.addiction).first ?? .breathing
        var text = tip.map { "\($0.title) : \($0.message)" } ?? ""
        text += (text.isEmpty ? "" : " ") + "Si l'envie est là maintenant, essaie « \(exercise.title) » avec le bouton « L'envie me prend »."
        return text
    }

    /// Raison de l'échec, en clair, avec le code technique pour pouvoir la corriger.
    static func explain(_ error: Error) -> String {
        let code = String(describing: error)
        let lower = code.lowercased()
        let reason: String
        if lower.contains("unsupportedlanguage") || lower.contains("locale") {
            reason = "Apple Intelligence ne prend pas en charge la langue réglée sur ton iPhone. Vérifie Réglages > Apple Intelligence et Siri > Langue."
        } else if lower.contains("guardrail") || lower.contains("unsafe") {
            reason = "Le modèle d'Apple a bloqué ce message par prudence. Essaie de le dire autrement."
        } else if lower.contains("assets") || lower.contains("notready") || lower.contains("unavailable") {
            reason = "Le modèle d'Apple n'est pas encore prêt (téléchargement en cours ?). Réessaie un peu plus tard, iPhone branché et en Wi-Fi."
        } else if lower.contains("rate") || lower.contains("concurrent") {
            reason = "Le modèle d'Apple est occupé. Réessaie dans quelques secondes."
        } else if lower.contains("context") {
            reason = "La conversation est devenue trop longue. Ferme le coach et rouvre-le."
        } else {
            reason = "Le modèle d'Apple n'a pas pu répondre."
        }
        return "\(reason) Voici en attendant un conseil de RISE. (Code : \(code.prefix(120)))"
    }
}
