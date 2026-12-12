# Go-live checklist

- [ ] `schema.sql` run on the production project; `admin-users` function deployed
- [ ] Email confirmation ON; password minimum 8; reset template contains `{{ .Token }}`
- [ ] Custom SMTP configured; Site URL set
- [ ] Daily backups / point-in-time recovery enabled (paid plan)
- [ ] Only the anon key is in the app build; the service-role key never leaves Supabase
- [ ] Test with two schools and one account of each role: confirm nothing crosses school or class/child boundaries
- [ ] `flutter analyze` and `flutter test` pass on your Flutter version
- [ ] Android release, Windows and web builds smoke-tested
- [ ] Privacy notice reviewed against local data-protection law; data-retention process agreed
