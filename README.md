# RISE

> Your money. Your habits. Your future.

Application iPhone de gestion financière personnelle et d'accompagnement à la réduction des paris sportifs.
SwiftUI · SwiftData · Swift Charts · iOS 17+. Données 100 % locales.

## Compilation

Le projet Xcode est généré à partir de `project.yml` avec [XcodeGen](https://github.com/yonaskolb/XcodeGen).

- **Sans Mac** : chaque modification poussée sur `main` est compilée et testée automatiquement
  par GitHub Actions (onglet *Actions* du dépôt).
- **Avec un Mac** : `brew install xcodegen && xcodegen generate`, puis ouvrir `RISE.xcodeproj`.

Les instructions d'installation sur iPhone seront ajoutées à l'étape 6.

## Organisation

```
RISE/App            point d'entrée, navigation
RISE/Core           devises, montants, périodes (puis modèles et services)
RISE/DesignSystem   couleurs, typographie, composants
RISE/Features       un dossier par rubrique (Accueil, Dépenses, Recovery, Objectifs, Analyses, Paramètres)
RISE/Resources      couleurs clair/sombre, icône
RISETests           tests automatiques (Swift Testing)
```
