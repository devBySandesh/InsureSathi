# InsureSathi

InsureSathi is an Android prototype for LIC advisors. The planned workflow lets an advisor enter a policy, save it as a draft, review and approve it, and see when its next premium is due.

The current Flutter app uses Supabase Auth for email sign-in and sign-up and has a portfolio with **Upcoming Dues**, **Active**, and **Drafts** tabs. Each tab shows its empty state.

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

On the phone, enter the credentials for a confirmed Supabase test user and tap **Sign In**. The app opens on **Upcoming Dues**. Switch to **Active** and **Drafts** to check that each tab shows its own title and empty state. Run `flutter analyze` from the repository root to check the Dart code.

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
