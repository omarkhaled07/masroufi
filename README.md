# Masroufi (مصروفي)

A small household budget app for Android. The interface is fully translated into
Arabic and English, with a switch in Settings: Arabic, English, or follow the
phone. Built for one household that runs its money on a "دفتر" ledger:
categories with a monthly amount, what is actually spent, what is left, and what
carries into the next period.

This is Omar Khaled's own code. See `LICENSE`.

## What it does

- **Several budgets on one account**, kept fully separate. Each budget has its
  own categories and amounts, salary, carry-over, sub-items, expenses and its own
  period start day. A switcher in the app bar moves between them.
- **Shared per budget.** A budget is shared by its code: whoever has the code can
  join that budget. The home budget can be shared with a partner while a personal
  budget stays private, and membership can be changed later by joining or leaving.
- **Budget periods** can start on any day 1-28, so a month can run 25 December to
  24 January. The screen shows the real dates of the period.
- **Categories and sub-items.** A category can be split into named lines
  ("internet 200", "electricity 150"); each line keeps its own history.
- **Carry-over** is computed per category from the previous period and is never
  stored, so a base amount is never rewritten.
- **Expenses** carry a date, a note, who added them, and optionally the sub-item
  they belong to.
- **Offline tolerant.** The phone holds the budget locally and syncs to Firestore
  when it can. Two phones on one account see the same budgets.
- **Home-screen widget** showing the open budget's remaining per category.

## Firebase

- Project: `masroufi-home-budget`
- Firestore (default database, `eur3`) plus Email/Password authentication.
- Android app id `com.omarkhaled.masroufi`.
- Security rules live in `firebase/firestore.rules`: every read and write requires
  a signed-in account that is a member of that budget. Nobody can read another
  household, and nobody can add anyone else to one.
- The client config in `lib/firebase_config.dart` is the public Firebase web
  client config (apiKey, appId, projectId). That key is an identifier, not a
  secret; access is decided by the security rules above. No service-account
  credentials, admin keys or signing material are in this repository.

## Building

Flutter 3.50.3 (stable), Dart 3.

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64 --no-tree-shake-icons
```

The release build reads signing material from `android/key.properties`, which is
not in this repository. Without it the build falls back to debug signing.

```bash
flutter test        # 38 tests
flutter analyze
```

There is a browser preview harness for looking at screens without a device:

```bash
flutter build web --release -t lib/preview.dart
# then open build/web with ?style=ledger&lang=ar&screen=month
```

## Layout

- `lib/model.dart` — the budget document, periods, carry-over, the numbers.
- `lib/store.dart` — local state and the JSON file, several budgets at a time.
- `lib/sync.dart` — Firestore: pull, live listeners, pushes per budget.
- `lib/main.dart` — screens.
- `lib/design.dart` — the ledger look (cream paper, terracotta, hairline rules).
- `NOTES.md` — known gaps.
