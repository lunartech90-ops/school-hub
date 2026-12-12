import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'theme.dart';

enum LogoKind { full, icon, white, iconWhite }

class Logo extends StatelessWidget {
  const Logo({super.key, this.kind = LogoKind.full, this.height = 48});
  final LogoKind kind;
  final double height;

  String get _asset => switch (kind) {
        LogoKind.full => 'assets/images/logo_full.png',
        LogoKind.icon => 'assets/images/logo_icon.png',
        LogoKind.white => 'assets/images/logo_white.png',
        LogoKind.iconWhite => 'assets/images/logo_icon_white.png',
      };

  @override
  Widget build(BuildContext context) => Image.asset(
        _asset,
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(Icons.school, size: height, color: brandBlue),
      );
}

/// Rounded card used everywhere: white surface, hairline border, soft shadow.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? darkCard : Colors.white,
          borderRadius: radius,
          border: Border.all(color: dark ? Colors.white10 : hairline),
          boxShadow: dark ? null : [BoxShadow(color: tint(brandNavy, .045), blurRadius: 22, spreadRadius: 0, offset: const Offset(0, 7))],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.title, required this.child, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.sizeOf(context).width >= 900 ? 30 : 16,
        MediaQuery.sizeOf(context).width >= 900 ? 28 : 18,
        MediaQuery.sizeOf(context).width >= 900 ? 30 : 16,
        34,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty || action != null) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: accent(context), letterSpacing: -.7, height: 1.12)),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(subtitle!, style: t.bodyMedium?.copyWith(color: mutedText(context))),
                            ),
                        ],
                      ),
                    ),
                    if (action != null) action!,
                  ],
                ),
                const SizedBox(height: 18),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );
}

class MetricCard extends StatelessWidget {
  const MetricCard(this.label, this.value, this.icon, {super.key, this.suffix = '', this.color = brandBlue, this.text});
  final String label;
  final num value;
  final String suffix;
  final IconData icon;
  final Color color;

  /// When set, shown instead of the animated number (e.g. '—' when there is no data).
  final String? text;

  @override
  Widget build(BuildContext context) {
    final big = Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: tint(color, .12), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (text != null)
              Text(text!, style: big)
            else
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value.toDouble()),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Text('${v.round()}$suffix', style: big),
              ),
            const SizedBox(height: 1),
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: mutedText(context), fontWeight: FontWeight.w500)),
          ]),
        ),
      ]),
    );
  }
}

/// Wraps cards so they sit in a responsive grid.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children, this.minWidth = 220});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = (box.maxWidth / minWidth).floor().clamp(1, 6);
        final w = (box.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 0,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      });
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final hue = (name.codeUnits.fold<int>(0, (a, b) => a + b) * 37) % 360;
    final c = HSLColor.fromAHSL(1, hue.toDouble(), .55, .45).toColor();
    return CircleAvatar(
      radius: radius,
      backgroundColor: tint(c, .18),
      child: Text(initials(name), style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: radius * .7)),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: tint(color, .14), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: tint(brandBlue, .1), shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: brandBlue),
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context))),
          ]),
        ),
      );
}

/// Navy banner used at the top of home screens.
class HeroBanner extends StatelessWidget {
  const HeroBanner({super.key, required this.title, required this.subtitle});
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: brandGradient,
            boxShadow: [BoxShadow(color: tint(brandNavy, .25), blurRadius: 24, offset: const Offset(0, 12))],
          ),
          child: Stack(children: [
            Positioned(right: -40, top: -50, child: Container(width: 190, height: 190, decoration: BoxDecoration(shape: BoxShape.circle, color: tint(Colors.white, .06)))),
            Positioned(right: 60, bottom: -70, child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, color: tint(accentGold, .10)))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 23),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: -.55, height: 1.12)),
                    const SizedBox(height: 6),
                    Text(subtitle, style: TextStyle(color: tint(Colors.white, .78), fontSize: 13, height: 1.35)),
                    const SizedBox(height: 12),
                    Container(width: 36, height: 3, decoration: BoxDecoration(color: accentGold, borderRadius: BorderRadius.circular(3))),
                  ]),
                ),
                const Logo(kind: LogoKind.iconWhite, height: 56),
              ]),
            ),
          ]),
        ),
      );
}

/// Animated vertical bar chart (values 0-100) with light grid lines.
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.bars, this.height = 150});
  final List<({String label, double? value})> bars;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final grid = dark ? Colors.white12 : hairline;
    final top = bars.isEmpty ? 0.0 : bars.map((b) => b.value ?? 0).reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: height + 56,
      child: Stack(children: [
        for (final f in const [0.0, .5, 1.0])
          Positioned(left: 0, right: 0, bottom: 26 + f * height, child: Container(height: 1, color: grid)),
        Positioned.fill(
          bottom: 0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final b in bars)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text(b.value == null ? '–' : '${b.value!.round()}%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: mutedText(context))),
                      const SizedBox(height: 4),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: ((b.value ?? 0) / 100).clamp(0, 1) * height),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, h, __) => Container(
                          height: h < 3 ? 3 : h,
                          decoration: BoxDecoration(
                            gradient: b.value == null
                                ? null
                                : LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: (b.value ?? 0) >= top && top > 0 ? const [Color(0xFFE59A12), accentGold] : const [brandNavy, brandBlue],
                                  ),
                            color: b.value == null ? tint(Colors.grey, .3) : null,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(b.label, style: TextStyle(fontSize: 11, color: mutedText(context)), overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

class ClassDropdown extends StatelessWidget {
  const ClassDropdown({super.key, required this.value, required this.onChanged, this.label = 'Class', this.allowAll = false});
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final bool allowAll;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          if (allowAll) const DropdownMenuItem<String>(value: null, child: Text('All classes')),
          for (final c in kClasses) DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: onChanged,
      );
}

// ------------------------------------------------------------------ helpers

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}

Future<bool> confirm(BuildContext context, String title, String message, {String action = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return r ?? false;
}

/// Shows a login's temporary password once, with a copy button.
Future<void> showCredentials(BuildContext context, {required String who, required String email, required String password}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Login created'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Give these details to $who. The password is only shown now.'),
          const SizedBox(height: 14),
          SelectableText('Email: $email\nPassword: $password', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: 'Email: $email\nPassword: $password'));
            snack(context, 'Copied');
          },
          child: const Text('Copy'),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
      ],
    ),
  );
}

/// Bottom sheet scaffold for forms so the keyboard never covers the fields.
Future<T?> showFormSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

Widget gap([double h = 12]) => SizedBox(height: h);

final Map<String, Uint8List?> _photoMemo = {};

/// Avatar that shows the learner's photo when there is one (and the parent agreed),
/// otherwise their initials. The photo is fetched on demand and then remembered.
class StudentAvatar extends StatefulWidget {
  const StudentAvatar(this.student, {super.key, this.radius = 22});
  final Student student;
  final double radius;

  @override
  State<StudentAvatar> createState() => _StudentAvatarState();
}

class _StudentAvatarState extends State<StudentAvatar> {
  Uint8List? bytes;

  bool get _wanted => widget.student.hasPhoto && widget.student.photoConsent;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudentAvatar old) {
    super.didUpdateWidget(old);
    if (old.student.id != widget.student.id || old.student.hasPhoto != widget.student.hasPhoto) _load();
  }

  Future<void> _load() async {
    final s = widget.student;
    if (!_wanted) {
      if (bytes != null) setState(() => bytes = null);
      return;
    }
    if (_photoMemo.containsKey(s.id) && _photoMemo[s.id] != null) {
      setState(() => bytes = _photoMemo[s.id]);
      return;
    }
    final b = await studentPhotoLoader?.call(s);
    if (b != null) _photoMemo[s.id] = b;
    if (mounted) setState(() => bytes = b);
  }

  @override
  Widget build(BuildContext context) {
    final b = bytes;
    if (!_wanted || b == null) return Avatar(widget.student.name, radius: widget.radius);
    return CircleAvatar(radius: widget.radius, backgroundImage: MemoryImage(b), backgroundColor: tint(brandBlue, .1));
  }
}
