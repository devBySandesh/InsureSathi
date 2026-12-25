<div align="center">
  <img src="assets/icons/app_icon.png" alt="InsureSathi app icon" width="110" />

  # InsureSathi

  **Your insurance portfolio, organised in one calm place.**

  InsureSathi helps insurance advisors and agents manage clients, policies, renewals, and everyday client service from their Android phone.
</div>

---

## Why InsureSathi

Insurance work rarely lives in one place. Policy details are scattered across files, renewals are easy to miss, and clients expect quick answers when they call.

InsureSathi brings the whole day-to-day workflow into one focused app: keep every policy organised, see what is due next, and share a clear policy summary in seconds.

<p align="center">
  <img src="assets/onboarding/client_directory.webp" width="31%" alt="Client directory and active policy overview" />
  <img src="assets/onboarding/upcoming_dues.webp" width="31%" alt="Upcoming premium dues and WhatsApp reminder" />
  <img src="assets/onboarding/policy_summary.webp" width="31%" alt="Policy summary PDF sharing and calling a client" />
</p>

## Everything you need in one app

### A dashboard that starts with what matters

- See **premium collected this month** and how it compares with the previous month.
- Check **premium due this month** and your **active policy count** at a glance.
- Preview the nearest **upcoming dues** and jump into the full list in one tap.
- Pull down to refresh whenever payments or policies change.

### Build and manage your policy portfolio

- Create policies for **Life, Health, and Motor** insurance.
- Save an unfinished entry as a **draft** with just a policy number, then come back and complete it later.
- Edit, reopen, or delete drafts before they are approved.
- Approve a complete policy and move it straight into **Active**.
- **Search** active and archived policies by policyholder name or policy number.
- **Archive** policies you no longer want in your active view and restore them whenever needed.

### Capture every important policy detail

- Add coverage dates, premium amount, payment frequency, and premium due day.
- Store **Life** policy details including basic sum assured, policy term, premium paying term, and maturity date.
- Add multiple **nominees** with relationship, date of birth, and clearly displayed shares.
- Add optional **riders** with each rider's name and installment premium.
- Keep the same **policyholder** linked to multiple policies, or create a new policyholder while filling a form.
- Use Indian currency formatting throughout the app for faster, clearer entry.

### Stay ahead of every renewal

- Open **Upcoming Dues** from the dashboard to see everything due in the next **7 or 15 days**.
- Overdue premiums stay at the top, with a live countdown showing how much time is left.
- See the total installment amount, policyholder name, and policy number in one row.
- **Swipe left or right** to mark an installment as paid, with a confirmation step to prevent mistakes.
- Once a payment is recorded, the next installment appears automatically when it falls inside the selected window.
- Keyboard shortcuts and screen-reader actions make payment updates easier for everyone.
- Tap any due to open the full policy details.

### Share policy summaries and contact clients fast

- Open a policy to see its complete summary: policyholder, coverage, premiums, riders, nominees, and insurer details.
- Tap a policyholder's phone number to **call** or open **WhatsApp** with a ready-to-send premium reminder.
- Open the insurer's website directly from the policy details.
- Generate a clean **policy summary PDF** and share it with a client from the phone's share sheet.

### Import policies in bulk

- Move a whole book of policies into **Drafts** with a CSV import.
- Import up to **500 policies** at a time, with a built-in header template and example row.
- Get row-by-row validation before importing, so incomplete or mismatched entries are easy to fix.
- Duplicate policies already in your portfolio are skipped automatically.
- Open imported drafts to finish any remaining details before approval.

### Keep your insurer and plan catalogue ready

- Add and manage **insurers**, including their website addresses.
- Add **plans** under the right insurer with their plan codes.
- Use the same catalogue across policy forms and CSV imports.
- Insurers or plans that are already in use are protected from accidental removal.

### Make the app yours

- Sign in with email and password or **Continue with Google**.
- Create an account with your name and optional phone number, with email confirmation for new sign-ups.
- Update your **name, contact phone, and profile photo** from **My Profile**.
- Crop a new profile photo to a clean circular image before saving.

## Your workspace stays yours

Each advisor's policies, policyholders, drafts, and profile photo are kept separate under their signed-in account. InsureSathi is designed to keep client information private while making day-to-day portfolio work quicker.

## How it works

1. **Sign in** and complete the short welcome tour.
2. **Add policies** one at a time or import a CSV to create drafts in bulk.
3. **Review and approve** complete policies so they appear in **Active**.
4. **Track dues**, mark payments as paid, and share policy summaries whenever a client needs them.

## Tech stack

- **Flutter + Dart** for the Android app, with a feature-first structure
- **Supabase** for authentication, database and private profile-photo storage
- **CSV import** with row-by-row validation for bulk policy onboarding
- **PDF generation and the Android share sheet** for policy summaries
- **Widget and unit tests** covering auth, policy forms, CSV import, upcoming dues and PDF export

## Architecture

The app is organised by feature under `lib/features/`:

- `auth` — email and Google sign-in, sign-up and email confirmation
- `portfolio` — dashboard, policy drafts, active and archived policies, upcoming dues
- `insurers` — insurer and insurance-plan catalogue
- `profile` — advisor profile and photo management

Each feature talks to Supabase through a repository class, so screens stay focused on UI and workflow state. Policy data follows a draft → active → archived lifecycle: incomplete entries stay as drafts, approved policies become active, and archived policies can be restored.

## Getting started

You need Flutter with Dart SDK `^3.14.0` and a Supabase project with the InsureSathi schema and row-level security policies applied.

```bash
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=<your-supabase-url> \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<your-supabase-publishable-key>
```

The Supabase URL and publishable key are passed at build time with `--dart-define`, so no project credentials live in the source. In Android Studio, add the same two `--dart-define` arguments under **Run > Edit Configurations > Additional run args**.

## Testing

```bash
flutter analyze
flutter test
```

## Future scope

InsureSathi is built to grow with an advisor's practice. Planned directions include:

- **Automated renewal reminders** through scheduled WhatsApp or SMS notifications.
- **A client document vault and claims tracker** for policy papers, claim helplines, and claim status.
- **Team workspaces** for agencies with multiple advisors and support staff.
- **Business insights** such as renewal forecasts, commission tracking, and performance reports.

---

<div align="center">
  <strong>InsureSathi</strong> · Simpler policies. Clearer renewals. Happier clients.
</div>
