# All At Home — Astro app

Marketplace starter for customers and independent service providers, built with Astro and designed to remain editable in Stacki.

## Run locally

```sh
npm install
cp .env.example .env
# Add the Supabase publishable key to .env
npx astro dev --background
```

Astro is configured as a static app for now. `PUBLIC_SUPABASE_URL` and `PUBLIC_SUPABASE_PUBLISHABLE_KEY` enable email/password Auth in the browser. Google OAuth is implemented in the UI but remains disabled until the provider and its redirect URLs are configured in Supabase.

Never use a Supabase service-role key in `PUBLIC_` variables, browser code, or a committed `.env` file.

## What is implemented

- Branded marketplace entry point and service-category exploration.
- Customer/provider account selection, Supabase email/password sign-up and sign-in, email recovery, and sign-out.
- Google OAuth callback and UI flow; its button stays disabled until the Supabase Google provider is enabled.
- Local development demo access for previewing the customer and provider panels without Supabase.
- Customer/provider profiles stored in `public.profiles`; Auth metadata is used only for onboarding display state.
- Provider application submission to `public.provider_applications`, private identity-document upload, and the existing email/HubSpot webhook.
- Customer profile sync to HubSpot through the authenticated `resend-supabase-webhook-v2` Edge Function.
- Local demo hiring flow: create a sample service request from the catalog, then accept/reject it from the demo provider account.
- Separate customer and provider workspace shells.
- Responsive layout and design tokens derived from the published All At Home site.
- Published All At Home logo and service imagery in `public/assets/`.

## Integration boundary

When running locally in development, the login page exposes two demo-only accounts even if Supabase is configured:

| Role | Email | Password |
| --- | --- | --- |
| Customer | `cliente@allathome.test` | `demo1234` |
| Provider (Lucía) | `profesional@allathome.test` | `demo1234` |
| Provider (Mateo) | `mateo@allathome.test` | `demo1234` |

The demo session, two fictional provider profiles, sample projects, and demo service requests live in `sessionStorage`/local development modules. They do not write to Supabase or HubSpot, trigger Resend, or save passwords, and are excluded from production builds. Use them for UI review only, not security or backend tests.

The current Supabase schema and integration were inspected. Email/password auth uses the existing All At Home Supabase project. The app now writes profiles and prestador applications; it does **not** yet publish approved provider profiles, create bookings, or process payments.

The project has `public.profiles` for customer/provider accounts and continues to use `public.provider_applications` for prestador applications. Provider inserts now go to `resend-supabase-webhook-v2` through a Vault-backed trigger, and customer profile sync uses that Edge Function with the user's Auth session. The old `resend-supabase-webhook` endpoint is retired. No service-request/booking table exists yet.

The signed-in catalog is `/app/explorar/`. It reads only `public.provider_listings`, a safe public-field projection populated when an application is approved. In local development, if there are no approved listings, it shows two clearly labeled fictional provider examples with sample projects; they are not inserted in Supabase and are excluded from production builds. The 20 current applications are all still pending, so real applicants are not exposed. Approve providers only after the normal review/consent process; the database trigger will publish their allowed fields.

The legacy provider table and private document bucket still allow anonymous inserts/uploads for the published Webstudio flow; authenticated app writes are also scoped to the current user. A security follow-up remains: the old service-role credential was exposed in a read-only trigger inspection, so rotate the project's service-role/API key in Supabase and confirm other integrations are updated. The active trigger no longer embeds it. Never copy a service-role key into this repo or the browser.

Google is currently disabled in Supabase Auth. The app's OAuth button uses `/auth/callback/`, but the Google provider must be enabled in the Supabase dashboard with a Google OAuth client ID/secret and the callback/redirect URLs allow-listed before sign-in can succeed. Set `PUBLIC_SUPABASE_GOOGLE_ENABLED=true` after that setup.

`user_metadata` is used only for onboarding display state; marketplace authorization is enforced by RLS and `profiles`. Google remains disabled in the Supabase project until OAuth credentials are configured.

## Stacki

Open this folder as an existing Astro project in Stacki. Pages live in `src/pages`, reusable visual elements in `src/components`, layout in `src/layouts`, and editable design tokens in `src/styles/global.css`. Astro scripts handle small interactions; Stacki can edit the surrounding `.astro` markup and stylesheet.

## Brand assets

The local logo and service photos were downloaded from the public All At Home site, whose page metadata identifies the same Webstudio project. The private Designer link returned `403` from this environment, so unpublished or library-only assets have not been accessed.

## Commands

```sh
npm run build
npm run preview
```
