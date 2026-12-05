# Retour arrière

Apple ne permet pas de ré-installer une ancienne version chez les utilisateurs. Un retour arrière se fait donc par trois leviers, du plus rapide au plus lent.

## 1. Arrêter la diffusion (minutes)

- Si la sortie est par étapes : App Store Connect > version > « Pause Phased Release ». Les nouveaux utilisateurs reçoivent la version précédente.
- Retirer la version de la vente (« Remove from sale ») seulement en dernier recours : les installés restent installés.

## 2. Corriger côté serveur (heures)

Beaucoup de pannes viennent du backend, pas de l'app. Le contrat de ce que l'app attend est dans `docs/contrat-backend.md`.
- Migration fautive : appliquer la migration inverse (toujours écrire la migration de retour avant la migration), puis rejouer les requêtes du contrat en REST.
- Politique RLS trop stricte : restaurer la politique précédente depuis l'historique des migrations.
- Vérifier avec la sonde (`.github/workflows/sonde-production.yml`, lancement manuel possible).

## 3. Publier une version corrective (jours)

1. Sur `main`, `git revert <commit fautif>` (jamais de réécriture d'historique : `main` est protégée).
2. Passer `CURRENT_PROJECT_VERSION` à +1 (voir `docs/release.md`).
3. Envoyer à TestFlight, tester, soumettre. Demander une « expedited review » à Apple si l'app est inutilisable (formulaire dans App Store Connect > Contact Us).
4. Étiqueter le commit livré.

## Quand choisir quoi

| Symptôme | Action |
|---|---|
| Plantage au lancement chez tous | 1 puis 3 |
| Erreurs de chargement du menu, enregistrement refusé | 2 (backend) |
| Défaut visuel ou texte | 3 sans urgence |
| Fuite de données | 2 immédiat, couper l'accès concerné, puis `docs/exploitation.md` |
