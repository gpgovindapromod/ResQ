# ResQ Backend Service

Cloud PostgreSQL database (Supabase Free Tier) & planned API endpoints for the ResQ disaster relief app.

## 1. Initial Setup: Free Email OTP Auth + Profiles

1. Create a free project in [Supabase](https://supabase.com/) (no credit card required).
2. Open **SQL Editor** and run `backend/supabase/01_profiles_auth.sql` to create/migrate:
   - `public.profiles` (`full_name`, `email`, `phone`, `area`, `emergency_contact`, `blood_group`, `role`, `email_verified`)
   - `handle_new_user()` trigger syncing registration metadata & email OTP confirmation status
   - Row Level Security (`auth.uid() = id`) policies
3. Enable **100% Free Email OTP** in Supabase Dashboard:
   - Go to **Authentication -> Providers -> Email** and keep **Confirm email** turned **ON**.
   - Go to **Authentication -> Email Templates -> Confirm signup** and ensure the email body includes the 6-digit token `{{ .Token }}`:
     ```html
     <h2>Verify your ResQ account</h2>
     <p>Enter this 6-digit OTP code in the ResQ app: <strong>{{ .Token }}</strong></p>
     ```
   - Supabase's built-in email delivery is completely free for college/development testing (~2–4 emails/hr). If your team tests higher volumes for free, you can optionally connect a free **Gmail App Password SMTP** or **Resend Free Tier (3,000 emails/month)** under **Project Settings -> Authentication -> SMTP Settings**.
4. Copy **Project URL** and **Publishable / Anon Key** (`Project Settings -> API`) and run the Flutter app:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Without `--dart-define`, ResQ continues working seamlessly in offline/local guest mode.

## 2. Planned Next Tables (`mobile/lib/core/models/app_models.dart`)

- `FloodRiskInfo` (`risk_zones` / flood risk inference)
- `ShelterInfo` (`shelters` with occupancy & GPS coordinates)
- `IncidentItem` (`incidents` + Supabase Storage geo-tagged photo bucket)
- `AlertNotice` (`alerts` broadcast feed)
