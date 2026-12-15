# RISE

> Your money. Your habits. Your future.

Application iPhone de gestion financière personnelle et d’accompagnement pour réduire une habitude qui coûte (paris, alcool, tabac…).
SwiftUI · SwiftData · Swift Charts · iOS 17+. Données 100 % locales.

## Compilation

Le projet Xcode est généré à partir de `project.yml` avec [XcodeGen](https://github.com/yonaskolb/XcodeGen).

- **Sans Mac** : chaque modification poussée sur `main` est compilée et testée automatiquement
  par GitHub Actions (onglet *Actions* du dépôt).
- **Avec un Mac** : `brew install xcodegen && xcodegen generate`, puis ouvrir `RISE.xcodeproj`.

- **Version installable** : le workflow *Version installable* (onglet *Actions*) produit `RISE.ipa`
  et le projet Xcode prêt à ouvrir, publiés dans *Releases*.

Installation sur iPhone depuis Windows : voir [INSTALLATION.md](INSTALLATION.md).

## Tests

- `RISETests` : 70 tests des calculs, des alertes, des notifications programmées et de la sauvegarde.
- `RISEUITests` : 5 parcours joués sur simulateur (premier lancement, saisie, seuil d'alerte, envie de parier, navigation).

## Organisation

```
RISE/App            point d'entrée, navigation
RISE/Core           devises, montants, périodes (puis modèles et services)
RISE/DesignSystem   couleurs, typographie, composants
RISE/Features       un dossier par écran ; 3 onglets : Accueil, Argent (Money : opérations, budgets, objectifs, bilan), Recovery ; plus Paramètres
RISE/Resources      couleurs clair/sombre, icône
RISETests           tests automatiques (Swift Testing)
RISEUITests         tests d'interface (XCUITest)
```
