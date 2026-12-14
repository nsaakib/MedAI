import 'localization.dart';
import 'models.dart';

import 'package:flutter/material.dart';

const navy = Color(0xFF081872);
const blue = Color(0xFF176BFF);
const purple = Color(0xFF6848FF);
const cyan = Color(0xFF00DCD0);
// Darker than before so secondary text stays readable for older eyes (contrast ≥ 4.5:1).
const muted = Color(0xFF55649A);
const ink2 = Color(0xFF4E5E96);
const danger = Color(0xFFC5161D);
const ok = Color(0xFF0A7A5C);
const border = Color(0xFFE6EDFF);
const mint = Color(0xFF17C7A0);
const soft = Color(0xFFF5F8FF);
const gradient = LinearGradient(
  colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
);
const aquaGradient = LinearGradient(
  colors: [Color(0xFF176BFF), Color(0xFF00E5CE)],
);
const violetGradient = LinearGradient(
  colors: [purple, blue, Color(0xFF22B6FF)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Numbers in Bangla digits when the app is in Bangla.
String digits(Object value) => UiLanguage.locale.value.languageCode == 'bn'
    ? '$value'.replaceAllMapped(
        RegExp(r'\d'),
        (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
      )
    // English: Bangla digits read from a prescription become 0-9 too.
    : '$value'.replaceAllMapped(
        RegExp('[০-৯]'),
        (m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m[0]!)}',
      );
bool get bangla => UiLanguage.locale.value.languageCode == 'bn';

class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 29});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/medai_brand_mark.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.dark = false, this.large = false});
  final bool dark, large;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Mark(size: large ? 38 : 27),
      const SizedBox(width: 7),
      Flexible(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Med.',
                style: TextStyle(color: dark ? Colors.white : navy),
              ),
              TextSpan(
                text: 'ai',
                style: TextStyle(color: dark ? cyan : blue),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: large ? 30 : 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
      ),
    ],
  );
}

class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.child,
    this.padding = 16,
    this.outlined = true,
    this.color = Colors.white,
    this.onTap,
  });
  final Widget child;
  final double padding;
  final bool outlined;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: color,
      elevation: outlined ? 0 : 4,
      shadowColor: const Color(0x24206090),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            border: outlined ? Border.all(color: border, width: 1.5) : null,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x062060FF),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: child,
        ),
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = blue});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: color.withAlpha(20),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      tr(text),
      style: TextStyle(
        color: color == mint
            ? ok
            : color == Colors.orange
            ? const Color(0xFF8A4B00)
            : color,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class Bubble extends StatelessWidget {
  const Bubble(this.icon, {super.key, this.color = blue, this.size = 46});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withAlpha(21),
      borderRadius: BorderRadius.circular(size * .36),
    ),
    child: Icon(icon, color: color, size: size * .53),
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.text, {
    super.key,
    required this.onTap,
    this.icon = Icons.arrow_forward,
    this.aqua = false,
  });
  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool aqua;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      gradient: onTap == null
          ? null
          : aqua
          ? aquaGradient
          : gradient,
      color: onTap == null ? const Color(0xFFD7DEEE) : null,
      borderRadius: BorderRadius.circular(30),
      boxShadow: onTap == null
          ? []
          : const [
              BoxShadow(
                color: Color(0x24295BFF),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  tr(text),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: onTap == null ? ink2 : Colors.white,
                  ),
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 10),
                Icon(
                  icon,
                  color: onTap == null ? ink2 : Colors.white,
                  size: 22,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            tr(text),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        if (action != null)
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                tr(action!),
                style: const TextStyle(
                  color: Color(0xFF145AE0),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

Widget small(String text, {Color color = muted}) => Text(
  tr(text),
  style: TextStyle(
    fontSize: 14,
    color: color == muted ? ink2 : color,
    height: 1.5,
  ),
);
Widget gap([double height = 12]) => SizedBox(height: height);
void go(BuildContext c, String route, {Object? arguments}) =>
    Navigator.of(c).pushNamed('/$route', arguments: arguments);
void home(BuildContext c) =>
    Navigator.of(c).pushNamedAndRemoveUntil('/home', (route) => false);
void message(BuildContext c, String title, String text) => showDialog<void>(
  context: c,
  builder: (context) => AlertDialog(
    title: Text(tr(title)),
    content: Text(tr(text), style: const TextStyle(height: 1.5, fontSize: 16)),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Got it')),
      ),
    ],
  ),
);
Widget rowTile(
  IconData icon,
  String title,
  String subtitle,
  VoidCallback? tap, {
  Color color = blue,
  Widget? trailing,
}) => Tile(
  onTap: tap,
  child: Row(
    children: [
      Bubble(icon, color: color),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(title),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (subtitle.isNotEmpty) ...[gap(3), small(tr(subtitle))],
          ],
        ),
      ),
      trailing ?? const Icon(Icons.chevron_right, size: 26, color: blue),
    ],
  ),
);
Widget note(String text, {Color color = Colors.orange}) => Tile(
  color: color.withAlpha(15),
  padding: 12,
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(Icons.info_outline, color: color, size: 24),
      const SizedBox(width: 10),
      Expanded(
        child: small(
          tr(text),
          color: color == Colors.orange ? const Color(0xFF976232) : color,
        ),
      ),
    ],
  ),
);

class AppFrame extends StatelessWidget {
  const AppFrame({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.back = false,
    this.bottom = true,
    this.tab = 0,
    this.brand = true,
    this.actions,
    this.footer,
    this.scrollBody = true,
    this.padding = 18,
  });
  final Widget child;
  final String? title, subtitle;
  final bool back, bottom, brand;
  final int tab;
  final List<Widget>? actions;
  final Widget? footer;
  final bool scrollBody;
  final double padding;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F8FF),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: Colors.white,
          child: Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _WavePainter()),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _TopBar(
                      back: back,
                      brand: brand && !back,
                      title: title,
                      actions: actions,
                    ),
                    Expanded(
                      child: !scrollBody
                          ? child
                          : SingleChildScrollView(
                              key: PageStorageKey(title ?? 'page'),
                              padding: EdgeInsets.fromLTRB(
                                padding,
                                2,
                                padding,
                                18,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (title != null && brand && !back)
                                    Text(
                                      tr(title!),
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w700,
                                        height: 1.25,
                                      ),
                                    ),
                                  if (subtitle != null && !back)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 4,
                                        bottom: 16,
                                      ),
                                      child: Text(
                                        tr(subtitle!),
                                        style: const TextStyle(
                                          fontSize: 17,
                                          color: ink2,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  child,
                                ],
                              ),
                            ),
                    ),
                    if (footer != null) footer!,
                    // Hidden while typing: above the keyboard it covers
                    // the Save button of the field being filled in.
                    if (bottom && MediaQuery.viewInsetsOf(context).bottom == 0)
                      BottomBar(tab: tab),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The top bar from the design: the logo on main screens, or a round back
/// button with the title in the middle on inner screens. Both carry the
/// "বাং | EN" switch.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.back,
    required this.brand,
    this.title,
    this.actions,
  });
  final bool back, brand;
  final String? title;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: SizedBox(
      height: 68,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              if (back) ...[
                Semantics(
                  button: true,
                  label: tr('Back'),
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(
                      side: BorderSide(color: Color(0xFFE6EDFF), width: 1.5),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else {
                          home(context);
                        }
                      },
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.chevron_left, color: navy, size: 30),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(title ?? ''),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ] else if (brand) ...[
                const Expanded(
                  child: Align(alignment: Alignment.centerLeft, child: Brand()),
                ),
              ] else
                Expanded(
                  child: Text(
                    tr(title ?? ''),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              // Small phone or very large text: a one-word switch keeps the
              // bar from overflowing.
              LanguageSwitch(
                compact:
                    box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                    300,
              ),
              ...?actions,
              if (brand && !back && actions == null) ...[
                IconButton(
                  tooltip: tr('Notifications'),
                  onPressed: () => go(context, 'cases'),
                  icon: const Icon(
                    Icons.notifications_none,
                    color: navy,
                    size: 26,
                  ),
                ),
                Semantics(
                  button: true,
                  label: tr('Profile'),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => go(context, 'profile'),
                    child: const CircleAvatar(
                      radius: 22,
                      backgroundColor: Color(0xFFE8EEFF),
                      child: Icon(Icons.person_outline, size: 24, color: navy),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// "বাং | EN": one tap switches the app's language.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key, this.compact = false});

  /// Shows only the language a tap switches to ("EN" or "বাং").
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bn = UiLanguage.locale.value.languageCode == 'bn';
    TextStyle part(bool on) => TextStyle(
      fontSize: 15,
      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
      color: on ? const Color(0xFF145AE0) : ink2,
    );
    return Semantics(
      button: true,
      label: tr('App language'),
      child: Material(
        color: Colors.white,
        shape: const StadiumBorder(
          side: BorderSide(color: Color(0xFFE6EDFF), width: 1.5),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () async {
            try {
              await Scope.of(context).setLanguage(bn ? 'en' : 'bn');
            } catch (_) {
              if (context.mounted)
                message(
                  context,
                  tr('Could not save'),
                  tr('Check available storage and try again.'),
                );
            }
          },
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: compact
                    ? [Text(bn ? 'EN' : 'বাং', style: part(true))]
                    : [
                        Text('বাং', style: part(bn)),
                        Text('  |  ', style: part(false)),
                        Text('EN', style: part(!bn)),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.tab});
  final int tab;
  @override
  // Labels may grow a little with large text, never past the bar's height.
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.25,
    child: _bar(context),
  );

  Widget _bar(BuildContext context) => Container(
    height: MediaQuery.sizeOf(context).height < 600 ? 74 : 84,
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      boxShadow: [
        BoxShadow(
          color: Color(0x102663EE),
          blurRadius: 20,
          offset: Offset(0, -2),
        ),
      ],
    ),
    child: Row(
      children: [
        nav(context, 0, Icons.home_rounded, 'Home', 'home'),
        nav(context, 1, Icons.description_outlined, 'Reports', 'records'),
        Expanded(
          child: Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                gradient: violetGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x55686BFF),
                    blurRadius: 12,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: IconButton(
                tooltip: tr('Add document'),
                onPressed: () => _navigate(context, 'add'),
                icon: const Icon(Icons.add, color: Colors.white, size: 34),
              ),
            ),
          ),
        ),
        nav(context, 3, Icons.history, 'History', 'history'),
        nav(context, 4, Icons.auto_awesome_rounded, 'AI Chat', 'ai-studio'),
      ],
    ),
  );
  bool _isDestination(BuildContext context, String target) =>
      ModalRoute.of(context)?.settings.name == '/$target';

  void _navigate(BuildContext context, String target) {
    if (_isDestination(context, target)) return;
    if (target == 'home') {
      home(context);
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/$target',
        (route) => route.settings.name == '/home' || route.isFirst,
      );
    }
  }

  Widget nav(
    BuildContext context,
    int i,
    IconData icon,
    String label,
    String target,
  ) => Expanded(
    child: InkWell(
      onTap: () => _navigate(context, target),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: _isDestination(context, target) ? purple : ink2,
            size: 28,
          ),
          const SizedBox(height: 3),
          Text(
            tr(label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: _isDestination(context, target)
                  ? FontWeight.w700
                  : FontWeight.w600,
              color: _isDestination(context, target)
                  ? const Color(0xFF145AE0)
                  : ink2,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 3,
            width: 24,
            color: _isDestination(context, target)
                ? purple
                : Colors.transparent,
          ),
        ],
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(0, 170)
      ..cubicTo(s.width * .65, 215, s.width * .75, 30, s.width, 95)
      ..lineTo(s.width, 0)
      ..lineTo(0, 0)
      ..close();
    c.drawPath(
      p,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0xFFEEF2FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & s),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class Segments extends StatelessWidget {
  const Segments({
    super.key,
    required this.labels,
    required this.value,
    required this.onChanged,
  });
  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: soft,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (int i = 0; i < labels.length; i++)
          Expanded(
            child: InkWell(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration:
                    MediaQuery.disableAnimationsOf(context) ||
                        MediaQuery.accessibleNavigationOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  gradient: value == i ? gradient : null,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  tr(labels[i]),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: value == i ? Colors.white : navy,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A large outlined pill button for secondary actions — easier to see and
/// tap than a plain text link.
class SoftButton extends StatelessWidget {
  const SoftButton(this.text, {super.key, required this.onTap, this.icon});
  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
        side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
        foregroundColor: const Color(0xFF145AE0),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
          Flexible(
            child: Text(
              tr(text),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Big tap-to-choose chips in place of a dropdown: every option is visible
/// and each is at least 52 px tall.
class BigChoices<T> extends StatelessWidget {
  const BigChoices({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.columns = 2,
  });
  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final int columns;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr(label),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: navy,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            const spacing = 8.0;
            final width = (box.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final (option, text) in options)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: option == value,
                      button: true,
                      child: Material(
                        color: option == value ? navy : soft,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: option == value
                                ? navy
                                : const Color(0xFFCFDBFF),
                            width: 1.5,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: onChanged == null
                              ? null
                              : () => onChanged!(option),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 52),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Text(
                                  tr(text),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: option == value
                                        ? Colors.white
                                        : navy,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

final medicineActionStyle = FilledButton.styleFrom(
  backgroundColor: const Color(0xFFEAF0FF),
  foregroundColor: navy,
  elevation: 1,
  shadowColor: const Color(0x16206090),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
);
