# Captcha de connexion : test de bout en bout en local

Quand le captcha sera activé sur le projet Supabase de production (pas encore fait, voir le README), le serveur exigera
un jeton Turnstile pour `grant_type=password` (connexion et re-authentification avant suppression de compte).
L'app l'obtient dans une feuille qui charge
`https://attabl.com/auth/mobile-captcha`.

## Configuration de build

- `ATF_REQUIRES_CAPTCHA` (Project.swift) : `NO` en Release tant que le captcha n'est pas activé en production (puis `YES`), `NO` en Debug (pile locale sans captcha, tests).
  Pour une instance de test qui impose un captcha : `TUIST_REQUIRES_CAPTCHA=YES` avant `tuist generate`, ou
  `ATF_REQUIRES_CAPTCHA=YES` passe a `xcodebuild`. Un projet de staging sans captcha doit rester a `NO`.
- Condition de compilation `ATF_CAPTCHA_E2E` (`OTHER_SWIFT_FLAGS=-DATF_CAPTCHA_E2E`, jamais posée par un schema) :
  la feuille charge `http://127.0.0.1:3262/auth/mobile-captcha` et ne fait confiance qu'a `https://attabl.com` ET a cette origine locale. La compilation échoue si le drapeau est pose hors Debug.

## Montage

1. GoTrue v2.199.0 avec `GOTRUE_SECURITY_CAPTCHA_ENABLED=true`, fournisseur `turnstile`, secret de test Cloudflare
   `1x0000000000000000000000000000000AA`, et un petit mandataire qui expose `/auth/v1/*` (le SDK ajoute ce préfixe).
2. La page web servie sur le port 3262 avec la cle de site de test `1x00000000000000000000AA`
   (`NEXT_PUBLIC_TURNSTILE_SITE_KEY_INVISIBLE`). Servir en `next dev` : la CSP de production contient
   `upgrade-insecure-requests`, que WebKit applique aussi a `http://127.0.0.1` (page blanche).
3. `TEST_RUNNER_ATF_E2E_*` puis `xcodebuild test -only-testing:ATFoodUITests/CaptchaE2ETest`
   (modes `sheet` et `nosheet`), et `NetworkingTests` avec `TEST_RUNNER_ATF_E2E_AUTH_URL` pour la connexion et la
   re-authentification sans interface.
