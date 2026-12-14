import SwiftUI

/// Paramètres. Profil, devise et apparence fonctionnent déjà ;
/// les autres rubriques sont branchées à l'étape 3 avec le stockage SwiftData.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("userName") private var userName = ""
    @AppStorage("currencyCode") private var currencyCode = Currency.default.code
    @AppStorage("appearance") private var appearance: AppearancePreference = .system

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil") {
                    TextField("Ton prénom", text: $userName)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                }

                Section {
                    Picker("Devise", selection: $currencyCode) {
                        ForEach(Currency.all) { currency in
                            Text(currency.name).tag(currency.code)
                        }
                    }
                    .pickerStyle(.navigationLink)
                } header: {
                    Text("Devise")
                } footer: {
                    Text("Exemple : \(MoneyFormatter.string(230_000 * Currency.with(code: currencyCode).minorUnitsPerMajor, currency: Currency.with(code: currencyCode)))")
                }

                Section("Apparence") {
                    Picker("Thème", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("À venir (étape 3)") {
                    upcoming("Budget mensuel et catégories", systemImage: "square.grid.2x2")
                    upcoming("Seuils d'alerte", systemImage: "bell.badge")
                    upcoming("Notifications", systemImage: "bell")
                    upcoming("Confidentialité et Face ID", systemImage: "faceid")
                    upcoming("Personne de confiance", systemImage: "person.2")
                    upcoming("Sauvegarde et export", systemImage: "square.and.arrow.up")
                }

                Section {
                    VStack(spacing: RiseSpacing.xxs) {
                        Text("RISE")
                            .font(.headline)
                        Text("Your money. Your habits. Your future.")
                            .font(.footnote)
                            .foregroundStyle(RiseColor.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle("Paramètres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private func upcoming(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .foregroundStyle(RiseColor.inkSecondary)
    }
}

#Preview { SettingsView() }
