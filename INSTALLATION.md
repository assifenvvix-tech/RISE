# Installer RISE sur ton iPhone sans Mac

Ce guide part d'un PC Windows. Il ne demande ni Mac, ni compte développeur payant.

## Ce qu'il te faut

- Un PC sous Windows 10 ou 11, avec un câble USB pour l'iPhone.
- Un iPhone sous iOS 17 ou plus récent.
- Un identifiant Apple. Sideloadly est un outil tiers à qui tu donnes ton mot de passe Apple :
  tu peux créer un identifiant Apple secondaire, gratuit, rien que pour ça.

## 1. Télécharger l'app

1. Sur github.com, connecte-toi avec le compte du dépôt RISE.
2. Ouvre le dépôt **RISE**, puis **Releases** (colonne de droite).
3. Dans la version la plus récente, télécharge **RISE.ipa**.

Pour fabriquer une nouvelle version : onglet **Actions** → **Version installable** →
**Run workflow**. Après 5 minutes environ, elle apparaît dans Releases.

## 2. Préparer le PC (une seule fois)

1. Si iTunes ou iCloud viennent du Microsoft Store, désinstalle-les.
2. Installe les versions web d'**iTunes** et d'**iCloud**. Les liens sont sur sideloadly.io.
3. Installe **Sideloadly** depuis https://sideloadly.io.

## 3. Installer RISE

1. Branche l'iPhone en USB, déverrouille-le et touche **Se fier à cet ordinateur**.
2. Ouvre Sideloadly. L'iPhone doit apparaître en haut.
3. Glisse **RISE.ipa** dans la fenêtre.
4. Saisis ton identifiant Apple, puis clique **Start**.
5. Saisis le mot de passe, puis le code à deux facteurs s'il est demandé.
6. Attends « Done ».

## 4. Autoriser l'app sur l'iPhone (une seule fois)

1. **Réglages → Confidentialité et sécurité → Mode développeur** : active-le. L'iPhone redémarre.
   Au redémarrage, confirme **Activer**.
2. **Réglages → Général → VPN et gestion de l'appareil** : touche ton identifiant Apple, puis **Faire confiance**.
3. Ouvre RISE.

## 5. Premier lancement : ce qu'il faut tester

C'est la première fois que RISE tourne sur un vrai iPhone. Ces points n'ont pas pu être vérifiés sur simulateur :

- **Face ID** : Paramètres → Confidentialité et Face ID → active le verrou. Quitte l'app, attends
  quelques secondes et reviens : Face ID doit être demandé.
- **Notifications** : accepte l'autorisation à la fin de l'accueil, ou plus tard dans Paramètres → Notifications.
  Règle le rappel du soir 2 minutes plus tard, puis ferme l'app : la notification doit arriver.
- **Dépassement de budget** : définis un petit budget sur une catégorie, puis saisis une dépense plus grande.
  Une notification doit s'afficher.
- **Sauvegarde** : Paramètres → Sauvegarde et export → exporte une sauvegarde dans l'app Fichiers.

Si quelque chose ne marche pas, note l'écran et ce que tu as fait : c'est corrigeable.

## 6. Tous les 7 jours : renouveler

Avec un identifiant Apple gratuit, la signature expire au bout de **7 jours**. Ensuite, l'app ne s'ouvre plus.
Tes données restent sur l'iPhone.

- **Automatique** : coche l'option de renouvellement automatique dans Sideloadly. Le PC doit être allumé,
  avec l'iPhone joignable en USB ou en Wi-Fi sur le même réseau. Pour le Wi-Fi, dans iTunes :
  iPhone → Résumé → **Synchroniser avec cet iPhone en Wi-Fi**.
- **À la main** : refais l'étape 3 avec le même fichier et **le même identifiant Apple**.

Conseil : exporte une sauvegarde chaque semaine, avant de renouveler.

## 7. Mettre à jour RISE

Télécharge le nouveau RISE.ipa et refais l'étape 3 avec le même identifiant Apple.
L'app est remplacée et tes données sont conservées.

## Limites à connaître

- Identifiant Apple gratuit : 7 jours de validité, 3 apps installées de cette façon au maximum.
- Avec l'Apple Developer Program (99 $ par an), la signature dure 1 an. On pourra aussi passer par
  TestFlight : GitHub Actions peut envoyer l'app directement, toujours sans Mac.
- Pas de synchronisation iCloud : les données sont sur cet iPhone uniquement. Elles sont aussi incluses
  dans la sauvegarde iCloud ou ordinateur de l'iPhone, et dans tes exports.
- Le blocage des applis de paris via Temps d'écran n'est pas intégré : Apple réserve cette fonction
  aux apps validées. Un guide dans Recovery explique comment le régler à la main.

## Dépannage

| Problème | Solution |
|---|---|
| Sideloadly ne voit pas l'iPhone, erreur `NP_E_CONN_FAILED` ou `AFC_E_MUX_ERROR` | Désinstaller iTunes du Microsoft Store et installer la version web, puis rebrancher |
| « Développeur non approuvé » à l'ouverture | Étape 4.2 |
| Le Mode développeur n'apparaît pas | Installer RISE une première fois avec Sideloadly : l'option apparaît ensuite |
| L'app s'ouvre puis se ferme aussitôt | La signature a expiré : étape 6 |
| Erreur liée au nombre d'apps | Avec un identifiant gratuit, 3 apps au maximum : supprimer une autre app installée avec Sideloadly |

## Avec un Mac (plus tard)

Télécharge **RISE-projet-Xcode.zip** dans Releases, ouvre `RISE.xcodeproj` avec Xcode 16 ou plus récent,
choisis ton équipe dans **Signing & Capabilities**, branche l'iPhone et clique ▶︎.

## Version 1.4 : activer le blocage automatique des applis et sites (facultatif)

Le blocage automatique (Recovery > Bloquer applis et sites) utilise l'API Temps d'écran d'Apple.
Apple ne l'autorise qu'aux apps signées avec la capacité « Family Controls », réservée au
programme développeur Apple payant (99 $ par an). Avec un compte gratuit, RISE affiche
« Blocage automatique indisponible » et propose le guide manuel : tout le reste fonctionne.

Avec un compte payant, dans Xcode :
1. Sélectionne la cible RISE > Signing & Capabilities > « + Capability » > Family Controls.
2. Choisis ton équipe payante dans « Team », puis lance l'app sur ton iPhone.
3. Dans RISE : Recovery > Bloquer applis et sites > « Autoriser RISE à bloquer », puis choisis les applis.

Pour publier sur l'App Store, Apple demande en plus une autorisation « Family Controls (Distribution) »
à demander sur developer.apple.com.

## Version 1.4 : changer de profil

Paramètres > Profil > « Changer de profil ou se déconnecter ». Tu peux garder une copie du profil
actuel sur l'iPhone (elle reste privée, dans le dossier de RISE) et la reprendre plus tard, depuis
le même écran ou depuis le bouton « Reprendre un profil » du premier écran.
