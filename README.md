# Lost&Found NDHU

An English-language campus lost and found app for National Dong Hwa University. It combines an interactive OpenStreetMap campus map with NDHU building locations and a shared item feed.

## Features

- Browse, search, and filter lost and found reports by category or campus location.
- Explore report pins on a zoomable, pannable campus map.
- Select a campus place or click the map to report where an item was lost or found.
- Upload up to three photos per report; images are resized and compressed in the browser.
- Sign up and sign in with email, edit your reports, and mark items as returned.
- See likely opposite-status matches and send a private return request to a report owner.
- Review and accept or decline return requests for your own reports.
- Keep precise report coordinates private; public map pins are rounded to roughly 100 m.
- Use a browser-local preview without Supabase credentials.
- Switch between Discover, Campus map, My items, Messages, and Profile with responsive desktop and mobile navigation.
- Replace emoji fallbacks with item-specific artwork; real reports display uploaded photos.
- Open a private, realtime handover chat only after the owner accepts a return request, with unread indicators.
- Submit listing flags and give assigned NDHU moderators tools to review reports and manage recovery points.

## Local development

Requires Node.js 22 or newer. Run npm ci, copy .env.example to .env.local, then run npm run dev.

Without Supabase credentials, the app runs in Preview mode. New preview reports (including compressed photos) are saved in the current browser only.

## Connect Supabase

1. Create a Supabase project.
2. In its SQL Editor, run [the initial schema migration](supabase/migrations/202612070001_initial_schema.sql).
3. Run the additive [v3 pilot migration](supabase/migrations/202612070002_v3_pilot_features.sql) after the initial schema.
4. Enable email sign-in in Authentication. Configure the site URL and allowed redirect URLs for local development and the GitHub Pages URL.
5. Copy the project URL and anon/public key into .env.local as VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.
6. Restart the dev server. User accounts, shared reports, image storage, return requests, and accepted-request chats will then use Supabase.

To assign a moderator, create the user's account, then add their auth user UUID to `public.app_admins` in the Supabase SQL Editor. The app does not let users grant themselves moderator access.

The anon key is intended for browser use; access is restricted by the included database and storage policies. Never put a Supabase service-role key in the frontend or GitHub repository.

## Deploy to GitHub Pages

The included GitHub Actions workflow builds and deploys on pushes to master. In repository settings, enable Pages with GitHub Actions as the build and deployment source. Add these repository Actions secrets for the shared app: VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.

If those secrets are absent, the deployed site builds in Preview mode and reports remain browser-local.

Chat, shared accounts, image storage, moderation, and Recovery Point administration require the Supabase migration and repository secrets. The English UI keeps report photos supplied by the person who posts each report; sample items use labeled item artwork.

## Map and data notes

Map tiles are provided by OpenStreetMap and include its required attribution. NDHU location labels follow the University's [official campus maps](https://www.ndhu.edu.tw/p/405-1000-47512,c18204.php?Lang=en). The Library coordinate is based on its OpenStreetMap feature; other campus place pins are approximate reference points and should be field-checked before a university pilot. The app does not copy or rehost the University's map artwork.

