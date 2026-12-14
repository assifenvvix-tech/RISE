import SwiftData
import SwiftUI

/// Paramètres de RISE.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.currencyCode) private var currencyCode = Currency.default.code
    @AppStorage(SettingsKey.appearance) private var appearance: AppearancePreference = .system
    @Environment(\.modelContext) private var modelContext
    @State private var currencyError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil") {
                    TextField("Ton prénom", text: $userName)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                }

                Section("Budget et catégories") {
                    NavigationLink { BudgetSettingsView() } label: {
                        Label("Budget mensuel", systemImage: "chart.pie")
                    }
                    NavigationLink { CategoriesSettingsView() } label: {
                        Label("Catégories", systemImage: "square.grid.2x2")
                    }
                    NavigationLink { AlertRulesView() } label: {
                        Label("Seuils d'alerte", systemImage: "bell.badge")
                    }
                }

                Section {
                    Picker("Devise", selection: Binding(
                        get: { currencyCode },
                        set: { newCode in
                            guard newCode != currencyCode else { return }
                            do {
                                try CurrencyChangeService.change(from: Currency.with(code: currencyCode), to: Currency.with(code: newCode), in: modelContext)
                            } catch {
                                currencyError = error.localizedDescription
                            }
                        }
                    )) {
                        ForEach(Currency.all) { currency in
                            Text(currency.name).tag(currency.code)
                        }
                    }
                    .pickerStyle(.navigationLink)
                } header: {
                    Text("Devise")
                } footer: {
                    Text("Exemple : \(MoneyFormatter.string(230_000 * Currency.with(code: currencyCode).minorUnitsPerMajor, currency: Currency.with(code: currencyCode))). Changer de devise garde les mêmes chiffres (230 000 reste 230 000) : RISE ne fait pas de conversion de taux de change. Les centimes sont arrondis si la nouvelle devise n'en a pas.")
                }

                Section("Notifications et confidentialité") {
                    NavigationLink { NotificationSettingsView() } label: {
                        Label("Notifications", systemImage: "bell")
                    }
                    NavigationLink { PrivacySettingsView() } label: {
                        Label("Confidentialité et \(AppLockService.biometryName)", systemImage: "faceid")
                    }
                    NavigationLink { TrustedContactView() } label: {
                        Label("Personne de confiance", systemImage: "person.2")
                    }
                }

                Section("Apparence") {
                    Picker("Thème", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Données") {
                    NavigationLink { DataManagementView() } label: {
                        Label("Sauvegarde et export", systemImage: "square.and.arrow.up")
                    }
                }

                Section {
                    VStack(spacing: RiseSpacing.xxs) {
                        Text("RISE")
                            .font(.headline)
                        Text("Your money. Your habits. Your future.")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                        Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") · données stockées uniquement sur cet iPhone")
                            .font(.caption2)
                            .foregroundStyle(RiseColor.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle("Paramètres")
            .alert("Changement de devise impossible", isPresented: Binding(get: { currencyError != nil }, set: { if !$0 { currencyError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(currencyError ?? "")
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    SettingsView().modelContainer(try! ModelContainerFactory.makeInMemory())
}
