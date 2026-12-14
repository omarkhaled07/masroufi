# Masroufi — known gaps

Recorded as of the first shared-budget build.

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
