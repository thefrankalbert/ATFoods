# Atfood (iOS)

Companion app of the Attabl dashboard: photograph a dish and publish it on the restaurant menu.

## Environments

The backend comes from the build configuration (Project.swift, read by App/Env.swift):

| Build | Supabase | Account deletion service |
| --- | --- | --- |
| Release (TestFlight, App Store) | production `nqufpobuozrzwpeijkxt` | `https://attabl.com/api/mobile/account-deletion` |
| Debug (Xcode, simulator, tests) | local stack `http://127.0.0.1:54321` | local dashboard `http://127.0.0.1:3100` |

A Debug build never talks to production.

## Run against the local stack

Requirements: Docker running, Supabase CLI, `pnpm install` done in `../attabl-saas`.

1. Start the local Supabase and dashboard from the web repo (it loads the production schema snapshot, with no
   production data, and keeps everything running until Ctrl-C):

   ```sh
   cd ../attabl-saas
   JOURNEY_KEEP_UP=1 bash scripts/run-journeys-local.sh
   ```

2. Check the keys: `supabase status -o env` (from `../attabl-saas`). The app's Debug default is the standard local
   `ANON_KEY` of every Supabase stack. If yours differs, use step 3.

3. Generate and run:

   ```sh
   mise exec -- tuist generate --no-open
   ```

   Then run the `ATFood` scheme (Debug) on a simulator.

## Use another test instance

Set these before `tuist generate`, or pass the same names without `TUIST_` to `xcodebuild`
(`xcodebuild ... SUPABASE_URL=https://xyz.supabase.co SUPABASE_KEY=...`):

- `TUIST_SUPABASE_URL`: Supabase URL (a staging project or branch, never production)
- `TUIST_SUPABASE_KEY`: its public (anon or publishable) key
- `TUIST_ACCOUNT_DELETION_URL`: the matching dashboard's `/api/mobile/account-deletion`
- `TUIST_REQUIRES_CAPTCHA`: `YES` if that instance enforces a captcha on password sign-ins (default `NO`). Without it a
  password sign-in on such an instance fails with `captcha_failed` and no captcha sheet. See `docs/captcha-e2e.md`.

On a physical iPhone, `127.0.0.1` is the phone itself: use the Mac's local IP address instead.

## Captcha en production

Depuis le 2026-12-12, le Supabase de production (`nqufpobuozrzwpeijkxt`) exige un jeton Turnstile pour toute connexion
par mot de passe (sans jeton, le serveur répond `captcha_failed`). Le build Release a donc `ATF_REQUIRES_CAPTCHA=YES`
(Project.swift, `releaseBackend`) : l'app ouvre la feuille « Vérification de sécurité », qui charge
`https://attabl.com/auth/mobile-captcha`, récupère le jeton et l'envoie avec la connexion. Un build Release en `NO`
bloquerait toutes les connexions par e-mail.

La pile locale (Debug) n'a pas de captcha et reste en `NO` : `TUIST_REQUIRES_CAPTCHA=YES` ou `ATF_REQUIRES_CAPTCHA=YES`
(passé à `xcodebuild`) ne servent que pour une instance de test qui impose un captcha.

Reste à faire : l'essai réel sur iPhone en TestFlight (connexion e-mail et suppression de compte avec mot de passe). Il
attend une équipe Apple Developer payante, car l'envoi à App Store Connect est impossible avec l'équipe personnelle
(voir `docs/limites-connues.md`). La preuve faite en attendant : `docs/captcha-e2e.md`, section « Preuve contre la production ».

## Tests

- Unit tests: `xcodebuild test -scheme <Package>` inside each `Packages/*/*` folder that has `Tests`.
- UI tests with the mock backend: `-only-testing:ATFoodUITests/SmokeTest`.
- `LiveTest` runs against the Debug backend (the local stack) with `TEST_RUNNER_ATF_LIVE_EMAIL` and
  `TEST_RUNNER_ATF_LIVE_PASSWORD`; it is skipped without them.
