# The Teacher’s Challenge

A mobile-first, 12-question AI quiz for the **AI Unlocked for Teachers** event. The frontend uses React, Vite, TypeScript and Tailwind CSS. GitHub Pages hosts the static app; Supabase stores results and checks answers on the server.

## What is included

- 30-question bank; each participant receives a fresh random set of 12 questions and randomized answer choices.
- Three stages of four questions, a 15-second timer per question, 100 XP per correct answer, streaks, score summary and rankings.
- Participant registration by name and WhatsApp number, without participant accounts.
- Supabase email/password admin sign-in, participant dashboard, CSV export and a QR code for the public app URL.
- Row level security policies and Edge Function backed scoring. The public frontend never receives the answer key. The database checks each 15-second deadline.
- GitHub Actions workflow for publishing to GitHub Pages.

The app has a local preview mode when Supabase settings are absent. Preview scores stay in that browser and are not sent to the dashboard.

## 1. Create Supabase project

1. Create a Supabase project.
2. In **SQL Editor**, run `supabase/migrations/202612030001_initial_schema.sql`, then run `supabase/seed.sql`.
3. In **Authentication → Users**, create an administrator account with a strong password. Do not use the sample password from the earlier conversation.
4. Copy the account’s user ID. In SQL Editor, run `insert into public.admin_users(user_id) values ('YOUR-AUTH-USER-UUID');` with that ID.
5. Deploy the Edge Function from the repository root with the Supabase CLI:

   ```sh
   supabase link --project-ref YOUR_PROJECT_REF
   supabase functions deploy quiz-api --no-verify-jwt
   ```

   The function uses Supabase’s `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` runtime secrets. Never put the service role key in this repository or in a `VITE_` variable. The public function accepts only start/answer requests, limits each attempt to its 12 ordered questions, and relies on database-side timing and scoring.

## 2. Run locally

```sh
npm install
cp .env.example .env.local
```

Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in `.env.local` from Supabase **Project Settings → API**. The anon/publishable key is intended for browser use; RLS protects the database. Then run:

```sh
npm run dev
```

Without those values, the home screen launches a non-persistent preview game. The admin sign-in and central results require Supabase.

## 3. Publish with GitHub Pages

1. Create a GitHub repository and push this project to its `main` branch.
2. In **Settings → Secrets and variables → Actions → Variables**, add:
   - `VITE_SUPABASE_URL`
   - `VITE_SUPABASE_ANON_KEY`
3. In **Settings → Pages**, set the source to **GitHub Actions**.
4. Push to `main` or run the **Deploy to GitHub Pages** workflow. The workflow builds and publishes the site; the URL appears in the Pages settings after GitHub reports a successful deployment.

The workflow sets the Vite base path to the repository name, which supports normal project Pages URLs. For a custom domain or a `username.github.io` root repository, adjust `vite.config.ts` base path as needed.

## Data and access

- Public users can invoke the quiz Edge Function and read only the public question catalog. Direct reads of phone numbers, attempts and private answer records are restricted to signed-in event admins by RLS.
- The service role key exists only in Supabase’s function environment. Do not commit `.env.local` or any service key.
- Participant phone numbers are personal data. Keep access to the dashboard limited to event admins and follow your event’s retention policy.
- Admin accounts must be explicitly added to `public.admin_users`; a Supabase account alone does not grant dashboard access.

## Manage questions

In the admin dashboard, add questions and activate or deactivate existing ones. To change the wording or answer options of an existing question, use the Supabase SQL editor. Each question needs four options and a `correct_index` from `0` to `3`. Keep at least 12 questions active. Never expose `public.questions` answer columns through a public API or view.

## Checks

Run `npm run build` to type-check and create the production bundle. Deployment is not performed from this workspace; it requires a GitHub repository and Supabase project configured as above.
