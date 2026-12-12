# Lost&Found NDHU

An English and Traditional Chinese campus lost and found app for National Dong Hwa University. It combines an interactive OpenStreetMap campus map with NDHU building locations and a shared item feed.

## Features

- Browse, search, and filter lost and found reports by category or campus location.
- Explore report pins on a zoomable, pannable campus map.
- Select a campus place or click the map to report where an item was lost or found.
- Upload up to three photos per report; images are resized and compressed in the browser.
- Take a photo on mobile or choose one from the device, preview and reorder images, and confirm public-photo safety before publishing.
- View active NDHU Recovery Points on the campus map and suggest one in a private handover chat.
- Switch the interface between English and Traditional Chinese.
- Sign up and sign in with email, edit and archive your reports, and complete returns only after both participants confirm.
- See likely opposite-status matches and send a private return request to a report owner.
- Review and accept or decline return requests for your own reports.
- Verify return claims privately, agree a Recovery Point and meeting time, and confirm a return with both participants.
- Renew aging reports, see in-app reminders after 30 days, and restore or close archived listings.
- Filter the campus map and report feed by NDHU campus zone and individual dormitory.
- Keep precise report coordinates private; public map pins are rounded to roughly 100 m.
- Use a browser-local preview without Supabase credentials.
- Switch between Discover, Campus map, My items, Messages, and Profile with responsive desktop and mobile navigation.
- Show clearly labeled demo photos for sample reports; real reports display the photos uploaded by their authors.
- Open a private, realtime handover chat only after the owner accepts a return request, with unread indicators.
- Submit listing flags and give assigned NDHU moderators tools to review reports and manage recovery points.

## Local development

Requires Node.js 22 or newer. Run npm ci, copy .env.example to .env.local, then run npm run dev.

Without Supabase credentials, the app runs in Preview mode. New preview reports (including compressed photos) are saved in the current browser only.

## Connect Supabase

1. Create a Supabase project (the app cannot register or sign in until this exists).
2. In its SQL Editor, run [the initial schema migration](supabase/migrations/202612070001_initial_schema.sql).
3. Run the additive [v3 pilot migration](supabase/migrations/202612070002_v3_pilot_features.sql) after the initial schema.
4. Run the additive [v5 return workflow migration](supabase/migrations/202612100001_v5_return_workflow.sql).
5. Run the additive [v6 notifications and moderation migration](supabase/migrations/202612110001_v6_notifications_moderation.sql).
6. Enable email sign-in in Authentication. Set the site URL and add redirect URLs for local development plus `https://kholopovruslan-cloud.github.io/LostFound-NDHU/**`; confirmation emails return to the app path.
7. Copy the project URL and anon/public key into .env.local as VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.
8. Restart the dev server. User accounts, shared reports, image storage, return requests, realtime in-app notifications, and moderator tools will then use Supabase.

To assign a moderator, create the user's account, then add their auth user UUID to `public.app_admins` in the Supabase SQL Editor. The app does not let users grant themselves moderator access.

The anon key is intended for browser use; access is restricted by the included database and storage policies. Never put a Supabase service-role key in the frontend or GitHub repository.

## Deploy to GitHub Pages

The included GitHub Actions workflow builds and deploys on pushes to master. In repository settings, enable Pages with GitHub Actions as the build and deployment source. Add these repository Actions secrets for the shared app: VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.

If those secrets are absent, the deployed site builds in Preview mode. Demo sign-in accepts any email and an eight-character password; it stores only the email in this browser and sends no email. Reports are browser-local, and six sample reports remain visible.

Shared claims, two-party handover, archived listings, chat, match and return notifications, moderator queues, Recovery Point editing, shared accounts, and image storage require all Supabase migrations and repository secrets. In Preview mode, report aging and archive controls remain local to the browser; cross-user claim and return workflows are unavailable. A local demo account is not a real authenticated user and cannot receive claims. Report photos are public; uploaders must confirm they have removed visible personal information. Demo photos are illustrative examples, not photos of actual NDHU reports.

## Map and data notes

Map tiles are provided by OpenStreetMap and include its required attribution. NDHU location labels follow the University's [official campus maps](https://www.ndhu.edu.tw/p/405-1000-47512,c18204.php?Lang=en). The Library coordinate is based on its OpenStreetMap feature; other campus place pins are approximate reference points and should be field-checked before a university pilot. The app does not copy or rehost the University's map artwork.

## Demo photo credits

Sample listings use locally bundled illustrative photos from Pexels. Pexels states that its photos are free to use under the [Pexels License](https://www.pexels.com/license/); creator attribution is included here as a courtesy. These photos are examples and do not depict actual NDHU reports.

- Backpack — Matheus Bertelli, [Pexels](https://www.pexels.com/photo/blue-and-brown-backpack-on-the-ground-2905238/)
- Bottle — Felix Mittermeier, [Pexels](https://www.pexels.com/photo/silver-bottle-on-gray-surface-2832062/)
- Blank card — Iwaria, [Pexels](https://www.pexels.com/photo/person-holding-a-white-card-8656829/)
- Keys — Pexels, [photo page](https://www.pexels.com/photo/a-close-up-shot-of-silver-keys-12496893/)
- Earbuds — Pexels, [photo page](https://www.pexels.com/photo/wireless-earphones-3585797/)
- Umbrella — Mustafa Kocatürk, [Pexels](https://www.pexels.com/photo/a-transparent-umbrella-on-a-rainy-day-14159405/)

