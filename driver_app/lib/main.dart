import 'package:flutter/material.dart';

import 'api.dart';
import 'driver.dart';
import 'strings.dart';
import 'views.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DriverApp());
}

const _navy = Color(0xFF12181D);

class DriverApp extends StatefulWidget {
  const DriverApp({super.key, this.service});
  final DriverService? service;

  @override
  State<DriverApp> createState() => _DriverAppState();
}

class _DriverAppState extends State<DriverApp> {
  DriverService? service;

  @override
  void initState() {
    super.initState();
    if (allowedBase(apiBase) || widget.service != null) {
      service = widget.service ?? DriverService(Api(apiBase));
      service!.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark, surface: const Color(0xFF202831)),
      scaffoldBackgroundColor: _navy,
      useMaterial3: true,
      fontFamily: 'sans-serif',
    );
    return MaterialApp(
      title: 'Med.ai Driver',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: service == null
          ? Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(Strings(false).t('notConfigured')))))
          : ListenableBuilder(listenable: service!, builder: (context, _) => Shell(service: service!)),
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF12181D),
        title: Text(s.t('app'), style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton(onPressed: () => service.setEnglish(!service.english), child: Text(s.t('langOther'))),
          if (service.stage == Stage.ready || service.stage == Stage.notDriver)
            IconButton(tooltip: s.t('signOut'), onPressed: service.signOut, icon: const Icon(Icons.logout)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (service.sandbox)
            Container(
              width: double.infinity,
              color: const Color(0xFF3B2F15),
              padding: const EdgeInsets.all(8),
              child: Text(s.t('sandbox'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF2B441), fontWeight: FontWeight.w700)),
            ),
          Expanded(child: switch (service.stage) {
            Stage.loading => const Center(child: CircularProgressIndicator()),
            Stage.signedOut => SignIn(service: service),
            Stage.mustChange => SetPassword(service: service),
            Stage.notDriver => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(s.t('notDriver')))),
            Stage.ready => Home(service: service),
          }),
        ]),
      ),
    );
  }
}

String _message(Strings s, Object e) {
  if (e is ApiError) {
    if (e.message == 'badMobile') return s.t('badMobile');
    if (e.status == 0) return s.t('offline');
    return e.message;
  }
  return e.toString();
}

class SignIn extends StatefulWidget {
  const SignIn({super.key, required this.service});
  final DriverService service;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final mobile = TextEditingController(), password = TextEditingController();
  String? error;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = Strings(widget.service.english);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(s.t('signInTitle'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 16),
      TextField(controller: mobile, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.t('mobile'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: password, obscureText: true, decoration: InputDecoration(labelText: s.t('password'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      if (error != null || widget.service.error != null)
        Text(error ?? widget.service.error!, style: const TextStyle(color: Color(0xFFF2B441))),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                try {
                  await widget.service.signIn(mobile.text, password.text);
                } catch (e) {
                  setState(() => error = _message(s, e));
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
        child: Text(s.t('signIn')),
      ),
    ]);
  }
}

class SetPassword extends StatefulWidget {
  const SetPassword({super.key, required this.service});
  final DriverService service;
  @override
  State<SetPassword> createState() => _SetPasswordState();
}

class _SetPasswordState extends State<SetPassword> {
  final current = TextEditingController(), next = TextEditingController();
  String? error;

  @override
  Widget build(BuildContext context) {
    final s = Strings(widget.service.english);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(s.t('setPassword'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(s.t('setPasswordHelp')),
      const SizedBox(height: 16),
      TextField(controller: current, obscureText: true, decoration: InputDecoration(labelText: s.t('oneTime'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: next, obscureText: true, decoration: InputDecoration(labelText: s.t('newPassword'), border: const OutlineInputBorder())),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Color(0xFFF2B441)))),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () async {
          try {
            await widget.service.changePassword(current.text, next.text);
          } catch (e) {
            setState(() => error = _message(s, e));
          }
        },
        child: Text(s.t('save')),
      ),
    ]);
  }
}
