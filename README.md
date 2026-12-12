# SchoolHub 2.0

School management app (Administrator, Deputy head, Registrar, Teacher, Parent) built with Flutter
for Android, Windows and web, backed by **Supabase** (Postgres + Auth + Edge Functions).
The design and screen layout are unchanged from v1.5; the demo/local-only parts are gone.

What is real now:

- **Hosted accounts.** Supabase Auth with email + password. Admins create teacher, parent and staff logins;
  new people sign in with a temporary password and must choose their own on first sign-in.
  Password reset is by emailed code, for every role.
- **Many schools, many users.** Every record belongs to a school. What each role can see or change is enforced
  by the database (Row Level Security), not by the app: teachers only reach their own class, parents only their own children.
- **Live shared data.** Everyone works on the same records; devices refresh every ~90 seconds and when the app is reopened.
- **Server-side notifications and audit.** Announcement, absence and results notifications are created by database triggers.
  A tamper-resistant `audit_events` table records changes to learners, marks, staff, grading and terms.
- **Private photos** are stored in a private table, only readable when the guardian consented, and loaded on demand.
- No sample data, no demo logins, no local password hashes.

## 1. Create the Supabase project

1. Create a project at supabase.com.
2. **SQL editor** > paste and run `backend/supabase/schema.sql` (once).
3. **Authentication > Providers > Email**: keep *Confirm email* **on** (so nobody can claim someone else's address).
   Set a minimum password length of 8.
4. **Authentication > Emails > Reset password**: edit the template so it shows the code, for example
   `Your SchoolHub reset code is {{ .Token }}`. The app asks the person to type this code.
5. Deploy the user-management function (needs the [Supabase CLI](https://supabase.com/docs/guides/cli)):
   ```bash
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   supabase functions deploy admin-users
   ```
   The service key stays on the server; it is never in the app.
6. For real email delivery at volume, configure custom SMTP (Authentication > SMTP). The built-in sender is rate-limited.

## 2. Run the app

```bash
flutter create . --platforms=android,web,windows   # once, creates the runner folders
flutter pub get
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

Use the **anon (public) key** only. Build releases with the same `--dart-define` flags
(`flutter build apk --release --dart-define=...`, `flutter build web ...`).
iOS additionally needs camera / photo-library descriptions in `Info.plist`.

## 3. First use

Open the app > **Register your school**, confirm the email, sign in. You are the administrator.
Then add teachers (Teachers), learners and parents (Students), and staff (Staff roles). Each new login shows a
temporary password once; hand it over, and the person chooses their own on first sign-in.

## Roles

| Role | Can do |
|------|--------|
| Administrator | Everything, incl. staff logins, school name, deleting the school |
| Deputy head | Everything academic, teachers, marks, grading, terms, promotion, logs |
| Registrar | Register/edit learners and parent logins, announcements, calendar, exports |
| Teacher | Own class: attendance and marks; announcements |
| Parent | Own children: results, attendance, announcements, ID card |

## Tests

```bash
flutter analyze
flutter test        # business rules run against an in-memory fake server (test/fake_backend.dart)
```

The SQL security rules were exercised against PostgreSQL 16 with several simulated users across two schools
(cross-school isolation, teacher class scope, parent links, forbidden writes, spoofed log entries, promotion + undo).

## Known limits

- Refresh is polling-based (no realtime push yet). Phone push notifications are not included.
- Only the last 400 days of attendance are loaded.
- Anyone can register a *new* school; add an invite step if you want to restrict that.
- Grading boundaries are editable starting points, not an official standard.
- The privacy notice is a template, not legal advice.
- Backups are Supabase's (enable daily backups / PITR on a paid plan for production). The app's JSON export is a convenience copy, not a restore format.
