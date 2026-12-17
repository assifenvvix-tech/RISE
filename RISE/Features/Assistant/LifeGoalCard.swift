import SwiftData
import SwiftUI
import UIKit

/// Rêve de la personne, tel qu'affiché sur l'Accueil.
struct LifeGoalItem: Identifiable, Equatable {
    let id: UUID
    var name: String
    var systemImage: String
    var saved: Int64
    var target: Int64
    var targetDate: Date?
    var photoData: Data?

    var progress: Double { target > 0 ? min(Double(saved) / Double(target), 1) : 0 }

    /// Somme à mettre de côté chaque mois pour tenir la date.
    func monthlyNeeded(from now: Date = .now, calendar: Calendar = .rise) -> Int64? {
        guard let targetDate else { return nil }
        let months = calendar.dateComponents([.month], from: calendar.startOfMonth(for: now), to: calendar.startOfMonth(for: targetDate)).month ?? 0
        let amount = LifePlan.monthlyTarget(cost: target, saved: saved, months: max(months, 1))
        return amount > 0 ? amount : nil
    }
}

/// Carte du rêve : photo, jauge qui monte, effort mensuel, et la phrase de RISE.
struct LifeGoalCard: View {
    let item: LifeGoalItem
    /// Phrase de RISE affichée sous la carte (nil pour ne rien afficher).
    var line: String?

    @Environment(\.riseCurrency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let data = item.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 150)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .overlay(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom))
                } else {
                    LinearGradient(colors: [RiseColor.accent, RiseColor.accent.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .frame(height: 110)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: item.systemImage)
                                .font(.system(size: 44, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.35))
                                .padding(RiseSpacing.m)
                        }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mon rêve").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    Text(item.name).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                }
                .padding(RiseSpacing.m)
            }

            VStack(alignment: .leading, spacing: RiseSpacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(MoneyFormatter.string(item.saved, currency: currency))
                        .font(.riseAmountSmall)
                        .foregroundStyle(RiseColor.ink)
                    Text("sur \(MoneyFormatter.string(item.target, currency: currency))")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                    Spacer()
                    Text("\(Int((item.progress * 100).rounded())) %")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseColor.accent)
                }
                RiseProgressBar(value: item.progress, tint: RiseColor.accent, height: 10)
                if let monthly = item.monthlyNeeded(), let date = item.targetDate {
                    Text("\(MoneyFormatter.string(monthly, currency: currency)) par mois pour y arriver en \(date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "fr_FR"))))")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
                if let line {
                    HStack(alignment: .top, spacing: RiseSpacing.xs) {
                        AssistantAvatar(size: 22)
                        Text(line).font(.footnote).foregroundStyle(RiseColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, RiseSpacing.xxs)
                }
            }
            .padding(RiseSpacing.m)
        }
        .background(RiseColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: RiseRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Invitation, pour les personnes déjà inscrites, à confier leur rêve à RISE.
struct DreamInvitationCard: View {
    var body: some View {
        RiseCard {
            HStack(alignment: .top, spacing: RiseSpacing.s) {
                AssistantAvatar(size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quel est ton plus grand rêve ?").font(.headline).foregroundStyle(RiseColor.ink)
                    Text("Dis-le à RISE : il calcule ce qu'il faut mettre de côté chaque mois et te le rappelle à chaque envie de dépenser.")
                        .font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(RiseColor.inkSecondary)
            }
        }
    }
}

/// Enregistrement du rêve : un seul objectif de vie à la fois.
enum LifeGoalActions {
    static func setLifeGoal(name: String, cost: Int64, targetDate: Date?, photoData: Data?, in context: ModelContext) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, cost > 0 else { return }
        for goal in try context.fetch(FetchDescriptor<SavingsGoal>()) where goal.isLifeGoal {
            goal.isLifeGoal = false
        }
        let goal = SavingsGoal(name: trimmed, symbolName: DreamOption.symbol(for: trimmed), color: .emerald, targetAmount: cost, targetDate: targetDate)
        goal.isLifeGoal = true
        goal.photoData = photoData
        context.insert(goal)
    }
}

/// Réduit une photo pour la stocker sans alourdir l'app ni les sauvegardes.
enum PhotoResizer {
    static func jpeg(from data: Data, maxSide: CGFloat = 1200, quality: CGFloat = 0.75) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}

/// Tableau des victoires du mois.
struct VictoriesCard: View {
    let summary: VictorySummary
    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            HStack(spacing: RiseSpacing.s) {
                Image(systemName: "trophy.fill")
                    .font(.title2)
                    .foregroundStyle(RiseColor.gold)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mes victoires ce mois-ci").font(.riseCardTitle).foregroundStyle(RiseColor.ink)
                    Text("Tu as refusé \(summary.refusedCount) envie\(summary.refusedCount > 1 ? "s" : "") et gardé \(MoneyFormatter.string(summary.keptAmount, currency: currency)).")
                        .font(.subheadline)
                        .foregroundStyle(RiseColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Envie mise en attente 24 heures.
struct WaitingUrgeCard: View {
    let item: WaitingUrgeItem
    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            HStack(spacing: RiseSpacing.s) {
                Image(systemName: item.isDue ? "bell.badge.fill" : "hourglass")
                    .font(.title3)
                    .foregroundStyle(item.isDue ? RiseColor.accent : RiseColor.inkSecondary)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.isDue ? "Toujours envie ? C'est le moment de décider" : "En attente jusqu'à \(item.remindAt.formatted(.dateTime.weekday(.wide).hour().minute().locale(Locale(identifier: "fr_FR"))))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseColor.ink)
                    Text("\(item.label) · \(MoneyFormatter.string(item.amount, currency: currency))")
                        .font(.footnote)
                        .foregroundStyle(RiseColor.inkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Jour de paie : RISE dit « tiens bon » et propose de mettre de côté pour le rêve, avant tout le reste.
struct PaydayCard: View {
    let item: PaydayItem
    var name: String = ""
    var tone: AssistantTone = .gentle
    var onPutAside: ((Int64) -> Void)? = nil
    var onLater: () -> Void = {}
    @Environment(\.riseCurrency) private var currency

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(alignment: .top, spacing: RiseSpacing.s) {
                    AssistantAvatar(size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Jour de paie : tiens bon").font(.headline).foregroundStyle(RiseColor.ink)
                        Text(AssistantVoice.payday(name: name, tone: tone))
                            .font(.subheadline)
                            .foregroundStyle(RiseColor.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if let amount = item.suggestedAmount, let onPutAside {
                    Button {
                        onPutAside(amount)
                    } label: {
                        Text("Mettre \(MoneyFormatter.string(amount, currency: currency)) de côté pour mon rêve")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.risePrimary)
                }
                Button(item.suggestedAmount == nil ? "Merci, c'est noté" : "Plus tard", action: onLater)
                    .buttonStyle(.riseSecondary)
            }
        }
    }
}

/// Bilan du soir : les chiffres sont calculés par RISE ; le modèle d'Apple les formule avec le prénom et le ton choisi.
/// Sans modèle disponible, RISE garde sa propre phrase.
struct NightlySummaryCard: View {
    let summary: NightlySummary
    var name: String = ""
    var tone: AssistantTone = .gentle
    @Environment(\.riseCurrency) private var currency
    @State private var aiLine: String?

    var body: some View {
        RiseCard {
            VStack(alignment: .leading, spacing: RiseSpacing.s) {
                HStack(alignment: .top, spacing: RiseSpacing.s) {
                    AssistantAvatar(size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ton bilan du soir").font(.headline).foregroundStyle(RiseColor.ink)
                        Text(aiLine ?? summary.fallbackLine(name: name, tone: tone))
                            .font(.subheadline)
                            .foregroundStyle(RiseColor.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                ForEach(summary.facts(currency: currency), id: \.self) { fact in
                    Label(fact, systemImage: "checkmark.circle").font(.footnote).foregroundStyle(RiseColor.ink)
                }
            }
        }
        .task(id: summary) {
            let who = name.isEmpty ? "la personne" : name
            let prompt = "Fais le bilan du soir de \(who) en deux phrases, à partir de ces faits seulement : \(summary.facts(currency: currency).joined(separator: " ; ")). Félicite ce qui a été tenu, sans juger les écarts, et termine par une petite action pour demain."
            aiLine = await AssistantModel.shortReply(to: prompt, tone: tone)
        }
    }
}
