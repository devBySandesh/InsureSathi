# InsureSathi

InsureSathi is an Android prototype for LIC advisors. The planned workflow lets an advisor enter a policy, save it as a draft, review and approve it, and see when its next premium is due.

The Flutter app uses Supabase Auth for sign-in and sign-up. Open **Active** to view approved policies and **Drafts** to create, save, and reopen policy drafts.

## Run on Android

- Use Flutter **3.50.1**, which includes Dart **3.14.0**.
- Set up Android Studio and the Android SDK, including Android SDK Platform 36. Follow the [Flutter Android setup guide](https://docs.flutter.dev/platform-integration/android/setup).
- Start an Android emulator or connect a phone with USB debugging enabled and authorize your computer. The development phone is a Motorola Edge 60 Fusion (Android API 37).

From the repository root, check the Android toolchain, fetch dependencies, and find your device:

```bash
flutter doctor -v
flutter pub get
flutter devices
```

Replace `DEVICE_ID` with the Android device ID from `flutter devices`:

```bash
flutter run -d DEVICE_ID
```

On the phone, enter the credentials for a confirmed Supabase test user and tap **Sign In**. The app opens on **Upcoming Dues**. Run `flutter analyze` from the repository root to check the Dart code.

### Policies database

For a new database, run [the portfolio schema](database/schema.sql) and [the shared insurers migration](database/migrations/002_manage_shared_insurers.sql) in Supabase. Run [the policy drafts migration](database/migrations/003_save_policy_drafts.sql) after those are in place.

Apply the policy nominees migration after the policy drafts migration. Approved policies require at least one complete nominee. Nominee shares are split equally, with any remaining hundredths of a percent assigned in form order. [Policy nominees migration](database/migrations/005_save_policy_nominees.sql)

After the policy drafts migration, apply the migration that grants advisors read access to their approved policies. [Active policies migration](database/migrations/006_read_active_policies.sql)

Apply the policy form migration after the nominees and Active migrations. **Save Draft** requires a policy number and stores unfinished form entries. **Save Policy** validates the completed form and moves the policy to **Active**. [Policy form migration](database/migrations/007_save_and_approve_policies.sql)

Insurers and plans are shared. Each advisor sees policies and policyholders assigned to their Supabase user ID through `advisor_id`. To use existing demo records, assign the intended account to the fictional policyholders and their policies in the same transaction.

### Email confirmation

In the Supabase dashboard, add `dev.insuresathi.app://auth-callback` under **Authentication → URL Configuration → Redirect URLs**. The **Confirm signup** email should link to `{{ .ConfirmationURL }}` so Supabase includes the app redirect.

Install the updated Android app, sign up, then open the new confirmation email on the same device. After Supabase confirms the address, the link opens InsureSathi and takes the user to the portfolio.

## Planned advisor workflow

1. Sign in with a trial account. Supabase Auth and PostgreSQL row-level security will restrict each advisor to their own records.
2. Enter a policyholder, policy number, premium amount in INR, and next premium due date. Save and reopen a draft even when some fields are blank.
3. Review the draft and approve it once all required fields are complete. Existing policyholders can be linked to multiple policies.
4. View approved policies in **Active**. **Upcoming Dues** will show active policies due from today through 14 calendar days ahead, inclusive, in India Standard Time.

Use fictional records in development, demos, and the advisor trial. Share trial credentials privately and keep passwords and privileged keys out of Git.

## Project layout

| Path | Contents |
| --- | --- |
| [`lib/main.dart`](lib/main.dart) | App entry point, theme, Supabase account screens, and portfolio tabs |
| [`assets/icons/`](assets/icons/) | Editable SVG and PNG icon artwork |
| [`android/`](android/) | Android app configuration and launcher resources |
| [`pubspec.yaml`](pubspec.yaml) | Dart SDK constraint, dependencies, and asset declarations |
