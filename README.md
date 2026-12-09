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

Start with a Supabase database that already has the portfolio tables. Apply the shared insurers migration, then the policy drafts migration. [Portfolio schema reference](database/schema.sql) · [Shared insurers](database/migrations/002_manage_shared_insurers.sql) · [Policy drafts](database/migrations/003_save_policy_drafts.sql)

Apply the policy nominees migration after the policy drafts migration. Approved policies require at least one complete nominee. Nominee shares are split equally, with any remaining hundredths of a percent assigned in form order. [Policy nominees migration](database/migrations/005_save_policy_nominees.sql)

After the policy drafts migration, apply the migration that grants advisors read access to their approved policies. [Active policies migration](database/migrations/006_read_active_policies.sql)

Apply the policy form migration after the nominees and Active migrations. **Save Draft** requires a policy number and stores unfinished form entries. **Save Policy** validates the completed form and moves the policy to **Active**. [Policy form migration](database/migrations/007_save_and_approve_policies.sql)

After migrations 001 and 007, apply the policy agent migration. New drafts and policies get their `agent_id` from the agent profile linked to the signed-in account. [Policy agent migration](database/migrations/008_default_policy_agent_id.sql)

After migration 008, apply the policyholder agent migration so policyholders created during approval get the same signed-in agent ID. [Policyholder agent migration](database/migrations/009_default_policyholder_agent_id.sql)

Apply migration 010 to allow advisors to read approved policy details. Then apply migration 011 before installing the updated Android app. Advisors with older app builds can still save drafts. Open a draft with riders in the updated app to review and approve it. [Approved detail reads](database/migrations/010_read_approved_policy_nominees.sql) · [Riders and reusable policyholders](database/migrations/011_policy_riders_and_policyholders.sql)

Apply migration 012 after 011. New schedules use the coverage start month. Existing policies and drafts use their saved due date as the schedule's starting point. [Recurring premium migration](database/migrations/012_recurring_premium_due.sql)

Apply migration 013 after 012 to enable **Delete draft**. It permanently removes the selected draft and its detail rows and reserves the draft ID to block late saves. [Draft deletion migration](database/migrations/013_delete_policy_drafts.sql)

Apply migration 014 to enable **Archive policy** in the policy details menu. To restore a policy, open it from **Archived** and select **Restore policy**. [Policy archive migration](database/migrations/014_archive_policies.sql)

Apply migration 015 after 014 and before distributing the updated Android app. Existing approved and archived policies start tracking at their first eligible installment on or after the migration date in India Standard Time. Newly approved policies start on or after their approval date. The migration contains the payment log and both RPCs used by **Upcoming Dues**. Verify the API schema reload in the test database before release.  

Earlier database files are Git-ignored in this checkout. Deliver the same migration file used in staging with the database release and verify its SHA-256 before applying it.

Insurers and plans are shared. Each advisor sees policies and policyholders assigned to their Supabase user ID through `advisor_id`. To use existing demo records, assign the intended account to the fictional policyholders and their policies in the same transaction.

### Advisor profiles and photos

1. Run the profile migration in **Supabase → SQL Editor** for the project the app uses. It adds `public.agents.avatar_path`, repairs the Auth-to-agent sync, and backfills name and phone from Auth metadata where present. Existing linked agent IDs are retained. Accounts without a linked row receive a new agent, so check existing `auth_user_id` links for advisors with established policy records. [Profile migration](database/migrations/016_agent_profiles.sql)
2. In **Storage → Buckets**, verify that `insuresathi-profile-avatars` is private, allows `image/jpeg`, and has a 1 MiB file size limit. The migration creates the bucket and lets authenticated users read, upload, and delete photos under their own Auth user ID. [Supabase Storage access control](https://supabase.com/docs/guides/storage/security/access-control)
3. Rebuild the Android app. Open **My Profile**, edit the name or contact phone, then select **Add photo** and confirm the crop. **Save changes** persists the details and the photo. Reopen the profile or drawer to check the saved photo.

To verify the saved database values, replace `AUTH_USER_UUID` with the advisor’s ID from **Authentication → Users** and run this query in SQL Editor.

```sql
select full_name, phone, avatar_path
from public.agents
where auth_user_id = 'AUTH_USER_UUID';
```

### Email confirmation

In the Supabase dashboard, add `dev.insuresathi.app://auth-callback` under **Authentication → URL Configuration → Redirect URLs**. The **Confirm signup** email should link to `{{ .ConfirmationURL }}` so Supabase includes the app redirect.

Install the updated Android app, sign up, then open the new confirmation email on the same device. After Supabase confirms the address, the link opens InsureSathi and takes the user to the portfolio.

## Planned advisor workflow

1. Sign in with a trial account. Supabase Auth and PostgreSQL row-level security will restrict each advisor to their own records.
2. Enter the policy number and choose **Add Policyholder** to find someone assigned to your agent ID. **Add New** creates a reusable policyholder immediately. Under **Riders**, enter each rider's name and installment premium in INR. Rider coverage starts on the policy coverage start date.
3. Save and reopen an unfinished draft, or delete it from **Drafts**. Review and approve a complete policy. One policyholder can be linked to multiple policies.
4. View approved policies in **Active**. **Upcoming Dues** shows the oldest unpaid installment for each eligible policy. Use the 7- or 15-day filter to see today's and upcoming installments in India Standard Time. Overdue installments stay at the top in both views. A due date ends at midnight IST after the scheduled day.
5. Tap a due or its info button to open Policy Details. Swipe left or right to confirm **Mark as paid** after receiving the payment. On a focused row, use Shift+Left or Shift+Right, or choose **Mark as paid** from the screen reader’s actions. The installment disappears, and its successor appears if it meets the selected filter.

Use fictional records in development, demos, and the advisor trial. Share trial credentials privately and keep passwords and privileged keys out of Git.

## Project layout

| Path | Contents |
| --- | --- |
| [`lib/main.dart`](lib/main.dart) | App entry point, theme, Supabase account screens, and portfolio tabs |
| [`assets/icons/`] | Editable SVG and PNG icon artwork |
| [`android/`] | Android app configuration and launcher resources |
| [`pubspec.yaml`](pubspec.yaml) | Dart SDK constraint, dependencies, and asset declarations |
