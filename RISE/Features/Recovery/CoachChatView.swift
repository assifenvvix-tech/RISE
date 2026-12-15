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

/// Consignes données au modèle : ton, limites et contexte de l'utilisateur.
enum CoachPrompt {
    static func instructions(context: CoachContext, currency: Currency) -> String {
        func money(_ amount: Int64) -> String { MoneyFormatter.string(amount, currency: currency) }
        var facts: [String] = [
            "Habitude à changer : \(context.name).",
            "Objectif : \(context.mode.label.lowercased()).",
            "Jours \(context.addiction.withoutLabel.lowercased()) : \(context.daysWithout) (record : \(context.longestStreak)).",
            "Envies surmontées : \(context.urgesOvercome) sur \(context.urgesTotal).",
        ]
        if context.monthlyCost > 0 { facts.append("Coût estimé : \(money(context.monthlyCost)) par mois.") }
        if context.pastSpending > 0 { facts.append("Déjà dépensé avant de commencer : environ \(money(context.pastSpending)).") }
        if context.avoidedAmount > 0 { facts.append("Argent gardé grâce aux envies surmontées : \(money(context.avoidedAmount)).") }
        if let mood = context.frequentMood { facts.append("Émotion la plus fréquente lors des envies : \(mood.label.lowercased()).") }
        if let goal = context.goalName { facts.append("Objectif d'épargne : \(goal).") }

        return """
        Tu es le coach de RISE, une application qui aide à reprendre le contrôle de son argent et de ses habitudes.
        Réponds toujours en français, en tutoyant, avec bienveillance et sans jamais juger ni culpabiliser.
        Sois bref : 2 à 5 phrases, concrètes, avec une action simple à faire maintenant.
        Tu n'es ni médecin ni psychologue : ne pose aucun diagnostic, ne donne aucun dosage ni traitement.
        Pour l'alcool ou les drogues, rappelle qu'arrêter brutalement après une forte consommation peut être dangereux et qu'il faut en parler à un médecin.
        Si la personne évoque des idées suicidaires, de la violence ou un danger immédiat, dis-lui avec douceur de contacter tout de suite les urgences de son pays ou une personne de confiance.
        N'invente aucun chiffre : utilise seulement ceux ci-dessous.
        Situation de la personne :
        \(facts.joined(separator: "\n"))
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
            do {
                let answer = try await respond(to: trimmed)
                messages.append(CoachMessage(role: .coach, text: answer))
            } catch {
                errorText = "Le coach n'a pas pu répondre. Reformule ton message ou réessaie."
            }
        }
    }

    private func respond(to prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session: LanguageModelSession
            if let existing = sessionBox as? LanguageModelSession {
                session = existing
            } else {
                session = LanguageModelSession(instructions: CoachPrompt.instructions(context: context, currency: currency))
                sessionBox = session
            }
            let response = try await session.respond(to: prompt)
            return response.content
        }
        #endif
        throw CancellationError()
    }
}
