import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_extra.dart' show PrivacyPage;
import 'home.dart' show ChangePasswordForm, ThemePicker, rateColor;

// ========================================================== Announcements

class AnnouncementsPage extends StatelessWidget {
  const AnnouncementsPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final role = store.current?.role;
    final canPost = role != null && role.canPost;
    return PageFrame(
      title: 'Announcements',
      subtitle: 'School updates and notices',
      action: canPost
          ? FilledButton.icon(
              onPressed: () => showFormSheet<void>(context, title: 'New announcement', builder: (_) => _NoticeForm(store: store)),
              icon: const Icon(Icons.add),
              label: const Text('New'),
            )
          : null,
      child: Column(children: [
        if (store.notices.isEmpty) const EmptyState('No announcements yet.', icon: Icons.campaign_outlined),
        for (final n in store.notices)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${fmtDate(n.date)}${n.author.isEmpty ? '' : ' • ${n.author}'}', style: TextStyle(fontSize: 11, color: mutedText(context))),
                  ]),
                ),
                if (role != null && role.isAdminLike)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context, 'Delete announcement', 'Delete "${n.title}"?')) await store.deleteNotice(n);
                    },
                  ),
              ]),
              if (n.body.isNotEmpty) ...[const SizedBox(height: 10), Text(n.body)],
            ]),
          ),
      ]),
    );
  }
}

class _NoticeForm extends StatefulWidget {
  const _NoticeForm({required this.store});
  final HubStore store;

  @override
  State<_NoticeForm> createState() => _NoticeFormState();
}

class _NoticeFormState extends State<_NoticeForm> {
  final title = TextEditingController();
  final body = TextEditingController();
  String? error;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Title')),
        const SizedBox(height: 10),
        TextField(controller: body, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Message')),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            if (title.text.trim().isEmpty) {
              setState(() => error = 'Enter a title.');
              return;
            }
            await widget.store.addNotice(title.text, body.text);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Publish'),
        ),
      ]);
}

// ============================================================== Analytics

String _shortClass(String c) {
  if (c == 'Baby Class') return 'Baby';
  if (c.startsWith('Primary ')) return 'P${c.substring(8)}';
  if (c.startsWith('Senior ')) return 'S${c.substring(7)}';
  return c;
}

class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    // Overall attendance across all recorded days.
    final present = store.attendance.values.where((v) => v).length;
    final overallRate = store.attendance.isEmpty ? null : present * 100 / store.attendance.length;

    final avgs = [for (final s in store.students) store.studentAverage(s.id)].whereType<double>().toList();
    final avg = avgs.isEmpty ? null : avgs.reduce((a, b) => a + b) / avgs.length;

    // Latest exam that has marks for at least one learner.
    final byDate = List.of(store.exams)..sort((a, b) => b.date.compareTo(a.date));
    Exam? latest;
    for (final e in byDate) {
      if (store.students.any((s) => store.studentAverage(s.id, examId: e.id) != null)) {
        latest = e;
        break;
      }
    }
    final classBars = <({String label, double? value})>[];
    if (latest != null) {
      for (final c in kClasses) {
        final scores = [for (final s in store.studentsOfClass(c)) store.studentAverage(s.id, examId: latest.id)].whereType<double>().toList();
        if (scores.isNotEmpty) classBars.add((label: _shortClass(c), value: scores.reduce((a, b) => a + b) / scores.length));
      }
    }

    // Overall grade of each learner, counted per grading scheme.
    final distributions = <String, Map<String, int>>{};
    for (final s in store.students) {
      final band = store.overallBand(s);
      if (band == null) continue;
      final scheme = store.schemeForClass(s.className);
      final m = distributions.putIfAbsent(scheme.id, () => {for (final b in scheme.bands) b.grade: 0});
      m[band.grade] = (m[band.grade] ?? 0) + 1;
    }

    final atRisk = [
      for (final s in store.students)
        if ((store.attendanceRate(s.id) ?? 100) < 75) s,
    ];

    return PageFrame(
      title: 'Analytics',
      subtitle: 'Academic performance and attendance overview',
      child: Column(children: [
        CardGrid(children: [
          MetricCard('Students', store.students.length, Icons.groups_rounded),
          MetricCard('Teachers', store.teachers.length, Icons.co_present_rounded, color: brandPurple),
          MetricCard('Avg attendance', overallRate ?? 0, Icons.fact_check_rounded, suffix: '%', color: const Color(0xFF1FA463), text: overallRate == null ? '—' : null),
          MetricCard('Avg score', avg ?? 0, Icons.grade_rounded, suffix: '%', color: const Color(0xFFE59A12), text: avg == null ? '—' : null),
        ]),
        SectionCard(title: 'Attendance, last 7 days', child: BarChart(bars: [for (final t in store.trend()) (label: shortDay(t.day), value: t.rate)])),
        SectionCard(
          title: latest == null ? 'Class performance' : 'Class averages • ${latest.name}',
          child: classBars.isEmpty
              ? const EmptyState('Enter exam marks to see class averages.', icon: Icons.bar_chart_outlined)
              : BarChart(bars: classBars),
        ),
        if (distributions.isEmpty)
          const SectionCard(title: 'Grade distribution', child: EmptyState('No marks recorded yet.', icon: Icons.grade_outlined))
        else
          for (final entry in distributions.entries)
            Builder(builder: (_) {
              final scheme = store.schemeById(entry.key);
              final maxCount = entry.value.values.fold<int>(0, (a, b) => a > b ? a : b);
              return SectionCard(
                title: 'Overall grades • ${scheme.name}',
                child: Column(children: [
                  for (final g in entry.value.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(width: 32, child: Text(g.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                        Expanded(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: maxCount == 0 ? 0 : g.value / maxCount),
                            duration: const Duration(milliseconds: 700),
                            builder: (_, v, __) => ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(value: v, minHeight: 10, color: brandBlue, backgroundColor: tint(brandBlue, .1)),
                            ),
                          ),
                        ),
                        SizedBox(width: 34, child: Text('${g.value}', textAlign: TextAlign.right)),
                      ]),
                    ),
                ]),
              );
            }),
        SectionCard(
          title: 'Needs attention (attendance below 75%)',
          child: atRisk.isEmpty
              ? Text('No learners are below 75% attendance.', style: TextStyle(color: mutedText(context)))
              : Column(children: [
                  for (final s in atRisk)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Avatar(s.name, radius: 16),
                      title: Text(s.name),
                      subtitle: Text(s.className),
                      trailing: StatusChip('${store.attendanceRate(s.id)!.round()}%', rateColor(store.attendanceRate(s.id))),
                    ),
                ]),
        ),
      ]),
    );
  }
}

// =============================================================== Settings

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store});
  final HubStore store;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final school = TextEditingController(text: widget.store.school);
  late final admin = TextEditingController(text: widget.store.current?.name ?? '');
  late final contact = TextEditingController(text: widget.store.privacyContact);

  @override
  void dispose() {
    contact.dispose();
    school.dispose();
    admin.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final e1 = await widget.store.updateSchool(school.text);
    if (e1 != null) {
      if (mounted) snack(context, e1);
      return;
    }
    final e2 = await widget.store.updateAdminName(admin.text);
    if (mounted) snack(context, e2 ?? 'School profile updated.');
  }

  Future<void> _erase() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _EraseDialog());
    if (ok != true || !mounted) return;
    // Close any pushed pages first so the sign-in screen is what you land on.
    Navigator.of(context).popUntil((r) => r.isFirst);
    final err = await widget.store.deleteSchool();
    if (err != null && mounted) snack(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return PageFrame(
      title: 'Settings',
      subtitle: 'School profile and workspace configuration',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionCard(
          title: 'General information',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: school, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'School name')),
            const SizedBox(height: 10),
            TextField(controller: admin, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Administrator name')),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: _saveProfile, icon: const Icon(Icons.save_rounded), label: const Text('Save changes'))),
          ]),
        ),
        SectionCard(
          title: 'Privacy',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: contact, decoration: const InputDecoration(labelText: 'Privacy contact (email or phone)', helperText: 'Shown in the privacy notice for data requests.')),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                onPressed: () async {
                  await store.setPrivacyContact(contact.text);
                  if (context.mounted) snack(context, 'Privacy contact saved.');
                },
                child: const Text('Save'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PrivacyPage(store: store))),
                icon: const Icon(Icons.privacy_tip_outlined),
                label: const Text('View privacy notice'),
              ),
            ]),
          ]),
        ),
        SectionCard(title: 'Appearance', child: ThemePicker(store: store)),
        SectionCard(
          title: 'Security',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${store.accounts.length} login accounts (${store.teachers.length} teachers, ${store.accounts.where((a) => a.role == Role.parent).length} parents). '
                'Reset a teacher’s or parent’s password from their profile page. Forgotten passwords can be reset by email from the sign-in screen.',
                style: TextStyle(color: mutedText(context))),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => showFormSheet<void>(context, title: 'Change password', builder: (_) => ChangePasswordForm(store: store)),
              icon: const Icon(Icons.lock_reset_rounded),
              label: const Text('Change my password'),
            ),
          ]),
        ),
        SectionCard(
          title: 'Data and backups',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Records are stored in your school’s Supabase database and shared with every signed-in teacher and parent. '
                'Backups and point-in-time recovery are managed in the Supabase dashboard.',
                style: TextStyle(color: mutedText(context))),
            const SizedBox(height: 10),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              onPressed: _erase,
              icon: const Icon(Icons.delete_forever_rounded),
              label: const Text('Delete this school and all its data'),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _EraseDialog extends StatefulWidget {
  const _EraseDialog();

  @override
  State<_EraseDialog> createState() => _EraseDialogState();
}

class _EraseDialogState extends State<_EraseDialog> {
  final c = TextEditingController();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Delete the school?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('This permanently deletes the school, every learner record, mark and attendance entry, and every teacher, parent and staff login. It cannot be undone.'),
          const SizedBox(height: 12),
          TextField(controller: c, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Type DELETE to confirm')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: c.text.trim() == 'DELETE' ? () => Navigator.pop(context, true) : null,
            child: const Text('Delete everything'),
          ),
        ],
      );
}
