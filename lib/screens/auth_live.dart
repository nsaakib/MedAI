import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import '../motion.dart';
import 'medicine_setup.dart';

class AuthLive extends StatefulWidget {
  const AuthLive({super.key, required this.mode});
  final String mode;
  @override
  State<AuthLive> createState() => _AuthLiveState();
}

class _AuthLiveState extends State<AuthLive> {
  final form = GlobalKey<FormState>();
  String name = '', email = '', password = '';
  bool hidden = true, busy = false;
  String? error;
  // Sign in and New account switch in place, without stacking routes.
  late String mode = widget.mode;

  void switchTo(String next) {
    if (busy || next == mode) return;
    form.currentState?.reset();
    setState(() {
      mode = next;
      error = null;
    });
  }

  @override
  Widget build(BuildContext c) {
    final welcome = mode == 'welcome';
    final signup = mode == 'register';
    final keyboard = MediaQuery.viewInsetsOf(c).bottom > 0;
    final reduced =
        MediaQuery.disableAnimationsOf(c) ||
        MediaQuery.accessibleNavigationOf(c);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        tr(text),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: navy,
        ),
      ),
    );
    Widget tab(String text, bool on, VoidCallback tap) => Expanded(
      child: Material(
        color: on ? Colors.white : Colors.transparent,
        elevation: on ? 2 : 0,
        shadowColor: const Color(0x332060FF),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: busy ? null : tap,
          child: SizedBox(
            height: 54,
            child: Center(
              child: Text(
                tr(text),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: on ? navy : ink2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: AutofillGroup(
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AnimatedSize(
                            duration: reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _Header(compact: keyboard, busy: busy),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (welcome) ...[
                                  Text(
                                    tr(
                                      'Your records. Your medicines.\nConnected to your care team.',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      height: 1.55,
                                      color: navy,
                                    ),
                                  ),
                                  gap(24),
                                ] else ...[
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: soft,
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                    child: Row(
                                      children: [
                                        tab(
                                          'Sign in',
                                          !signup,
                                          () => switchTo('login'),
                                        ),
                                        const SizedBox(width: 6),
                                        tab(
                                          'New account',
                                          signup,
                                          () => switchTo('register'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  gap(18),
                                  if (signup) ...[
                                    label('Full name'),
                                    field(
                                      'Full name',
                                      (v) => name = v!,
                                      validator: (v) => tr(
                                        v == null || v.trim().isEmpty
                                            ? 'Enter your name'
                                            : null,
                                      ),
                                    ),
                                  ],
                                  label('Email'),
                                  field(
                                    'Email address',
                                    (v) => email = v!,
                                    validator: (v) => tr(
                                      v == null || !v.contains('@')
                                          ? 'Enter your email'
                                          : null,
                                    ),
                                  ),
                                  label('Password'),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: field(
                                          'Password',
                                          (v) => password = v!,
                                          obscure: hidden,
                                          validator: (v) => tr(
                                            v == null || v.length < 10
                                                ? 'Use at least 10 characters'
                                                : null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      SizedBox(
                                        height: 62,
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            side: const BorderSide(
                                              color: Color(0xFFCFDBFF),
                                              width: 1.5,
                                            ),
                                            foregroundColor: const Color(
                                              0xFF145AE0,
                                            ),
                                          ),
                                          onPressed: () =>
                                              setState(() => hidden = !hidden),
                                          child: Text(
                                            tr(hidden ? 'Show' : 'Hide'),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  gap(6),
                                ],
                                if (error != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Text(
                                      tr(error!),
                                      style: const TextStyle(
                                        color: Color(0xFFC4161F),
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ActionButton(
                                  tr(
                                    welcome
                                        ? 'Get Started'
                                        : signup
                                        ? 'Create Account'
                                        : 'Log In',
                                  ),
                                  icon: null,
                                  onTap: busy
                                      ? null
                                      : welcome
                                      ? () => go(c, 'register')
                                      : submit,
                                ),
                                if (welcome) ...[
                                  gap(12),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(56),
                                      shape: const StadiumBorder(),
                                      side: const BorderSide(
                                        color: Color(0xFFCFDBFF),
                                        width: 1.5,
                                      ),
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => go(c, 'login'),
                                    child: Text(
                                      tr('Log In'),
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ] else
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => message(
                                              c,
                                              tr('Account access'),
                                              tr(
                                                'Password reset and email verification are not configured yet. Contact your project administrator for account recovery.',
                                              ),
                                            ),
                                      child: Text(
                                        tr('Need help signing in?'),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.underline,
                                          color: Color(0xFF145AE0),
                                        ),
                                      ),
                                    ),
                                  ),
                                gap(12),
                                Text(
                                  tr(
                                    'Records are encrypted on your device and server.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: ink2,
                                    fontSize: 14,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (busy)
              Positioned.fill(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const ModalBarrier(
                      dismissible: false,
                      color: Color(0xDE001631),
                    ),
                    MedLoader(
                      dark: true,
                      label: signup
                          ? 'Creating your account…'
                          : 'Connecting securely…',
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget field(
    String label,
    FormFieldSetter<String> save, {
    bool obscure = false,
    FormFieldValidator<String>? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      // A new key per mode so the right fields reset when switching tabs.
      key: ValueKey('$mode-$label'),
      obscureText: obscure,
      enabled: !busy,
      keyboardType: label == 'Email address'
          ? TextInputType.emailAddress
          : TextInputType.text,
      autofillHints: [
        label == 'Full name'
            ? AutofillHints.name
            : label == 'Email address'
            ? AutofillHints.email
            : mode == 'register'
            ? AutofillHints.newPassword
            : AutofillHints.password,
      ],
      textInputAction: label == 'Password'
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: label == 'Password'
          ? (_) {
              if (!busy) submit();
            }
          : null,
      autocorrect: false,
      style: const TextStyle(color: navy, fontSize: 18),
      onSaved: save,
      validator: validator,
      decoration: InputDecoration(
        hintText: tr(label),
        filled: true,
        fillColor: soft,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 19,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
        ),
      ),
    ),
  );

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = Scope.of(context);
      await s.authenticate(
        email.trim(),
        password,
        fullName: mode == 'register' ? name.trim() : null,
      );
      if (mounted && mode == 'register' && !s.mealsConfigured) {
        await setupMeals(context, s);
      }
      if (mounted) home(context);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.compact, required this.busy});
  final bool compact, busy;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _WaveClip(),
    child: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.paddingOf(context).top + 12,
        24,
        compact ? 34 : 86,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IgnorePointer(ignoring: busy, child: const LanguageSwitch()),
          ),
          Row(
            children: [
              Container(
                width: compact ? 48 : 72,
                height: compact ? 48 : 72,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(compact ? 14 : 20),
                ),
                child: Mark(size: compact ? 28 : 38),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Med.ai',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 30 : 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!compact) ...[
            gap(18),
            Text(
              tr('Your health, in one place'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The soft wave the design puts under the blue header.
class _WaveClip extends CustomClipper<Path> {
  const _WaveClip();
  @override
  Path getClip(Size size) => Path()
    ..lineTo(0, size.height - 10)
    ..cubicTo(
      size.width * .45,
      size.height + 6,
      size.width * .62,
      size.height - 70,
      size.width * .82,
      size.height - 66,
    )
    ..quadraticBezierTo(
      size.width * .93,
      size.height - 64,
      size.width,
      size.height - 44,
    )
    ..lineTo(size.width, 0)
    ..close();
  @override
  bool shouldReclip(covariant _WaveClip oldClipper) => false;
}
