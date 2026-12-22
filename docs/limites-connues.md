# Limites connues (version 1.0)

Choix assumés ou contraintes du moment. Rien ici n'est un bug caché.

| Limite | Détail | Pour la lever |
|---|---|---|
| Mode clair seulement | `UIUserInterfaceStyle = Light` : les jetons de couleur sont clairs ; l'accueil et la caméra sont sombres par conception | Définir des jetons clair et sombre dans `ATFColors.swift`, retirer la clé Info.plist, repasser tous les écrans |
| Français seulement | Interface et fiche en français ; région de développement `fr`. Les plats gardent des champs `name_en` et `description_en` côté données | Passer les textes en catalogue de chaînes, ajouter une langue dans `Project.swift` |
| Sign in with Apple en attente | Code prêt (connexion, et révocation des jetons Apple à la suppression du compte via attabl.com), coupé par `signInWithApple = false` : l'équipe personnelle ne peut pas signer ce droit. La règle App Store 4.8 impose Apple dès qu'un autre connecteur social (Google) est proposé : à lever avant la soumission | Suivre `docs/release.md` étape 1.3 (équipe payante, Supabase, serveur de révocation en production, puis le drapeau) |
| Révocation Apple hors de l'app | Un compte lié à Apple supprimé depuis le web (pas de connexion Apple sur le web), retiré de l'équipe par le propriétaire, ou effacé par la purge des restaurants fermés depuis 30 jours n'est pas révoqué chez Apple : il faudrait garder un jeton Apple côté serveur | Stocker le jeton de rafraîchissement Apple à la connexion, chiffré, et le révoquer sur ces chemins |
| Envoi à App Store Connect impossible | Même cause : équipe personnelle | Équipe payante |
| iPhone seulement | Pas de mise en page iPad ni Mac ; l'app tourne en fenêtre iPhone sur iPad | Ajouter les destinations et les mises en page |
| Pas d'abonnement dans l'app | Un compte Google peut s'ouvrir dans l'app, mais restaurants et abonnements viennent du tableau de bord web (règle 3.1.1 : aucun achat dans l'app) ; l'accès à un restaurant vient d'une invitation | Hors périmètre |
| Pas de régression visuelle automatique | Les tests d'interface prennent des captures sans comparaison | Tests de captures de référence |
| Sentry : une seule sonde | Offre actuelle ; la sonde de production tourne sur GitHub Actions | Offre supérieure |
| Runner de CI unique | Le Mac du propriétaire, un job à la fois ; indisponible s'il est éteint | Runner dédié |
| Sentry SDK non à jour | Épinglé en 9.33.0 : la 9.35.0 télécharge des binaires qui ont coupé le job | Mettre à jour à la main quand le runner le permet |

## Décision : épinglage de certificat (certificate pinning) et anti-altération

Décision : **pas d'épinglage de certificat et pas de détection de jailbreak ni d'anti-altération dans la version 1.0.**

Raisons :
1. L'app est un client d'un Supabase hébergé : elle ne détient aucun secret (clé publique seulement) et la protection des données repose sur les politiques RLS côté serveur, pas sur le fait que le client soit authentique. Un client modifié ne peut rien faire de plus que ce que l'utilisateur connecté a déjà le droit de faire.
2. L'épinglage d'un certificat ou d'une clé publique sur un domaine Supabase géré par un tiers expose à une panne totale et immédiate lors d'une rotation de certificat, sans possibilité de correction rapide (retard de revue Apple, pas de retour arrière côté utilisateurs).
3. Les systèmes anti-altération sont contournables et créent des faux positifs (appareils d'entreprise, outils d'accessibilité) pour un bénéfice faible ici.

Compensations en place : TLS système (App Transport Security), session dans le Keychain, RLS sur toutes les tables du contrat, jetons de courte durée, clé publique seulement dans l'app.

À reconsidérer si : l'app stocke un jour des secrets ou des données de paiement, ou si un incident montre un abus par client modifié. Alors : épinglage sur la clé publique avec une clé de secours et une configuration distante pour le désactiver, plus App Attest.
