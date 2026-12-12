import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../grading.dart';
import '../pdf_report.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'report.dart';

Color rateColor(double? r) {
  if (r == null) return Colors.grey;
  if (r >= 85) return const Color(0xFF1FA463);
  if (r >= 70) return const Color(0xFFE59A12);
  return const Color(0xFFE5484D);
}

class _Upcoming {
  _Upcoming(this.title, this.date, this.icon);
  final String title;
  final DateTime date;
  final IconData icon;
}

List<_Upcoming> _upcoming(HubStore s) {
  final today = DateTime.now().subtract(const Duration(days: 1));
  final list = <_Upcoming>[
    for (final e in s.events) if (e.date.isAfter(today)) _Upcoming(e.title, e.date, Icons.event_rounded),
    for (final e in s.exams) if (e.date.isAfter(today)) _Upcoming(e.name, e.date, Icons.assignment_rounded),
  ]..sort((a, b) => a.date.compareTo(b.date));
  return list.take(3).toList();
}

Widget noticePreview(BuildContext context, HubStore store, {int take = 3}) {
  if (store.notices.isEmpty) return const EmptyState('No announcements yet.', icon: Icons.campaign_outlined);
  return Column(children: [
    for (final n in store.notices.take(take))
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: tint(brandBlue, .12), borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.notifications_active_rounded, color: brandBlue, size: 20),
        ),
        title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text(fmtDate(n.date), style: TextStyle(fontSize: 10, color: mutedText(context))),
      ),
  ]);
}

/// Dashboard for admins and teachers. Teachers only see their own class.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final user = store.current!;
    final isAdmin = user.role.seesWholeSchool;
    final teacher = store.teacherOf(user);
    final students = store.visibleStudents;
    final today = store.dayTotals(DateTime.now(), only: students);
    final trend = store.trend(only: students);
    final upcoming = _upcoming(store);
    final avgs = [for (final s in students) store.studentAverage(s.id)].whereType<double>().toList();
    final avg = avgs.isEmpty ? null : avgs.reduce((a, b) => a + b) / avgs.length;

    return PageFrame(
      title: '',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HeroBanner(
          title: '${greeting()}, ${user.name.split(' ').first}',
          subtitle: isAdmin ? store.school : '${teacher?.subject ?? 'Teacher'} • ${teacher?.className ?? 'No class assigned'}',
        ),
        const SizedBox(height: 14),
        CardGrid(children: [
          MetricCard(isAdmin ? 'Total students' : 'My learners', students.length, Icons.groups_rounded),
          if (isAdmin) MetricCard('Teachers', store.teachers.length, Icons.co_present_rounded, color: brandPurple),
          MetricCard(
            'Present today',
            today.total == 0 ? 0 : today.present * 100 / today.total,
            Icons.fact_check_rounded,
            suffix: '%',
            color: const Color(0xFF1FA463),
            text: today.total == 0 ? 'Not marked' : null,
          ),
          MetricCard(
            'Average score',
            avg ?? 0,
            Icons.grade_rounded,
            suffix: '%',
            color: const Color(0xFFE59A12),
            text: avg == null ? '—' : null,
          ),
        ]),
        const SizedBox(height: 6),
        SectionCard(title: 'Attendance this week', child: BarChart(bars: [for (final t in trend) (label: shortDay(t.day), value: t.rate)])),
        if (upcoming.isNotEmpty)
          SectionCard(
            title: 'Coming up',
            child: Column(children: [
              for (final u in upcoming)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(u.icon, color: brandBlue),
                  title: Text(u.title),
                  trailing: Text(fmtDate(u.date), style: const TextStyle(fontWeight: FontWeight.w600, color: brandBlue, fontSize: 12)),
                ),
            ]),
          ),
        SectionCard(title: 'Recent announcements', child: noticePreview(context, store)),
      ]),
    );
  }
}

/// A parent only ever sees their own linked children.
class ParentHome extends StatelessWidget {
  const ParentHome({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final user = store.current!;
    final kids = store.visibleStudents;
    final now = DateTime.now();
    return PageFrame(
      title: '',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HeroBanner(title: '${greeting()}, ${user.name.split(' ').first}', subtitle: store.school),
        const SizedBox(height: 10),
        if (kids.isEmpty)
          const AppCard(child: EmptyState('No children are linked to your account yet. Please contact the school office.', icon: Icons.child_care_rounded)),
        for (final s in kids) ...[
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                StudentAvatar(s, radius: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text('${s.className} • Stream ${s.stream}', style: TextStyle(color: mutedText(context))),
                  ]),
                ),
                Builder(builder: (_) {
                  final r = store.attendanceRate(s.id);
                  return StatusChip(r == null ? 'No attendance yet' : '${r.round()}% attendance', rateColor(r));
                }),
              ]),
              const SizedBox(height: 14),
              Text('Last 7 days', style: TextStyle(fontSize: 12, color: mutedText(context))),
              const SizedBox(height: 6),
              Row(children: [
                for (var i = 6; i >= 0; i--)
                  Builder(builder: (_) {
                    final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
                    final v = store.attendanceOf(d, s.id);
                    return Expanded(
                      child: Column(children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: v == null ? tint(Colors.grey, .25) : (v ? const Color(0xFF1FA463) : const Color(0xFFE5484D)),
                          ),
                          child: Icon(v == null ? Icons.remove : (v ? Icons.check : Icons.close), size: 13, color: Colors.white),
                        ),
                        const SizedBox(height: 3),
                        Text(shortDay(d), style: const TextStyle(fontSize: 9)),
                      ]),
                    );
                  }),
              ]),
              const Divider(height: 26),
              Text('Results', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Builder(builder: (_) {
                final data = store.report(s);
                if (data.average == null) return Text('No marks published yet.', style: TextStyle(color: mutedText(context)));
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    StatusChip('Average ${fmtNum(data.average!)}%', brandBlue),
                    StatusChip('Grade ${data.overall!.grade}', gradeColor(data.scheme, data.overall)),
                    if (data.position != null) StatusChip('${ordinal(data.position!)} of ${data.classSize}', brandPurple),
                  ]),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReportCardPage(store: store, student: s))),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('View full report card'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => printReports(store, [s]),
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: const Text('Download / print PDF'),
                  ),
                ]);
              }),
            ]),
          ),
        ],
        SectionCard(title: 'Recent announcements', child: noticePreview(context, store)),
      ]),
    );
  }
}

/// Digital ID card with a real QR code. Parents can pick between children.
class StudentIdPage extends StatefulWidget {
  const StudentIdPage({super.key, required this.store});
  final HubStore store;

  @override
  State<StudentIdPage> createState() => _StudentIdPageState();
}

class _StudentIdPageState extends State<StudentIdPage> {
  int pick = 0;

  @override
  Widget build(BuildContext context) {
    final kids = widget.store.visibleStudents;
    if (kids.isEmpty) {
      return const PageFrame(title: 'Student ID', child: EmptyState('No child is linked to your account yet.', icon: Icons.badge_outlined));
    }
    final s = kids[pick.clamp(0, kids.length - 1)];
    return PageFrame(
      title: 'Student ID',
      subtitle: 'Digital school identification card',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(children: [
            if (kids.length > 1)
              Wrap(spacing: 8, children: [
                for (var i = 0; i < kids.length; i++)
                  ChoiceChip(label: Text(kids[i].name.split(' ').first), selected: i == pick, onSelected: (_) => setState(() => pick = i)),
              ]),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                gradient: brandGradient,
                borderRadius: BorderRadius.circular(26),
                boxShadow: [BoxShadow(color: tint(brandPurple, .3), blurRadius: 26, offset: const Offset(0, 12))],
              ),
              padding: const EdgeInsets.all(22),
              child: Column(children: [
                const Logo(kind: LogoKind.white, height: 64),
                const SizedBox(height: 4),
                Text(widget.store.school, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: .5)),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    StudentAvatar(s, radius: 40),
                    const SizedBox(height: 10),
                    Text(s.name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 20, fontWeight: FontWeight.w700)),
                    Text('${s.className} • Stream ${s.stream}', style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 4),
                    Text(s.admissionNo, style: const TextStyle(color: brandNavy, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
                    const SizedBox(height: 14),
                    QrImageView(
                      data: 'SCHOOLHUB|${widget.store.school}|${s.admissionNo}|${s.name}',
                      size: 150,
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 4),
                    const Text('Present this card at the school office', style: TextStyle(color: Colors.black45, fontSize: 11)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- profile etc.

class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) => SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('Auto')),
          ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text('Light')),
          ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text('Dark')),
        ],
        selected: {store.themeMode},
        onSelectionChanged: (v) => store.setThemeMode(v.first),
      );
}

class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, required this.store});
  final HubStore store;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final oldPw = TextEditingController();
  final newPw = TextEditingController();
  final again = TextEditingController();
  String? error;

  @override
  void dispose() {
    oldPw.dispose();
    newPw.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (newPw.text != again.text) {
      setState(() => error = 'The new passwords do not match.');
      return;
    }
    final err = await widget.store.changePassword(oldPw.text, newPw.text);
    if (!mounted) return;
    if (err != null) {
      setState(() => error = err);
    } else {
      Navigator.pop(context);
      snack(context, 'Password changed.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: oldPw, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
        const SizedBox(height: 10),
        TextField(controller: newPw, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
        const SizedBox(height: 10),
        TextField(controller: again, obscureText: true, decoration: const InputDecoration(labelText: 'Repeat new password')),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(onPressed: _save, child: const Text('Change password')),
      ]);
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final u = store.current!;
    final t = store.teacherOf(u);
    return PageFrame(
      title: 'Profile',
      child: Column(children: [
        AppCard(
          child: Column(children: [
            Avatar(u.name, radius: 40),
            const SizedBox(height: 12),
            Text(u.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(store.school, style: TextStyle(color: mutedText(context))),
            const SizedBox(height: 6),
            StatusChip(u.role.label.toUpperCase(), brandBlue),
            const Divider(height: 28),
            ListTile(leading: const Icon(Icons.mail_outline, color: brandBlue), title: const Text('Email'), subtitle: Text(u.email)),
            if (t != null) ...[
              ListTile(leading: const Icon(Icons.menu_book_outlined, color: brandBlue), title: const Text('Subject'), subtitle: Text(t.subject.isEmpty ? '—' : t.subject)),
              ListTile(leading: const Icon(Icons.class_outlined, color: brandBlue), title: const Text('Assigned class'), subtitle: Text(t.className)),
            ],
          ]),
        ),
        SectionCard(title: 'Appearance', child: ThemePicker(store: store)),
        AppCard(
          onTap: () => showFormSheet<void>(context, title: 'Change password', builder: (_) => ChangePasswordForm(store: store)),
          child: const Row(children: [
            Icon(Icons.lock_reset_rounded, color: brandBlue),
            SizedBox(width: 14),
            Expanded(child: Text('Change password', style: TextStyle(fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right),
          ]),
        ),
        AppCard(
          onTap: () => showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Privacy notice'), content: const Text('Your data is kept private and onlyused for school purposes.') actions: [TextButton(onPressed: () => Navigator .pop(context), child: const Text('ok'))]))),
          child: const Row(children: [
            Icon(Icons.privacy_tip_outlined, color: brandBlue),
            SizedBox(width: 14),
            Expanded(child: Text('Privacy notice', style: TextStyle(fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right),
          ]),
        ),
      ]),
    );
  }
}

/// A call-to-action strip shown at the top of the dashboard.
class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.title, required this.text, required this.action, required this.onTap});
  final IconData icon;
  final Color color;
  final String title, text, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: tint(color, .14), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(text, style: TextStyle(fontSize: 12, color: mutedText(context))),
            ]),
          ),
          TextButton(onPressed: onTap, child: Text(action)),
        ]),
      );
}
