# App Review notes (paste into "App Review Information > Notes")

Atfood is a companion app for restaurant owners and staff who already use Attabl (https://attabl.com), a B2B SaaS
that hosts a restaurant's online menu and QR menu. The app has one job: take a photo of a dish and publish it on
the restaurant's menu, and keep that menu up to date (price, availability, description, allergens).

**Sign-in.** Restaurants and their team accounts are created from the Attabl web dashboard, as part of a business
subscription sold outside the app to businesses. The app sells nothing and shows no prices. "Continuer avec Google"
and "Continuer avec Apple" (Sign in with Apple) sign in with an existing Google account or Apple ID, and create an
Attabl account the first time that account is used; such an account has no restaurant until an owner invites it, and
the app then shows "Aucun établissement accessible" with the signed-in e-mail, sign-out and account deletion. Accounts with two-factor authentication (set up on the web) enter their
authenticator code after signing in.

**Demo account** (enter in the Sign-in fields above):
- User name: review@attabl.com
- Password: the one set when running docs/app-store/demo-account.sql

Before the password sign-in, a short Cloudflare check (anti-bot) may open in a sheet; it usually passes on its own
in a few seconds. If it asks for an action, tick the box shown, then sign in.

The demo account is an administrator of "Restaurant Démo Atfood", a test restaurant with four dishes.

**How to test the main flow**
1. Skip the three intro screens and sign in.
2. Home lists the dishes. The switch on each row marks a dish available or sold out.
3. Tap "Prendre une photo" (Take a photo). Allow the camera, shoot any plate, tap "Utiliser" (Use).
4. Tap "Créer un nouveau plat" (Create a new dish), enter a name and a price, pick a category, tap "Enregistrer" (Save).
5. The dish appears on Home and on the public menu of the demo restaurant.

**Account deletion.** Profile (person icon, top right) > "Supprimer mon compte" (or, for an account with no
restaurant, the same link on the restaurant list). The user types the confirmation shown (the restaurant name for an
owner, the word SUPPRIMER otherwise) and signs in again (password, Google, or Apple), then the deletion runs at once,
on the same server path as the web dashboard. For an account linked to Sign in with Apple, the server also revokes
the app's Apple authorization (Sign in with Apple REST API, token revocation) before removing the account:
- staff account (the demo account is an administrator): the account is removed immediately, in every restaurant;
- owner: the restaurant closes immediately and its subscription is cancelled, then the account is removed (it
  stays active only if the owner still runs other restaurants); the restaurant's data is erased after 30 days.
The app then signs out. Please do not delete the demo account if you need it for later steps.

**Language.** The interface is in French only: the product is sold in French-speaking countries.

**Camera.** Used only to photograph dishes. Photos can also be picked from the library with the system picker.

**Content.** Everything the app publishes is the restaurant's own menu (dish photos, names, prices, descriptions),
created by its own team. It is visible to that team in the app and to the restaurant's customers on its public menu
(attabl.com). There is no public feed, messaging or content between unrelated users.
