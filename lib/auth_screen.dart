import 'package:flutter/material.dart';

import 'store.dart';
import 'strings.dart';
import 'sync.dart';

/// Sign-in and household setup, in Arabic first like the rest of the app.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.store,
    required this.sync,
    required this.onLinked,
  });

  final Store store;
  final Session sync;
  final VoidCallback onLinked;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _busy = false;
  String? _error;
  String? _household;
  bool _checked = false;
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _signUp = false;

  @override
  void initState() {
    super.initState();
    _lookUp();
  }

  Future<void> _lookUp() async {
    if (!widget.sync.signedIn) {
      setState(() => _checked = true);
      return;
    }
    String? id;
    String? error;
    try {
      id = await widget.sync.findHousehold();
    } catch (e) {
      // A failed lookup must never leave the gate with nothing to draw.
      error = e.toString();
      id = widget.sync.householdId;
    }
    if (id != null) {
      try {
        await widget.sync.attach();
      } catch (e) {
        error = e.toString();
      }
    }
    if (!mounted) return;
    setState(() {
      _household = id;
      _error = error;
      _checked = true;
    });
    if (id != null) widget.onLinked();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);

    if (!_checked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!widget.sync.signedIn) {
      return _shell(
        s,
        title: s.t('signInTitle'),
        children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: s.t('email'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: s.t('password'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    if (_signUp) {
                      await widget.sync.signUp(_email.text.trim(), _password.text);
                    } else {
                      await widget.sync.signIn(_email.text.trim(), _password.text);
                    }
                    await _lookUp();
                    if (_household != null) widget.onLinked();
                  }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_signUp ? s.t('createAccount') : s.t('signIn')),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _signUp = !_signUp),
            child: Text(_signUp ? s.t('haveAccount') : s.t('needAccount')),
          ),
        ],
      );
    }

    if (_household == null) {
      return _shell(
        s,
        title: s.t('householdTitle'),
        children: [
          Text(s.t('householdBody')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    final id = await widget.sync.createHousehold();
                    await widget.sync.attach();
                    if (!mounted) return;
                    setState(() => _household = id);
                    widget.onLinked();
                  }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(s.t('createHousehold')),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            decoration: InputDecoration(
              labelText: s.t('joinCode'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await widget.sync.joinHousehold(_code.text);
                    await widget.sync.attach();
                    if (!mounted) return;
                    setState(() => _household = widget.sync.householdId);
                    widget.onLinked();
                  }),
            child: Text(s.t('join')),
          ),
        ],
      );
    }

    // The parent swaps this screen for the budget as soon as it hears the
    // household is ready. Until that frame arrives, show something real
    // rather than an empty container, which is what read as a black screen.
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(s.t('householdReady')),
          ],
        ),
      ),
    );
  }

  Widget _shell(S s, {required String title, required List<Widget> children}) {
    return Scaffold(
      appBar: AppBar(title: Text(s.t('appName'))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 20),
          ...children,
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows the household code so the second person can join.
class HouseholdCodeCard extends StatelessWidget {
  const HouseholdCodeCard({
    super.key,
    required this.code,
    required this.s,
    this.budgetName,
  });

  final String code;
  final S s;

  /// Which budget this code is for, so two budgets cannot be confused.
  final String? budgetName;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (budgetName != null && budgetName!.isNotEmpty) ...[
              Text(
                budgetName!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
            ],
            Text(s.t('shareCode')),
            const SizedBox(height: 8),
            SelectableText(
              code,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
