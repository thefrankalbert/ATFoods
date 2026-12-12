# Captcha de connexion : tests de bout en bout (local et production)

Le captcha est activé sur le projet Supabase de production depuis le 2026-12-12 (voir le README) : le serveur exige
un jeton Turnstile pour `grant_type=password` (connexion et re-authentification avant suppression de compte).
L'app l'obtient dans une feuille qui charge
`https://attabl.com/auth/mobile-captcha`.

## Configuration de build

- `ATF_REQUIRES_CAPTCHA` (Project.swift) : `YES` en Release (captcha exigé en production), `NO` en Debug (pile locale sans captcha, tests).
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
   (modes `sheet` et `nosheet` en local ; le mode `wrongcreds` vise la production, voir la dernière section), et `NetworkingTests` avec `TEST_RUNNER_ATF_E2E_AUTH_URL` pour la connexion et la
   re-authentification sans interface.

## Preuve contre la production (sans compte réel)

Mode `wrongcreds` de `CaptchaE2ETest`, build Release sur simulateur, e-mail et mot de passe inventés (aucun compte
n'existe ni n'est créé) :

```
TEST_RUNNER_ATF_E2E_EMAIL=temoin-inexistant@example.com TEST_RUNNER_ATF_E2E_PASSWORD=<mot de passe inventé> \
TEST_RUNNER_ATF_E2E_MODE=wrongcreds xcodebuild test -workspace ATFood.xcworkspace -scheme ATFood \
  -configuration Release -destination "id=<simulateur>" -only-testing:ATFoodUITests/CaptchaE2ETest
```

Attendu avec `ATF_REQUIRES_CAPTCHA=YES` : la feuille s'ouvre, obtient un jeton de `https://attabl.com/auth/mobile-captcha`,
se ferme, et le serveur répond « Email ou mot de passe incorrect. ». Témoin négatif : même test en mode `nosheet` avec
`ATF_REQUIRES_CAPTCHA=NO` passé à `xcodebuild`, le serveur refuse avec « La vérification de sécurité a échoué. Réessayez. ».
