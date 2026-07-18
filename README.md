# LenDen

B2B commerce platform for vendors and buyers — chat, catalog, orders, invoices, payments, and inventory.

## Repository layout

| Path | Description |
|------|-------------|
| `lenden_mobile/` | Flutter mobile app (vendors & buyers) |
| `lenden-admin/` | Next.js admin panel |
| `database/` | Postgres schema, RLS, migrations |
| `supabase/` | Edge Functions & Supabase config |

## Prerequisites

- Flutter (stable) + Android/iOS toolchains
- Node.js 20+ (admin)
- Supabase project (URL + keys)

## Mobile app

```bash
cd lenden_mobile
flutter pub get
flutter run
```

Configure Supabase / Firebase in the app config and platform files as needed for your environment.

## Admin panel

```bash
cd lenden-admin
cp env.example.txt .env.local   # fill in values
npm install
npm run dev
```

## Database & Edge Functions

- SQL under `database/` (apply via Supabase SQL editor or migrations).
- Edge Functions under `supabase/functions/` (deploy with Supabase CLI / dashboard).

## Security

- Never commit `.env`, `.env.local`, or private keys.
- Client Firebase files (e.g. `google-services.json`) may be present for builds; keep server secrets only in Supabase Edge secrets / CI.

## License

Private — all rights reserved.
