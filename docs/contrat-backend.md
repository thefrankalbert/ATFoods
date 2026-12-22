# Contrat backend de l'app iOS

Ce que l'app Atfood lit et écrit sur le Supabase d'Attabl (le même projet que le tableau de bord web). Source de vérité du code : `Packages/Core/Networking/Sources/Networking/SupabaseNetworking.swift`. Toute migration ou changement de politique RLS qui touche un élément ci-dessous peut casser l'app déjà publiée : prévenir ici d'abord, rejouer les requêtes ci-dessous en REST avant la mise en production.

Clé utilisée par l'app : clé publique (publishable, `anon`). Tout passe par les politiques RLS avec la session de l'utilisateur connecté. Aucune clé de service dans l'app.

## Tables

| Table | Lecture (colonnes) | Écriture | Pourquoi |
|---|---|---|---|
| `admin_users` | `role`, `is_active`, `full_name`, `tenants(id, name, city, logo_url, subscription_plan, subscription_status, is_active, currency, at_food_enabled)` filtré par `user_id` | aucune | Établissements accessibles et rôle de la personne connectée |
| `menu_items` | `id, name, price, description, image_url, is_available, is_featured, category_id, name_en, description_en, allergens, calories, images, created_at, categories(name)` ; `deleted_at is null` ; `tenant_id` | insert (`DishFields` : `id`, `tenant_id`, nom, prix, description, `category_id`, `name_en`, `description_en`, `allergens`, `calories`, `is_available`, `is_featured`), update (champs modifiés, `is_available`, `image_url`, `images`, `image_source`, `image_uploaded_at`, `image_uploaded_by`), pas de suppression dure | Plats du menu |
| `categories` | `id, name, menu_id`, `display_order` ; filtre `tenant_id` et `is_active = true` (la RLS exige `true`, pas NULL) | insert (nom, `menu_id`, `display_order`, `tenant_id`) | Catégories d'un menu |
| `menus` | `id, name, parent_menu_id, display_order, is_transversal_menu` | aucune | Menus (et menus transversaux) d'un établissement |
| `dish_photo_drafts` | `id, storage_path, public_url, created_at` ; filtre `tenant_id`, `created_by`, `status` | insert (`tenant_id`, `created_by`, `status`, `storage_path`, `public_url`), delete | Brouillons de photos prises avant de créer le plat |

## Fonctions RPC

| RPC | Paramètres | Retour | Usage |
|---|---|---|---|
| `is_super_admin` | aucun | booléen | Compte opérateur de la plateforme (traité par le support, pas par l'app) |
| `has_tenant_write_permission` | `p_tenant` (uuid texte), `p_perm` (`menu.edit`) | booléen | Cacher les établissements où la personne ne peut pas modifier le menu |
| `delete_my_account` | aucun | n/a | Plus exécutable par `authenticated` ni `anon` (REVOKE) : l'app ne l'appelle plus. La suppression passe par `POST /api/mobile/account-deletion` (jeton Bearer, confirmation saisie, MFA vérifiée côté serveur) qui répond `403 forbidden` si la dernière authentification (claim `amr`) date de plus de 5 minutes ; l'app propose alors de refaire la confirmation (ré-authentification) au lieu de « Contactez le support » |
| `request_account_deletion` | aucun | `requested` | Demande tracée pour un propriétaire unique (traitée sous 30 jours) |

## Stockage

- Bucket public `menu-items`. Chemins : photos de plat et brouillons, un fichier par envoi avec suffixe unique (casse le cache CDN). Types : `image/jpeg`. Limites : refus `403` (droit) et `413` (taille) propagés à l'utilisateur ; sinon une seconde tentative avec `upsert`.
- Copie côté serveur d'un brouillon vers un plat (`copy`) : pas de renvoi du fichier.
- Nettoyage : l'ancienne photo est supprimée seulement si elle est dans ce bucket et qu'aucun autre plat ne l'utilise.

## Version minimale (`mobile_app_config`)

Table lue par l'app au lancement et à chaque retour au premier plan (`appVersionRequirement`, `checkMinimumVersion`). Lue avec la clé publique, avec ou sans session : la politique RLS doit autoriser la lecture à `anon` et à `authenticated`. Aucune écriture depuis l'app. Seules `min_version` et `store_url` (filtre `platform`) sont lues par le code ; les autres colonnes sont celles vues en production le 2026-12-05.

| Colonne | Type | Rôle |
|---|---|---|
| `platform` | texte, clé | `ios` (l'app lit la ligne `platform = 'ios'`) |
| `min_version` | texte | Version minimale acceptée, comparée numériquement à `CFBundleShortVersionString` ("1.2" = "1.2.0" < "1.10") |
| `store_url` | texte, nul permis | Page App Store de l'app (https seulement, sinon ignorée). Nulle le 2026-12-05 : l'écran de mise à jour renvoie alors vers `https://attabl.com/support` |
| `updated_at` | horodatage | Date du dernier changement |

Réponse inexploitable (réseau coupé, `min_version` illisible ou vide) : l'app reste utilisable, jamais bloquée. Cette table n'est pas dans les migrations du dépôt web : à vérifier avant toute migration (voir ci-dessous).

### Mettre à jour de force

Qui : le propriétaire du projet Supabase (rôle service, éditeur SQL), jamais l'app.

1. Publier d'abord la version corrigée sur l'App Store (`docs/release.md`) et renseigner `store_url` (page App Store de l'app).
2. Relever la version minimale : `update mobile_app_config set min_version = '1.1.0', updated_at = now() where platform = 'ios';`
3. Vérifier en REST : `GET /rest/v1/mobile_app_config?select=*` avec la clé publique renvoie la nouvelle valeur ; une app plus ancienne affiche « Mise à jour requise » à son prochain passage au premier plan.

Retour arrière (relèvement fait trop tôt ou par erreur) : remettre l'ancienne valeur, par exemple `min_version = '1.0.0'`. Les apps bloquées se débloquent au prochain retour au premier plan, sans réinstallation.

Versions prises en charge : la version publiée et la précédente. Une version plus ancienne n'est bloquée qu'en relevant `min_version` (point 2) quand un changement de backend la rend incompatible.

## Authentification

Supabase Auth : e-mail et mot de passe, Google (feuille système, même compte que le tableau de bord). Sign in with Apple prête mais coupée (`signInWithApple` dans `Project.swift`) tant que l'équipe Apple payante n'existe pas. À la suppression d'un compte lié à Apple, l'app envoie le code d'autorisation Apple (`appleAuthorizationCode`, appel `kind: staff` seulement) ; attabl.com l'échange et révoque l'accès chez Apple avant d'effacer le compte. Un compte Google peut se créer dans l'app (sans restaurant tant qu'un propriétaire ne l'invite pas) ; restaurants et abonnements se créent seulement sur le tableau de bord.

## Web (liens)

`https://attabl.com/login?source=app`, `/forgot-password`, `/support`, `/legal`, `/privacy` (voir `AttablWeb.swift`). Aucune page de tarif ou d'achat (guideline 3.1.1). Support : `support@attabl.com`.

## Contrôle avant toute migration

1. Chercher l'élément modifié dans ce document et dans `SupabaseNetworking.swift`.
2. Rejouer en REST avec un jeton d'un compte de test les lectures et écritures du tableau.
3. Ne jamais retirer une colonne ou une RPC lue par une version de l'app encore sur l'App Store.
