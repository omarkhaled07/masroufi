# Masroufi — known gaps

Recorded as of the first shared-budget build.

## Several budgets (added Dec 16)

- An account can hold several budgets. Each one is its own household document
  tree, so it has its own members, categories, salary, expenses, sub-items and
  period start day. Nothing is shared between them.
- The open budget is per device: two phones on one account can look at different
  budgets. The set of budgets is the same on both.
- A new budget starts empty with the six default categories, which are written to
  the household so the second phone sees them.
- Deleting a budget removes this account from it. Its data stays on the phone
  only until it is removed, and anyone else still in that budget keeps it. The
  rules do not allow deleting a household document, so the document stays in
  Firestore with an empty member list.
- The widget shows the budget that is open in the app, with the budget's name on
  its period line.
- The single-budget file from the older builds is kept as-is and adopted by the
  household it belongs to on the first attach, so upgrading loses nothing.

## Budget periods (added Dec 15)

- A period starts on a day he picks in Settings (1..28; 29-31 are clamped to 28
  so February always has the day). 1 is the calendar month, which is the
  default and what every older build did.
- The period key is the "YYYY-MM" of the month the period starts in, so a
  period starting 25 Dec 2025 is "2025-12" and covers 25 Dec to 24 Jan. Carry,
  salary, categories and items all key off that same period.
- Changing the start day re-buckets every expense by its own date, and moves
  each period's salary and item splits to the period that month now starts in.
  The same moves are applied in the household, so both phones count the same
  days. Nothing is deleted; two old buckets landing on one new key merge.
- The start day lives on the household document, so both phones follow it. A
  phone that is offline when it changes adopts it and re-pulls on reconnect.
- Expenses are de-duplicated by id across every period, so a move in flight
  cannot make one expense appear twice.

- A household cannot be deleted, and a member cannot be removed. The security
  rules allow `delete: false` on the household document, and the only membership
  change allowed is a user adding themselves. Fine for a household of two; a gap
  for anything else.
- Two people renaming the same category at the same instant resolves as the later
  write winning. Expenses never collide: each is its own document.
- The home-screen widget renders a snapshot the app writes. It refreshes when the
  app is running and receives a change; with the app fully killed it updates on
  next open or a periodic system refresh, which the OS may delay.
- Nothing has been run on a phone or emulator yet. No device is attached to the
  build machine and there is no KVM, so the signed-in quick-add path is verified
  only by the server-side rules test and by the app compiling.
- The widget itself has never rendered on a launcher.
- Android lint is disabled for release builds: the lint task crashes on the
  Firebase plugins with this toolchain. `flutter analyze` still covers Dart.
