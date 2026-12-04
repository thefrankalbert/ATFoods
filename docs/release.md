# Procédure de livraison (TestFlight puis App Store)

Prérequis : compte Apple Developer payant, équipe réglée dans `DEVELOPMENT_TEAM` de `Project.swift` (aujourd'hui l'équipe personnelle `XK5L7S88SQ`, qui permet l'installation sur appareil mais pas l'envoi à App Store Connect). Voir `docs/limites-connues.md`.

## 1. Préparer

1. Partir de `main` à jour, CI verte (« Unit tests and builds », « No em or en dash »).
2. Numéros dans `Project.swift` (bloc `settings`) :
   - `MARKETING_VERSION` : version visible (1.0.0, 1.0.1...). Change à chaque nouvelle version publique.
   - `CURRENT_PROJECT_VERSION` : numéro de build. Doit augmenter à chaque envoi, même pour une même version. Règle : +1 à chaque archive envoyée.
3. Si l'équipe payante est prête : remplacer `DEVELOPMENT_TEAM`, passer `signInWithApple` à `true` (et activer le fournisseur Apple sur Supabase, client ID `com.attable.atfood`).
4. Mettre à jour `docs/app-store/` (fiche, notes de revue, captures) si l'interface a changé.
5. Commit « chore(release): 1.0.0 (build N) », PR, fusion.

## 2. Archiver et envoyer à TestFlight

```bash
mise exec -- tuist generate --no-open
xcodebuild archive -workspace ATFood.xcworkspace -scheme ATFood -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/ATFood.xcarchive
```

Puis Xcode > Window > Organizer > Distribute App > App Store Connect > Upload. Le script de phase de build envoie les symboles de débogage à Sentry (projet `atfood-ios`) : il faut `sentry-cli` installé et `~/.sentryclirc` ; sans cela un avertissement est écrit et les plantages ne seront pas symbolisés.

## 3. TestFlight

1. Attendre le traitement du build (e-mail Apple).
2. Tests internes : tester le parcours photo, nouveau plat, enregistrer, brouillons, suppression de compte, avec le compte de démo.
3. Ouvrir Sentry (voir `docs/exploitation.md`) : aucun nouveau plantage sur le build avant d'avancer.

## 4. App Store

1. App Store Connect > version > choisir le build.
2. Coller la fiche (`docs/app-store/fiche-app-store.md`), les notes de revue (`review-notes.md`), les captures (`captures/`).
3. Confidentialité : voir `docs/app-store/confidentialite-et-age.md`.
4. Sortie manuelle ou par étapes (publication par phases de 7 jours conseillée pour pouvoir stopper).
5. Poser l'étiquette git sur le commit livré : `git tag v1.0.0-build1 && git push origin v1.0.0-build1`.

## 5. Après la sortie

Surveiller Sentry et la sonde de production (`.github/workflows/sonde-production.yml`) pendant 48 h. En cas de problème : `docs/retour-arriere.md`.
