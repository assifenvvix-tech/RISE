import Observation
import SwiftUI
#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

// MARK: - Sites et mots-clés par habitude

/// Sites et mots-clés proposés pour chaque habitude. Les sites sont bloqués par adresse ;
/// iOS ne permet à aucune app de bloquer par mot-clé : les mots-clés servent à repérer les applis à ajouter.
enum BlockingList {
    static func sites(for addiction: AddictionKind) -> [String] {
        switch addiction {
        case .sportsBetting:
            ["1xbet.com", "melbet.com", "betwinner.com", "22bet.com", "bet365.com", "betway.com", "premierbet.com", "sportybet.com", "linebet.com", "parionssport.fdj.fr", "winamax.fr", "betclic.fr", "unibet.fr"]
        case .gambling:
            ["stake.com", "1win.com", "pokerstars.com", "888casino.com", "casino.com", "fdj.fr", "winamax.fr"]
        case .shopping:
            ["aliexpress.com", "temu.com", "shein.com", "jumia.com", "amazon.fr", "amazon.com"]
        case .gaming:
            ["store.steampowered.com", "epicgames.com", "roblox.com"]
        case .eating:
            ["glovoapp.com", "ubereats.com", "deliveroo.fr"]
        case .procrastination:
            ["youtube.com", "tiktok.com", "instagram.com", "facebook.com", "x.com", "netflix.com"]
        case .alcohol, .tobacco, .drugs, .other:
            []
        }
    }

    static func keywords(for addiction: AddictionKind) -> [String] {
        switch addiction {
        case .sportsBetting: ["pari", "paris sportifs", "bet", "cote", "pronostic", "1xbet", "PMU"]
        case .gambling: ["casino", "poker", "loterie", "machine à sous", "jackpot", "roulette"]
        case .shopping: ["promo", "soldes", "livraison gratuite", "panier", "boutique"]
        case .gaming: ["jeu", "skins", "gemmes", "pass de combat", "boutique du jeu"]
        case .eating: ["livraison de repas", "fast-food", "pizza", "commande"]
        case .procrastination: ["vidéos courtes", "réseaux sociaux", "séries", "streaming"]
        case .alcohol: ["bar", "livraison d'alcool", "apéro"]
        case .tobacco: ["vape", "chicha", "tabac"]
        case .drugs, .other: []
        }
    }

    /// Sites ajoutés par la personne (un par ligne), nettoyés.
    static func customSites(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .map { $0.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "www.", with: "") }
            .map { String($0.split(separator: "/").first ?? "") }
            .filter { $0.contains(".") && !$0.contains(" ") }
    }

    static func allSites(for addictions: [AddictionKind], custom: String) -> [String] {
        var seen = Set<String>()
        return (addictions.flatMap(sites(for:)) + customSites(custom)).filter { seen.insert($0).inserted }
    }
}

// MARK: - Blocage automatique (Temps d'écran)

/// Clés des réglages du blocage.
enum BlockingKey {
    static let selection = "screenTimeSelection"
    static let customSites = "screenTimeCustomSites"
    static let blockOnUrge = "screenTimeBlockOnUrge"
    static let urgeMinutes = "screenTimeUrgeMinutes"
    static let blockOnPayday = "screenTimeBlockOnPayday"
    static let blockedUntil = "screenTimeBlockedUntil"
    static let all = [selection, customSites, blockOnUrge, urgeMinutes, blockOnPayday, blockedUntil, "screenTimePaydayApplied", "screenTimeAddictions"]
}

/// Blocage des applis et sites choisis, avec l'API Temps d'écran d'Apple (FamilyControls et ManagedSettings).
/// Il faut l'autorisation de la personne, et une app signée avec la capacité « Family Controls »
/// (programme développeur Apple payant). Sans elle, iOS refuse l'autorisation et RISE affiche le guide manuel.
/// Sans extension de suivi, le blocage est levé à la prochaine ouverture de RISE après l'heure de fin.
@MainActor
@Observable
final class ScreenTimeBlocker {
    static let shared = ScreenTimeBlocker()

    enum Status: Equatable {
        case notDetermined
        case approved
        case unavailable(String)
    }

    private(set) var state: Status = .notDetermined
    private(set) var blockedUntil: Date?
    var lastError: String?

    private var defaults: UserDefaults { .standard }

    init() {
        let stored = UserDefaults.standard.double(forKey: BlockingKey.blockedUntil)
        blockedUntil = stored > 0 ? Date(timeIntervalSince1970: stored) : nil
        refreshState()
    }

    var isReady: Bool { state == .approved }

    var blockOnUrge: Bool {
        get { defaults.object(forKey: BlockingKey.blockOnUrge) as? Bool ?? true }
        set { defaults.set(newValue, forKey: BlockingKey.blockOnUrge) }
    }

    var urgeMinutes: Int {
        get { (defaults.object(forKey: BlockingKey.urgeMinutes) as? Int).map { max($0, 15) } ?? 120 }
        set { defaults.set(newValue, forKey: BlockingKey.urgeMinutes) }
    }

    var blockOnPayday: Bool {
        get { defaults.bool(forKey: BlockingKey.blockOnPayday) }
        set { defaults.set(newValue, forKey: BlockingKey.blockOnPayday) }
    }

    var customSites: String {
        get { defaults.string(forKey: BlockingKey.customSites) ?? "" }
        set { defaults.set(newValue, forKey: BlockingKey.customSites) }
    }

    func refreshState() {
        #if canImport(FamilyControls)
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: state = .approved
        case .denied: state = .unavailable("Autorisation refusée. Tu peux la redonner dans Réglages > Temps d'écran.")
        default: if case .unavailable = state {} else { state = .notDetermined }
        }
        #else
        state = .unavailable("Le blocage automatique n'est pas disponible sur cet appareil.")
        #endif
    }

    /// Demande l'autorisation Temps d'écran. Échoue sans la capacité « Family Controls ».
    func requestAuthorization() async {
        #if canImport(FamilyControls)
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            refreshState()
        } catch {
            state = .unavailable(Self.explain(error))
        }
        #endif
    }

    nonisolated static func explain(_ error: Error) -> String {
        let code = String(describing: error)
        let lower = code.lowercased()
        if lower.contains("entitlement") || lower.contains("invalidaccounttype") || lower.contains("unavailable") || lower.contains("invalidargument") {
            return "Apple réserve ce blocage aux apps signées avec la capacité « Family Controls », qui demande le programme développeur Apple (99 $ par an). Avec un compte gratuit, utilise le guide ci-dessous. (Code : \(code.prefix(80)))"
        }
        if lower.contains("restricted") {
            return "Temps d'écran est limité sur cet iPhone (contrôle parental ou gestion par une organisation). (Code : \(code.prefix(80)))"
        }
        return "iOS n'a pas accordé l'autorisation. Utilise le guide ci-dessous en attendant. (Code : \(code.prefix(80)))"
    }

    #if canImport(FamilyControls)
    private let store = ManagedSettingsStore()

    var selection: FamilyActivitySelection {
        get {
            guard let data = defaults.data(forKey: BlockingKey.selection),
                  let value = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else { return FamilyActivitySelection() }
            return value
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: BlockingKey.selection) }
    }

    var selectedCount: Int { selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count }
    #else
    var selectedCount: Int { 0 }
    #endif

    /// Bloque les applis et sites choisis jusqu'à `until`. Renvoie faux si l'autorisation manque.
    @discardableResult
    func block(until: Date, addictions: [AddictionKind]) -> Bool {
        refreshState()
        guard isReady else { return false }
        #if canImport(FamilyControls)
        let chosen = selection
        store.shield.applications = chosen.applicationTokens.isEmpty ? nil : chosen.applicationTokens
        if chosen.categoryTokens.isEmpty {
            store.shield.applicationCategories = nil
        } else {
            store.shield.applicationCategories = ShieldSettings.ActivityCategoryPolicy.specific(chosen.categoryTokens)
        }
        store.shield.webDomains = chosen.webDomainTokens.isEmpty ? nil : chosen.webDomainTokens
        let sites = BlockingList.allSites(for: addictions, custom: customSites)
        if sites.isEmpty {
            store.webContent.blockedByFilter = nil
        } else {
            let domains: Set<WebDomain> = Set(sites.map { WebDomain(domain: $0) })
            store.webContent.blockedByFilter = WebContentSettings.FilterPolicy.specific(domains)
        }
        #endif
        let end = max(until, blockedUntil ?? until)
        blockedUntil = end
        defaults.set(end.timeIntervalSince1970, forKey: BlockingKey.blockedUntil)
        return true
    }

    /// « L'envie me prend » : bloque pour la durée choisie si l'option est active. Renvoie l'heure de fin.
    func blockForUrge(addictions: [AddictionKind], now: Date = .now) -> Date? {
        guard blockOnUrge else { return nil }
        let addictionsToBlock = addictions + Self.trackedAddictions()
        return block(until: now.addingTimeInterval(TimeInterval(urgeMinutes * 60)), addictions: addictionsToBlock) ? blockedUntil : nil
    }

    /// Jour de paie : bloque jusqu'à minuit si l'option est active.
    func blockForPaydayIfNeeded(isPayday: Bool, now: Date = .now) {
        guard isPayday, blockOnPayday else { return }
        // Une seule fois par jour de paie : si la personne débloque, RISE ne rebloque pas à chaque ouverture.
        let key = Payday.key(for: now)
        guard defaults.string(forKey: "screenTimePaydayApplied") != key else { return }
        defaults.set(key, forKey: "screenTimePaydayApplied")
        let midnight = Calendar.rise.date(byAdding: .day, value: 1, to: Calendar.rise.startOfDay(for: now)) ?? now.addingTimeInterval(12 * 3600)
        block(until: midnight, addictions: Self.trackedAddictions())
    }

    func unblock() {
        #if canImport(FamilyControls)
        store.clearAllSettings()
        #endif
        blockedUntil = nil
        defaults.removeObject(forKey: BlockingKey.blockedUntil)
    }

    /// Lève le blocage dont l'heure de fin est passée (appelé à chaque ouverture de RISE).
    func unblockIfExpired(now: Date = .now) {
        if let blockedUntil, blockedUntil <= now { unblock() }
    }

    /// Habitudes suivies, mémorisées par l'écran Recovery pour le blocage du jour de paie.
    static func trackedAddictions() -> [AddictionKind] {
        (UserDefaults.standard.stringArray(forKey: "screenTimeAddictions") ?? []).compactMap(AddictionKind.init(rawValue:))
    }

    static func rememberTracked(_ addictions: [AddictionKind]) {
        UserDefaults.standard.set(addictions.map(\.rawValue), forKey: "screenTimeAddictions")
    }
}

// MARK: - Écran

/// Bloquer applis et sites : le blocage automatique quand c'est possible, sinon le guide Temps d'écran.
struct ScreenTimeGuideView: View {
    var addictions: [AddictionKind] = []

    @State private var blocker = ScreenTimeBlocker.shared
    @State private var isPicking = false
    @State private var customSites = ScreenTimeBlocker.shared.customSites
    @State private var blockOnUrge = ScreenTimeBlocker.shared.blockOnUrge
    @State private var blockOnPayday = ScreenTimeBlocker.shared.blockOnPayday
    @State private var urgeMinutes = ScreenTimeBlocker.shared.urgeMinutes
    @State private var copied = false
    #if canImport(FamilyControls)
    @State private var pickerSelection = FamilyActivitySelection()
    #endif

    private struct GuideStep: Identifiable {
        let id: Int
        let title: String
        let detail: String
    }

    private let websiteSteps = [
        GuideStep(id: 1, title: "Ouvre Réglages > Temps d'écran", detail: "Active Temps d'écran si ce n'est pas déjà fait."),
        GuideStep(id: 2, title: "Touche « Contenu et confidentialité »", detail: "Active l'interrupteur en haut de l'écran."),
        GuideStep(id: 3, title: "Contenu de l'App Store > Contenu web", detail: "Choisis « Limiter les sites web pour adultes »."),
        GuideStep(id: 4, title: "Sous « Ne jamais autoriser », ajoute les sites de ta liste", detail: "Un par un : RISE te donne la liste ci-dessus, à copier."),
    ]

    private let appSteps = [
        GuideStep(id: 1, title: "Réglages > Temps d'écran > Limites d'apps", detail: "Touche « Ajouter une limite »."),
        GuideStep(id: 2, title: "Sélectionne les apps qui te font craquer", detail: "Fixe une limite très courte, par exemple 1 minute par jour."),
        GuideStep(id: 3, title: "Confie le code à une personne de confiance", detail: "Dans Temps d'écran, « Utiliser un code » : demande-lui de le choisir."),
    ]

    private var shownAddictions: [AddictionKind] {
        let list = addictions.isEmpty ? [.sportsBetting] : addictions
        var seen = Set<AddictionKind>()
        return list.filter { seen.insert($0).inserted }
    }

    private var sites: [String] { BlockingList.allSites(for: shownAddictions, custom: customSites) }

    var body: some View {
        List {
            Section {
                Text("Quand l'envie te prend, RISE peut bloquer pendant un moment les applis et sites qui te font craquer. Tu choisis lesquels, et pour combien de temps.")
                    .font(.subheadline)
                    .foregroundStyle(RiseColor.inkSecondary)
                    .listRowBackground(Color.clear)
            }

            automaticSection

            Section {
                ForEach(shownAddictions) { addiction in
                    let keywords = BlockingList.keywords(for: addiction)
                    if !keywords.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(addiction.label).font(.subheadline.weight(.semibold))
                            Text("Mots-clés à repérer : \(keywords.joined(separator: ", "))").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                        }
                    }
                }
                if sites.isEmpty {
                    Text("Pas de site type pour cette habitude : ajoute les tiens ci-dessous.").font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                } else {
                    Text(sites.joined(separator: "\n")).font(.footnote.monospaced()).textSelection(.enabled)
                    Button(copied ? "Liste copiée" : "Copier la liste des sites") {
                        UIPasteboard.general.string = sites.joined(separator: "\n")
                        copied = true
                    }
                }
                VStack(alignment: .leading, spacing: RiseSpacing.xxs) {
                    Text("Mes sites en plus (un par ligne)").font(.footnote.weight(.medium))
                    TextEditor(text: $customSites)
                        .frame(minHeight: 70)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: customSites) { _, value in blocker.customSites = value }
                        .accessibilityLabel("Mes sites en plus")
                }
            } header: {
                Text("Sites et mots-clés de tes habitudes")
            } footer: {
                Text("iOS ne permet à aucune app de bloquer par mot-clé. RISE bloque les sites de cette liste par leur adresse ; les mots-clés t'aident à repérer les applis à choisir.")
            }

            Section("Sans blocage automatique : bloquer les sites") {
                ForEach(websiteSteps) { stepRow($0) }
            }
            Section("Sans blocage automatique : limiter les applis") {
                ForEach(appSteps) { stepRow($0) }
            }
            Section {
                Button("Ouvrir les Réglages") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(RiseColor.background)
        .navigationTitle("Bloquer applis et sites")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            blocker.refreshState()
            if !addictions.isEmpty { ScreenTimeBlocker.rememberTracked(addictions) }
        }
        #if canImport(FamilyControls)
        .familyActivityPicker(isPresented: $isPicking, selection: $pickerSelection)
        .onChange(of: pickerSelection) { _, value in blocker.selection = value }
        #endif
    }

    @ViewBuilder
    private var automaticSection: some View {
        Section {
            switch blocker.state {
            case .unavailable(let reason):
                Label("Blocage automatique indisponible", systemImage: "exclamationmark.triangle").foregroundStyle(RiseColor.warning)
                Text(reason).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
                Button("Réessayer") { Task { await blocker.requestAuthorization() } }
            case .notDetermined:
                Button {
                    Task { await blocker.requestAuthorization() }
                } label: {
                    Label("Autoriser RISE à bloquer (Temps d'écran)", systemImage: "hand.raised.slash")
                }
            case .approved:
                Button {
                    #if canImport(FamilyControls)
                    pickerSelection = blocker.selection
                    #endif
                    isPicking = true
                } label: {
                    Label(blocker.selectedCount == 0 ? "Choisir les applis et sites à bloquer" : "Applis et sites choisis : \(blocker.selectedCount)", systemImage: "apps.iphone")
                }
                Toggle("Bloquer quand l'envie me prend", isOn: $blockOnUrge)
                    .onChange(of: blockOnUrge) { _, value in blocker.blockOnUrge = value }
                if blockOnUrge {
                    Picker("Pendant", selection: $urgeMinutes) {
                        Text("30 minutes").tag(30)
                        Text("2 heures").tag(120)
                        Text("6 heures").tag(360)
                        Text("24 heures").tag(1440)
                    }
                    .onChange(of: urgeMinutes) { _, value in blocker.urgeMinutes = value }
                }
                Toggle("Bloquer le jour de paie", isOn: $blockOnPayday)
                    .onChange(of: blockOnPayday) { _, value in blocker.blockOnPayday = value }
                if let until = blocker.blockedUntil, until > .now {
                    Label("Bloqué jusqu'à \(until.formatted(date: .abbreviated, time: .shortened))", systemImage: "lock.fill").foregroundStyle(RiseColor.recovery)
                    Button("Débloquer maintenant", role: .destructive) { blocker.unblock() }
                } else {
                    Button("Bloquer maintenant pendant 2 heures") {
                        blocker.block(until: .now.addingTimeInterval(2 * 3600), addictions: shownAddictions)
                    }
                }
            }
        } header: {
            Text("Blocage automatique")
        } footer: {
            Text("Le blocage se lève à la première ouverture de RISE après l'heure de fin. Il utilise Temps d'écran d'Apple : rien ne quitte ton iPhone.")
        }
    }

    private func stepRow(_ step: GuideStep) -> some View {
        HStack(alignment: .top, spacing: RiseSpacing.s) {
            Text("\(step.id)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(RiseColor.onTint)
                .frame(width: 24, height: 24)
                .background(RiseColor.recovery, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title).font(.subheadline.weight(.semibold))
                Text(step.detail).font(.footnote).foregroundStyle(RiseColor.inkSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}
