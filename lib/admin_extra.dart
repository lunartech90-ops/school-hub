import 'package:flutter/material.dart';

import '../export.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const _amber = Color(0xFFE59A12);
const _red = Color(0xFFE5484D);
const _green = Color(0xFF1FA463);

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

// ============================================================== activity log

class ActivityLogPage extends StatefulWidget {
  const ActivityLogPage({super.key, required this.store});
  final HubStore store;

  @override
  State<ActivityLogPage> createState() => _ActivityLogPageState();
}

class _ActivityLogPageState extends State<ActivityLogPage> {
  String kind = 'all';

  static const _kinds = <String, ({String label, IconData icon, Color color})>{
    'academic': (label: 'Academic', icon: Icons.school_rounded, color: brandBlue),
    'people': (label: 'People', icon: Icons.groups_rounded, color: brandPurple),
    'comms': (label: 'Notices', icon: Icons.campaign_rounded, color: _amber),
    'security': (label: 'Security', icon: Icons.lock_rounded, color: _red),
    'data': (label: 'Data', icon: Icons.storage_rounded, color: _green),
  };

  @override
  Widget build(BuildContext context) {
    final all = widget.store.logs;
    final list = all.where((l) => kind == 'all' || l.kind == kind).take(250).toList();
    return PageFrame(
      title: 'Activity log',
      subtitle: 'Who did what, and when · ${all.length} entries kept',
      child: Column(children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            ChoiceChip(label: const Text('All'), selected: kind == 'all', onSelected: (_) => setState(() => kind = 'all')),
            for (final e in _kinds.entries)
              ChoiceChip(label: Text(e.value.label), selected: kind == e.key, onSelected: (_) => setState(() => kind = e.key)),
          ]),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty) const EmptyState('Nothing recorded yet.', icon: Icons.history_rounded),
        for (final l in list)
          Builder(builder: (_) {
            final k = _kinds[l.kind] ?? _kinds['academic']!;
            return AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: tint(k.color, .14), borderRadius: BorderRadius.circular(12)),
                  child: Icon(k.icon, color: k.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.action, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (l.detail.isNotEmpty) Text(l.detail, style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 2),
                    Text('${l.who}${l.role.isEmpty ? '' : ' (${l.role})'} · ${fmtDate(l.at)} ${_hm(l.at)}', style: TextStyle(fontSize: 11, color: mutedText(context))),
                  ]),
                ),
              ]),
            );
          }),
      ]),
    );
  }
}

// ================================================================ notifications

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.store});
  final HubStore store;

  static IconData _icon(String k) {
    switch (k) {
      case 'attendance':
        return Icons.fact_check_rounded;
      case 'results':
        return Icons.grade_rounded;
      case 'promotion':
        return Icons.trending_up_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          actions: [TextButton(onPressed: () => store.markAllRead(), child: const Text('Mark all read'))],
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final list = store.myNotifs;
            return PageFrame(
              title: '',
              child: Column(children: [
                if (list.isEmpty) const EmptyState('You are all caught up.', icon: Icons.notifications_none_rounded),
                for (final n in list.take(100))
                  AppCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => store.markRead(n),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: tint(brandBlue, n.read ? .08 : .18), borderRadius: BorderRadius.circular(12)),
                        child: Icon(_icon(n.kind), color: brandBlue, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.w800)),
                          Text(n.body, style: const TextStyle(fontSize: 13)),
                          Text('${fmtDate(n.at)} ${_hm(n.at)}', style: TextStyle(fontSize: 11, color: mutedText(context))),
                        ]),
                      ),
                      if (!n.read) Container(width: 9, height: 9, margin: const EdgeInsets.only(top: 6), decoration: const BoxDecoration(color: brandBlue, shape: BoxShape.circle)),
                    ]),
                  ),
              ]),
            );
          },
        ),
      );
}

// ===================================================================== staff

class StaffPage extends StatelessWidget {
  const StaffPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final list = store.staffAccounts;
    return PageFrame(
      title: 'Staff roles',
      subtitle: 'Deputy heads manage academics; registrars manage learner records',
      action: FilledButton.icon(
        onPressed: () => showFormSheet<void>(context, title: 'Add staff login', builder: (_) => _StaffForm(store: store, host: context)),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      child: Column(children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('What each role can do', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _perm(context, 'Deputy head', 'Everything the administrator does except staff logins, restoring backups and erasing data.'),
            _perm(context, 'Registrar', 'Register and edit learners, post announcements, manage the calendar, export lists. No marks, grading or deleting.'),
          ]),
        ),
        if (list.isEmpty) const EmptyState('No staff logins yet.', icon: Icons.badge_outlined),
        for (final a in list)
          AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => showFormSheet<void>(context, title: a.name, builder: (_) => _StaffDetail(store: store, account: a, host: context)),
            child: Row(children: [
              Avatar(a.name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(a.email, style: TextStyle(fontSize: 12, color: mutedText(context))),
                ]),
              ),
              StatusChip(a.role.label, a.role == Role.deputy ? brandPurple : brandBlue),
            ]),
          ),
      ]),
    );
  }

  Widget _perm(BuildContext c, String role, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$role: ', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: text, style: TextStyle(color: mutedText(c))),
        ])),
      );
}

class _StaffDetail extends StatelessWidget {
  const _StaffDetail({required this.store, required this.account, required this.host});
  final HubStore store;
  final Account account;
  final BuildContext host;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, children: [StatusChip(account.role.label, brandBlue)]),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.mail_outline, color: brandBlue), title: Text(account.email)),
        OutlinedButton.icon(
          onPressed: () async {
            final pw = await store.resetPassword(account);
            if (!context.mounted) return;
            Navigator.pop(context);
            if (pw != null && host.mounted) showCredentials(host, who: account.name, email: account.email, password: pw);
          },
          icon: const Icon(Icons.lock_reset),
          label: const Text('Reset login'),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
          onPressed: () async {
            final ok = await confirm(context, 'Delete login', 'Delete ${account.name}\'s login?');
            if (!ok) return;
            await store.deleteStaff(account);
            if (context.mounted) Navigator.pop(context);
          },
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete login'),
        ),
      ]);
}

class _StaffForm extends StatefulWidget {
  const _StaffForm({required this.store, required this.host});
  final HubStore store;
  final BuildContext host;

  @override
  State<_StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<_StaffForm> {
  final name = TextEditingController();
  final email = TextEditingController();
  Role role = Role.deputy;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name')),
        const SizedBox(height: 10),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (used to sign in)')),
        const SizedBox(height: 10),
        DropdownButtonFormField<Role>(
          value: role,
          decoration: const InputDecoration(labelText: 'Role'),
          items: const [
            DropdownMenuItem(value: Role.deputy, child: Text('Deputy head')),
            DropdownMenuItem(value: Role.registrar, child: Text('Registrar')),
          ],
          onChanged: (v) => setState(() => role = v ?? role),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            final r = await widget.store.addStaff(name.text, email.text, role);
            if (!mounted) return;
            if (r.error != null) {
              setState(() => error = r.error);
              return;
            }
            final host = widget.host;
            Navigator.pop(context);
            if (r.tempPassword != null && host.mounted) {
              showCredentials(host, who: name.text.trim(), email: email.text.trim().toLowerCase(), password: r.tempPassword!);
            }
          },
          child: const Text('Create login'),
        ),
      ]);
}

// ============================================================ terms and years

class TermsPage extends StatelessWidget {
  const TermsPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final years = (store.terms.map((t) => t.year).toSet().toList()..sort((a, b) => b.compareTo(a)));
    final cur = store.currentTerm;
    return PageFrame(
      title: 'Terms & years',
      subtitle: 'New exams join the current term; results follow the term you choose',
      action: OutlinedButton.icon(
        onPressed: () async {
          final next = (years.isEmpty ? DateTime.now().year : years.first) + 1;
          final err = await store.addYear(next);
          if (context.mounted) snack(context, err ?? 'Added $next. Edit the dates if they differ.');
        },
        icon: const Icon(Icons.add),
        label: const Text('Add year'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HeroBanner(title: cur == null ? 'No current term' : cur.name, subtitle: cur == null ? 'Add a year to begin' : '${fmtDate(cur.start)} to ${fmtDate(cur.end)}'),
        const SizedBox(height: 10),
        for (final y in years)
          SectionCard(
            title: '$y',
            child: Column(children: [
              for (final t in store.terms.where((t) => t.year == y))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(t.id == store.currentTermId ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: brandBlue),
                  title: Text('Term ${t.number}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${fmtDate(t.start)} to ${fmtDate(t.end)}'),
                  trailing: t.id == store.currentTermId
                      ? const StatusChip('Current', _green)
                      : TextButton(onPressed: () => store.setCurrentTerm(t.id), child: const Text('Set current')),
                  onTap: () => showFormSheet<void>(context, title: t.name, builder: (_) => _TermEdit(store: store, term: t)),
                ),
            ]),
          ),
        AppCard(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PromotionPage(store: store))),
          child: const Row(children: [
            Icon(Icons.trending_up_rounded, color: brandBlue),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Year-end promotion', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('Move classes up, repeat or graduate learners (can be undone)', style: TextStyle(fontSize: 12)),
              ]),
            ),
            Icon(Icons.chevron_right),
          ]),
        ),
      ]),
    );
  }
}

class _TermEdit extends StatefulWidget {
  const _TermEdit({required this.store, required this.term});
  final HubStore store;
  final TermInfo term;

  @override
  State<_TermEdit> createState() => _TermEditState();
}

class _TermEditState extends State<_TermEdit> {
  late DateTime start = widget.term.start;
  late DateTime end = widget.term.end;
  String? error;

  Future<DateTime?> _pick(DateTime initial) => showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime(2100));

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final d = await _pick(start);
            if (d != null) setState(() => start = d);
          },
          icon: const Icon(Icons.event),
          label: Text('Starts ${fmtDate(start)}'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final d = await _pick(end);
            if (d != null) setState(() => end = d);
          },
          icon: const Icon(Icons.event_available),
          label: Text('Ends ${fmtDate(end)}'),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            if (!end.isAfter(start)) {
              setState(() => error = 'The end date must be after the start date.');
              return;
            }
            widget.term.start = start;
            widget.term.end = end;
            await widget.store.saveTerms();
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save dates'),
        ),
      ]);
}

// ================================================================== promotion

class PromotionPage extends StatefulWidget {
  const PromotionPage({super.key, required this.store});
  final HubStore store;

  @override
  State<PromotionPage> createState() => _PromotionPageState();
}

class _PromotionPageState extends State<PromotionPage> {
  late final Map<String, String> plan = widget.store.defaultPromotionPlan();
  final Map<String, String> overrides = {};

  String _target(Student s) => overrides[s.id] ?? plan[s.className] ?? s.className;

  Future<void> _backup() async {
    final store = widget.store;
    final stamp = dateKey(DateTime.now());
    await shareTextFile('SchoolHub-export-$stamp.json', store.exportBackupJson(), mime: 'application/json');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final students = store.students;
    var up = 0, stay = 0, leave = 0;
    for (final s in students) {
      final t = _target(s);
      if (t == s.className) {
        stay++;
      } else if (t == HubStore.graduated) {
        leave++;
      } else {
        up++;
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Year-end promotion')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => PageFrame(
          title: '',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Before you start', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Finish entering marks and print report cards first. Then save an export. Promotion changes every learner\'s class, and you can undo the last promotion from this page.', style: TextStyle(color: mutedText(context))),
                const SizedBox(height: 10),
                OutlinedButton.icon(onPressed: _backup, icon: const Icon(Icons.save_alt_rounded), label: const Text('Save an export now')),
              ]),
            ),
            SectionCard(
              title: 'Where does each class go?',
              child: Column(children: [
                for (final c in kClasses)
                  Builder(builder: (_) {
                    final n = store.studentsOfClass(c).length;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(flex: 4, child: Text('$c ($n)', style: const TextStyle(fontWeight: FontWeight.w600))),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: DropdownButton<String>(
                            value: plan[c],
                            isExpanded: true,
                            underline: const SizedBox.shrink(),
                            items: [
                              const DropdownMenuItem(value: HubStore.graduated, child: Text('Graduates / leaves')),
                              for (final k in kClasses) DropdownMenuItem(value: k, child: Text(k == c ? '$k (repeat all)' : k)),
                            ],
                            onChanged: (v) => setState(() => plan[c] = v ?? c),
                          ),
                        ),
                      ]),
                    );
                  }),
              ]),
            ),
            AppCard(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                title: const Text('Individual exceptions', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${overrides.length} set · repeat a class or let someone leave', style: const TextStyle(fontSize: 12)),
                shape: const Border(),
                collapsedShape: const Border(),
                children: [
                  for (final s in students)
                    ListTile(
                      dense: true,
                      title: Text(s.name),
                      subtitle: Text(s.className),
                      trailing: DropdownButton<String>(
                        value: overrides[s.id] == null ? 'plan' : (overrides[s.id] == s.className ? 'repeat' : 'leave'),
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'plan', child: Text('Follow class plan')),
                          DropdownMenuItem(value: 'repeat', child: Text('Repeat class')),
                          DropdownMenuItem(value: 'leave', child: Text('Leaves school')),
                        ],
                        onChanged: (v) => setState(() {
                          if (v == 'repeat') overrides[s.id] = s.className;
                          if (v == 'leave') overrides[s.id] = HubStore.graduated;
                          if (v == 'plan') overrides.remove(s.id);
                        }),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [StatusChip('$up move up', brandBlue), StatusChip('$stay stay', _amber), StatusChip('$leave leave', _red)]),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: (up + leave) == 0
                  ? null
                  : () async {
                      final ok = await confirm(context, 'Promote learners', '$up will move up and $leave will leave the school. Continue?', action: 'Promote');
                      if (!ok) return;
                      final n = await store.runPromotion(plan, overrides);
                      if (!context.mounted) return;
                      overrides.clear();
                      snack(context, '$n learners moved. You can undo this from this page.');
                    },
              icon: const Icon(Icons.trending_up_rounded),
              label: Text('Promote ${up + leave} learners'),
            ),
            if (store.lastPromotion.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await confirm(context, 'Undo promotion', 'Put ${store.lastPromotion.length} learners back where they were?', action: 'Undo');
                  if (!ok) return;
                  final err = await store.undoPromotion();
                  if (context.mounted) snack(context, err ?? 'Promotion undone.');
                },
                icon: const Icon(Icons.undo_rounded),
                label: Text('Undo last promotion (${store.lastPromotion.length} learners, ${store.lastPromotionAt == null ? '' : fmtDate(store.lastPromotionAt!)})'),
              ),
            ],
            const SizedBox(height: 8),
            Text('Learners who graduate are kept as alumni records (not shown in class lists). After promoting, add the next academic year under Terms & years and set its first term as current.',
                style: TextStyle(fontSize: 12, color: mutedText(context))),
          ]),
        ),
      ),
    );
  }
}

// ============================================================= data & backup

class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.store});
  final HubStore store;

  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  bool syncing = false;

  HubStore get store => widget.store;

  Future<void> _share(BuildContext context, String name, String content, {String mime = 'text/csv'}) async {
    try {
      await shareTextFile(name, content, mime: mime);
    } catch (_) {
      if (context.mounted) snack(context, 'Could not open the share sheet on this device.');
    }
  }

  Future<void> _sync() async {
    setState(() => syncing = true);
    await store.refresh();
    if (mounted) setState(() => syncing = false);
  }

  @override
  Widget build(BuildContext context) {
    final role = store.current!.role;
    final last = store.lastSyncedAt;
    return PageFrame(
      title: 'Data & export',
      subtitle: 'Export lists and keep an offline copy of your records',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionCard(
          title: 'Export to a spreadsheet (CSV)',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            ActionChip(avatar: const Icon(Icons.groups_rounded, size: 18), label: const Text('Students'), onPressed: () => _share(context, 'students.csv', studentsCsv(store))),
            ActionChip(avatar: const Icon(Icons.co_present_rounded, size: 18), label: const Text('Teachers'), onPressed: () => _share(context, 'teachers.csv', teachersCsv(store))),
            if (role.isAdminLike) ActionChip(avatar: const Icon(Icons.fact_check_rounded, size: 18), label: const Text('Attendance'), onPressed: () => _share(context, 'attendance.csv', attendanceCsv(store))),
            if (role.isAdminLike) ActionChip(avatar: const Icon(Icons.grade_rounded, size: 18), label: const Text('Results'), onPressed: () => _share(context, 'results.csv', resultsCsv(store))),
          ]),
        ),
        if (role.isAdminLike)
          SectionCard(
            title: 'Full export',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('A JSON copy of every learner, mark, attendance entry and setting you can see (the last 400 days of attendance). It contains personal data, so store it somewhere private.', style: TextStyle(color: mutedText(context))),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _share(context, 'SchoolHub-export-${dateKey(DateTime.now())}.json', store.exportBackupJson(), mime: 'application/json'),
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Create export'),
              ),
            ]),
          ),
        SectionCard(
          title: 'Live database',
          trailing: const StatusChip('Connected', _green),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Everyone signed in to ${store.school} works on the same records. Changes appear on other devices within about a minute, or straight away when they reopen the app.'
              '${last == null ? '' : '\nLast updated ${fmtDate(last)} ${_hm(last)}.'}',
              style: TextStyle(color: mutedText(context)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: syncing ? null : _sync,
              icon: const Icon(Icons.sync_rounded),
              label: Text(syncing ? 'Updating…' : 'Update now'),
            ),
            if (role == Role.admin) ...[
              const SizedBox(height: 8),
              Text('Backups and point-in-time recovery are handled by your Supabase project (Dashboard > Database > Backups).', style: TextStyle(fontSize: 12, color: mutedText(context))),
            ],
          ]),
        ),
      ]),
    );
  }
}

// ====================================================================== privacy

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final contact = store.privacyContact.isEmpty ? 'the school office' : store.privacyContact;
    final sections = <(String, String)>[
      ('Who we are', '${store.school} (“the school”) uses SchoolHub to run its records: learners, classes, attendance, marks, announcements and fees-free administration.'),
      ('What we keep', 'Learner name, class, admission number, parent or guardian name, email and phone, attendance, marks and grades, an optional photo, and notices. For staff and parents we keep a name, email and sign-in. We also keep an activity log of who changed what.'),
      ('Why we keep it', 'To run the school, keep learners safe, tell parents how their children are doing, and produce report cards. A learner photo is used only if the parent or guardian agreed.'),
      ('Who can see it', 'Administrators and deputy heads see school records. Registrars see learner lists and contacts. A teacher sees their own class. A parent sees only their own children. Nobody else.'),
      ('Where it is kept', 'In the school’s secure cloud database, hosted by Supabase, so authorised staff and parents can reach their records from their own devices.'),
      ('How long', 'While a learner is enrolled, and afterwards for the period the school or local law requires. Alumni records are kept separately from current class lists.'),
      ('Your rights', 'You can ask to see, correct or delete the information held about you or your child, and withdraw consent for a photo, by contacting $contact. Some records may have to be kept by law.'),
      ('How we protect it', 'Everyone signs in with their own account. Passwords are never readable. The database itself limits what each person can see or change, and the school’s database is backed up by its host. Exports should be kept private.'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy notice')),
      body: PageFrame(
        title: '',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final s in sections)
            SectionCard(title: s.$1, child: Text(s.$2)),
          Text('This is a plain-language template, not legal advice. The school should have it checked against the data-protection law that applies where it operates.',
              style: TextStyle(fontSize: 12, color: mutedText(context))),
        ]),
      ),
    );
  }
}

/// Shown before a teacher, parent or staff member can use the app for the first time.
class ConsentPage extends StatefulWidget {
  const ConsentPage({super.key, required this.store});
  final HubStore store;

  @override
  State<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<ConsentPage> {
  bool agreed = false;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final parent = store.current?.role == Role.parent;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Center(child: Logo(kind: LogoKind.full, height: 90)),
                const SizedBox(height: 14),
                Text('Before you continue', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(store.school, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context))),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _point(Icons.lock_outline, parent ? 'You will only see your own children’s records.' : 'You will only see the records your role needs.'),
                    _point(Icons.visibility_outlined, 'What you do in the app is recorded in an activity log.'),
                    _point(Icons.photo_camera_outlined, 'Learner photos are used only with a parent’s agreement.'),
                    _point(Icons.mail_outline, 'You can ask the school to see, correct or delete your data.'),
                  ]),
                ),
                TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PrivacyPage(store: store))), child: const Text('Read the full privacy notice')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: agreed,
                  onChanged: (v) => setState(() => agreed = v ?? false),
                  title: const Text('I have read and accept the privacy notice'),
                ),
                const SizedBox(height: 8),
                FilledButton(onPressed: agreed ? () => store.acceptPrivacy() : null, child: const Text('Continue')),
                TextButton(onPressed: () => store.logout(), child: const Text('Sign out')),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _point(IconData i, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, color: brandBlue, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(t)),
        ]),
      );
}
