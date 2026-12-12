import 'package:flutter/material.dart';

import '../grading.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../pdf_report.dart';
import 'report.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

// ============================================================== Attendance

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key, required this.store});
  final HubStore store;

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  DateTime date = _today();
  String className = 'Senior 1';
  Map<String, bool> draft = {};

  bool get _isTeacher => widget.store.current?.role == Role.teacher;

  @override
  void initState() {
    super.initState();
    final t = widget.store.teacherOf(widget.store.current!);
    if (_isTeacher && t != null) {
      className = t.className;
    } else if (widget.store.students.isNotEmpty) {
      className = widget.store.students.first.className;
    }
    _load();
  }

  List<Student> get roster => widget.store.studentsOfClass(className)..sort((a, b) => a.name.compareTo(b.name));

  void _load() {
    draft = {for (final s in roster) s.id: widget.store.attendanceOf(date, s.id) ?? true};
  }

  bool get _saved => roster.isNotEmpty && roster.every((s) => widget.store.attendanceOf(date, s.id) != null);

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: _today());
    if (d != null) {
      setState(() {
        date = d;
        _load();
      });
    }
  }

  Future<void> _submit() async {
    final err = await widget.store.submitAttendance(date, {for (final s in roster) s.id: draft[s.id] ?? true});
    if (mounted) snack(context, err ?? 'Attendance saved for ${roster.length} learners.');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final r = roster;
    final presentCount = r.where((s) => draft[s.id] ?? true).length;

    if (_isTeacher && store.teacherOf(store.current!) == null) {
      return const PageFrame(title: 'Attendance', child: EmptyState('No class is assigned to you yet. Ask the administrator.', icon: Icons.class_outlined));
    }

    return PageFrame(
      title: 'Attendance',
      subtitle: 'Mark learners present or absent',
      child: Column(children: [
        AppCard(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            IconButton(
              onPressed: () => setState(() {
                date = date.subtract(const Duration(days: 1));
                _load();
              }),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: InkWell(
                onTap: _pickDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    Text(fmtDate(date), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(date == _today() ? 'Today' : shortDay(date), style: TextStyle(fontSize: 11, color: mutedText(context))),
                  ]),
                ),
              ),
            ),
            IconButton(
              onPressed: date.isBefore(_today())
                  ? () => setState(() {
                        date = date.add(const Duration(days: 1));
                        _load();
                      })
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
        if (!_isTeacher)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: ClassDropdown(
              value: className,
              onChanged: (v) => setState(() {
                className = v ?? className;
                _load();
              }),
            ),
          )
        else
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: StatusChip(className, brandBlue))),
        if (r.isEmpty)
          const EmptyState('No learners in this class yet.', icon: Icons.groups_outlined)
        else ...[
          Row(children: [
            StatusChip('$presentCount present', const Color(0xFF1FA463)),
            const SizedBox(width: 8),
            StatusChip('${r.length - presentCount} absent', const Color(0xFFE5484D)),
            const Spacer(),
            StatusChip(_saved ? 'Saved' : 'Not submitted', _saved ? brandBlue : Colors.grey),
            TextButton(
              onPressed: () => setState(() {
                for (final s in r) {
                  draft[s.id] = true;
                }
              }),
              child: const Text('All present'),
            ),
          ]),
          for (final s in r)
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: draft[s.id] ?? true,
                onChanged: (v) => setState(() => draft[s.id] = v),
                secondary: Avatar(s.name, radius: 18),
                title: Text(s.name),
                subtitle: Text((draft[s.id] ?? true) ? 'Present' : 'Absent',
                    style: TextStyle(color: (draft[s.id] ?? true) ? const Color(0xFF1FA463) : const Color(0xFFE5484D), fontSize: 12)),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.check_rounded), label: const Text('Submit attendance')),
          ),
        ],
      ]),
    );
  }
}

// ================================================================ Results

/// Enter marks subject by subject, and see the class ranked automatically.
class ResultsPage extends StatefulWidget {
  const ResultsPage({super.key, required this.store});
  final HubStore store;

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  String? examId;
  String className = 'Senior 1';
  String? subject;
  int view = 0; // 0 = enter marks, 1 = class results

  bool get _isTeacher => widget.store.current?.role == Role.teacher;

  @override
  void initState() {
    super.initState();
    final store = widget.store;
    final t = store.teacherOf(store.current!);
    if (_isTeacher && t != null) {
      className = t.className;
      subject = t.subject;
    } else if (store.students.isNotEmpty) {
      className = store.students.first.className;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    if (store.exams.isEmpty) {
      return const PageFrame(title: 'Results / Marks', child: EmptyState('Create an exam first (Exams tab), then enter marks here.', icon: Icons.assignment_outlined));
    }
    if (_isTeacher && store.teacherOf(store.current!) == null) {
      return const PageFrame(title: 'Results / Marks', child: EmptyState('No class is assigned to you yet. Ask the administrator.', icon: Icons.class_outlined));
    }
    final exam = store.exams.firstWhere((e) => e.id == examId, orElse: () => store.exams.first);
    final scheme = store.schemeForClass(className);
    final subjects = store.subjectsForClass(className);
    final subj = subjects.contains(subject) ? subject : (subjects.isEmpty ? null : subjects.first);
    final learners = store.studentsOfClass(className)..sort((a, b) => a.name.compareTo(b.name));

    return PageFrame(
      title: 'Results / Marks',
      subtitle: '${scheme.name} • each subject out of ${fmtNum(scheme.outOf)}',
      child: Column(children: [
        DropdownButtonFormField<String>(
          value: store.viewTerm,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Term (for combined results)'),
          items: [
            DropdownMenuItem(value: '', child: Text('Current term (${store.termLabel(store.currentTermId)})')),
            const DropdownMenuItem(value: 'all', child: Text('All terms')),
            for (final t in store.terms) DropdownMenuItem(value: t.id, child: Text(t.name)),
          ],
          onChanged: (v) => store.setViewTerm(v ?? ''),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: exam.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Exam'),
          items: [for (final e in store.exams) DropdownMenuItem(value: e.id, child: Text(e.name))],
          onChanged: (v) => setState(() => examId = v),
        ),
        const SizedBox(height: 10),
        if (!_isTeacher)
          ClassDropdown(value: className, onChanged: (v) => setState(() => className = v ?? className))
        else
          Align(alignment: Alignment.centerLeft, child: StatusChip(className, brandBlue)),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, icon: Icon(Icons.edit_note_rounded), label: Text('Enter marks')),
              ButtonSegment(value: 1, icon: Icon(Icons.emoji_events_outlined), label: Text('Class results')),
            ],
            selected: {view},
            onSelectionChanged: (v) => setState(() => view = v.first),
          ),
        ),
        const SizedBox(height: 10),
        if (learners.isEmpty)
          const EmptyState('No learners in this class yet.', icon: Icons.groups_outlined)
        else if (subj == null)
          const EmptyState('No subjects are set for this level. Add them under Grading.', icon: Icons.menu_book_outlined)
        else if (view == 0)
          ..._entry(context, exam, scheme, subjects, subj, learners)
        else
          ..._ranking(context, exam, learners),
      ]),
    );
  }

  List<Widget> _entry(BuildContext context, Exam exam, GradingScheme scheme, List<String> subjects, String subj, List<Student> learners) {
    final store = widget.store;
    final entered = [for (final s in learners) store.scoreOf(exam.id, s.id, subj)].whereType<double>().toList();
    final avg = entered.isEmpty ? null : entered.map(scheme.pct).reduce((a, b) => a + b) / entered.length;
    return [
      DropdownButtonFormField<String>(
        value: subj,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Subject'),
        items: [for (final s in subjects) DropdownMenuItem(value: s, child: Text(s))],
        onChanged: (v) => setState(() => subject = v),
      ),
      const SizedBox(height: 10),
      Row(children: [
        StatusChip('${entered.length}/${learners.length} entered', brandBlue),
        const SizedBox(width: 8),
        if (avg != null) StatusChip('Class average ${fmtNum(avg)}%', const Color(0xFFE59A12)),
      ]),
      const SizedBox(height: 6),
      for (final s in learners)
        Builder(builder: (_) {
          final m = store.scoreOf(exam.id, s.id, subj);
          final band = m == null ? null : scheme.bandFor(scheme.pct(m));
          return AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => showDialog<void>(context: context, builder: (_) => _MarkDialog(store: store, exam: exam, student: s, subject: subj, scheme: scheme)),
            child: Row(children: [
              Avatar(s.name, radius: 18),
              const SizedBox(width: 12),
              Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600))),
              if (m == null)
                const StatusChip('Enter mark', Colors.grey)
              else ...[
                Text('${fmtNum(m)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                Text(' / ${fmtNum(scheme.outOf)}', style: TextStyle(fontSize: 11, color: mutedText(context))),
                const SizedBox(width: 8),
                StatusChip(band!.grade, gradeColor(scheme, band)),
              ],
            ]),
          );
        }),
    ];
  }

  List<Widget> _ranking(BuildContext context, Exam exam, List<Student> learners) {
    final store = widget.store;
    final rows = [for (final s in learners) (s, store.report(s, examId: exam.id))]
      ..sort((a, b) {
        final x = a.$2.average, y = b.$2.average;
        if (x == null && y == null) return a.$1.name.compareTo(b.$1.name);
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    final done = rows.where((r) => r.$2.average != null).toList();
    final classAvg = done.isEmpty ? null : done.map((r) => r.$2.average!).reduce((a, b) => a + b) / done.length;
    return [
      Row(children: [
        StatusChip('${done.length}/${rows.length} have marks', brandBlue),
        const SizedBox(width: 8),
        if (classAvg != null) StatusChip('Class average ${fmtNum(classAvg)}%', const Color(0xFFE59A12)),
      ]),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: done.isEmpty ? null : () => printReports(store, [for (final r in rows) r.$1], examId: exam.id, name: 'Report cards - ${learners.first.className} - ${exam.name}'),
        icon: const Icon(Icons.print_rounded),
        label: const Text('Print all report cards for this class'),
      ),
      const SizedBox(height: 6),
      for (final r in rows)
        AppCard(
          padding: const EdgeInsets.all(12),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReportCardPage(store: store, student: r.$1))),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint(brandBlue, .12), shape: BoxShape.circle),
              child: Text(r.$2.position == null ? '–' : '${r.$2.position}', style: const TextStyle(fontWeight: FontWeight.w700, color: brandBlue)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.$1.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  r.$2.average == null ? 'No marks yet' : 'Average ${fmtNum(r.$2.average!)}% • Total ${fmtNum(r.$2.total!)}/${fmtNum(r.$2.totalOutOf)}',
                  style: TextStyle(fontSize: 12, color: mutedText(context)),
                ),
              ]),
            ),
            if (r.$2.overall != null) ...[
              StatusChip(r.$2.overall!.grade, gradeColor(r.$2.scheme, r.$2.overall)),
              const SizedBox(width: 6),
              StatusChip('${r.$2.points} pt', Colors.grey),
            ],
            const Icon(Icons.chevron_right),
          ]),
        ),
    ];
  }
}

class _MarkDialog extends StatefulWidget {
  const _MarkDialog({required this.store, required this.exam, required this.student, required this.subject, required this.scheme});
  final HubStore store;
  final Exam exam;
  final Student student;
  final String subject;
  final GradingScheme scheme;

  @override
  State<_MarkDialog> createState() => _MarkDialogState();
}

class _MarkDialogState extends State<_MarkDialog> {
  late final c = TextEditingController(text: _initial());
  String? error;

  String _initial() {
    final v = widget.store.scoreOf(widget.exam.id, widget.student.id, widget.subject);
    return v == null ? '' : fmtNum(v);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  double? get _value {
    final v = double.tryParse(c.text.trim());
    if (v == null || !v.isFinite || v < 0 || v > widget.scheme.outOf) return null;
    return v;
  }

  Future<void> _save() async {
    final v = _value;
    if (v == null) {
      setState(() => error = 'Enter a finite number from 0 to ${fmtNum(widget.scheme.outOf)}.');
      return;
    }
    final saveError = await widget.store.setScore(widget.exam.id, widget.student.id, widget.subject, v);
    if (!mounted) return;
    if (saveError != null) {
      setState(() => error = saveError);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    final band = v == null ? null : widget.scheme.bandFor(widget.scheme.pct(v));
    return AlertDialog(
      title: Text(widget.student.name),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${widget.subject} • ${widget.exam.name}', style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Mark out of ${fmtNum(widget.scheme.outOf)}', errorText: error),
          onChanged: (_) => setState(() => error = null),
          onSubmitted: (_) => _save(),
        ),
        if (band != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            StatusChip(band.grade, gradeColor(widget.scheme, band)),
            const SizedBox(width: 8),
            Text('${fmtNum(widget.scheme.pct(v!))}%${band.remark.isEmpty ? '' : ' • ${band.remark}'}', style: const TextStyle(fontSize: 12)),
          ]),
        ],
      ]),
      actions: [
        if (widget.store.scoreOf(widget.exam.id, widget.student.id, widget.subject) != null)
          TextButton(
            onPressed: () async {
              final clearError = await widget.store.setScore(widget.exam.id, widget.student.id, widget.subject, null);
              if (!context.mounted) return;
              if (clearError != null) {
                setState(() => error = clearError);
                return;
              }
              Navigator.pop(context);
            },
            child: const Text('Clear'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

// ================================================================== Exams

class ExamsPage extends StatelessWidget {
  const ExamsPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final list = List.of(store.exams)..sort((a, b) => b.date.compareTo(a.date));
    return PageFrame(
      title: 'Exams',
      subtitle: 'Create and manage examinations',
      action: FilledButton.icon(
        onPressed: () => showFormSheet<void>(context, title: 'New exam', builder: (_) => _ExamForm(store: store)),
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      child: Column(children: [
        if (list.isEmpty) const EmptyState('No exams yet. Tap New to schedule one.', icon: Icons.assignment_outlined),
        for (final e in list)
          Builder(builder: (_) {
            final upcoming = !e.date.isBefore(_today());
            final entered = store.marks.keys.where((k) => k.startsWith('${e.id}|')).length;
            return AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: tint(brandBlue, .12), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.assignment_rounded, color: brandBlue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${fmtDate(e.date)} • weight ${fmtNum(e.weight)} • ${store.termLabel(e.termId)} • $entered marks entered', style: TextStyle(fontSize: 12, color: mutedText(context))),
                  ]),
                ),
                StatusChip(upcoming ? 'Upcoming' : 'Done', upcoming ? const Color(0xFFE59A12) : const Color(0xFF1FA463)),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, 'Delete exam', 'Delete "${e.name}" and all marks entered for it?')) {
                      await store.deleteExam(e);
                    }
                  },
                ),
              ]),
            );
          }),
      ]),
    );
  }
}

class _ExamForm extends StatefulWidget {
  const _ExamForm({required this.store});
  final HubStore store;

  @override
  State<_ExamForm> createState() => _ExamFormState();
}

class _ExamFormState extends State<_ExamForm> {
  final name = TextEditingController();
  final weight = TextEditingController(text: '100');
  DateTime date = _today();
  String? error;

  @override
  void dispose() {
    name.dispose();
    weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Exam name', hintText: 'e.g. End of Term Examinations')),
        const SizedBox(height: 10),
        TextField(
          controller: weight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Weight', helperText: 'Used when exams are combined, e.g. 40 for mid-term and 60 for end of term.'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (d != null) setState(() => date = d);
          },
          icon: const Icon(Icons.event),
          label: Text(fmtDate(date)),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            if (name.text.trim().isEmpty) {
              setState(() => error = 'Enter the exam name.');
              return;
            }
            final w = double.tryParse(weight.text.trim());
            if (w == null || !w.isFinite || w <= 0) {
              setState(() => error = 'Enter a finite weight greater than 0.');
              return;
            }
            await widget.store.addExam(name.text, date, weight: w);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save exam'),
        ),
      ]);
}

// ============================================================== Timetable

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key, required this.store});
  final HubStore store;

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  String className = 'Senior 1';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return PageFrame(
      title: 'Timetable',
      subtitle: 'Weekly lesson plan per class',
      action: FilledButton.icon(
        onPressed: () => showFormSheet<void>(context, title: 'Add lesson', builder: (_) => _SlotForm(store: store, className: className)),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      child: Column(children: [
        ClassDropdown(value: className, onChanged: (v) => setState(() => className = v ?? className)),
        const SizedBox(height: 8),
        for (final day in kDays)
          Builder(builder: (_) {
            final list = store.slots.where((s) => s.className == className && s.day == day).toList()..sort((a, b) => a.start.compareTo(b.start));
            return SectionCard(
              title: day,
              child: list.isEmpty
                  ? Text('No lessons', style: TextStyle(color: mutedText(context)))
                  : Column(children: [
                      for (final s in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.schedule_rounded, color: brandBlue),
                          title: Text(s.subject, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${s.start} – ${s.end}${s.teacher.isEmpty ? '' : ' • ${s.teacher}'}'),
                          trailing: IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => store.deleteSlot(s)),
                        ),
                    ]),
            );
          }),
      ]),
    );
  }
}

class _SlotForm extends StatefulWidget {
  const _SlotForm({required this.store, required this.className});
  final HubStore store;
  final String className;

  @override
  State<_SlotForm> createState() => _SlotFormState();
}

class _SlotFormState extends State<_SlotForm> {
  final subject = TextEditingController();
  String day = kDays.first;
  TimeOfDay start = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay end = const TimeOfDay(hour: 9, minute: 0);
  String teacher = '';
  String? error;

  @override
  void dispose() {
    subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.className, style: TextStyle(color: mutedText(context))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: day,
          decoration: const InputDecoration(labelText: 'Day'),
          items: [for (final d in kDays) DropdownMenuItem(value: d, child: Text(d))],
          onChanged: (v) => setState(() => day = v ?? day),
        ),
        const SizedBox(height: 10),
        TextField(controller: subject, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Subject')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: start);
                if (t != null) setState(() => start = t);
              },
              child: Text('Start ${_hhmm(start)}'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: end);
                if (t != null) setState(() => end = t);
              },
              child: Text('End ${_hhmm(end)}'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: teacher,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Teacher (optional)'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Not assigned')),
            for (final n in widget.store.teachers.map((t) => t.name).toSet()) DropdownMenuItem(value: n, child: Text(n)),
          ],
          onChanged: (v) => setState(() => teacher = v ?? ''),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            if (subject.text.trim().isEmpty) {
              setState(() => error = 'Enter the subject.');
              return;
            }
            if (_hhmm(end).compareTo(_hhmm(start)) <= 0) {
              setState(() => error = 'End time must be after the start time.');
              return;
            }
            await widget.store.addSlot(Slot(
              id: widget.store.newId(),
              className: widget.className,
              day: day,
              start: _hhmm(start),
              end: _hhmm(end),
              subject: subject.text.trim(),
              teacher: teacher,
            ));
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save lesson'),
        ),
      ]);
}

// ================================================================ Calendar

class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) {
    final items = <({String title, DateTime date, CalEvent? event})>[
      for (final e in store.events) (title: e.title, date: e.date, event: e),
      for (final x in store.exams) (title: x.name, date: x.date, event: null),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final today = _today();
    final upcoming = items.where((i) => !i.date.isBefore(today)).toList();
    final past = items.where((i) => i.date.isBefore(today)).toList().reversed.toList();

    Widget tile(({String title, DateTime date, CalEvent? event}) i, {bool faded = false}) => AppCard(
          padding: const EdgeInsets.all(12),
          child: Opacity(
            opacity: faded ? .55 : 1,
            child: Row(children: [
              Container(
                width: 50,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(gradient: faded ? null : brandGradient, color: faded ? tint(Colors.grey, .3) : null, borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  Text(i.date.day.toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18)),
                  Text(fmtDate(i.date).substring(3, 6).toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 10)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(i.event == null ? 'Examination' : 'School event', style: TextStyle(fontSize: 12, color: mutedText(context))),
                ]),
              ),
              if (i.event != null && store.current?.role.isAdminLike == true)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, 'Delete event', 'Delete "${i.title}"?')) await store.deleteEvent(i.event!);
                  },
                ),
            ]),
          ),
        );

    return PageFrame(
      title: 'School Calendar',
      subtitle: 'Important dates and events',
      action: FilledButton.icon(
        onPressed: () => showFormSheet<void>(context, title: 'New event', builder: (_) => _EventForm(store: store)),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) const EmptyState('No events yet. Tap Add to schedule one.', icon: Icons.event_outlined),
        if (upcoming.isNotEmpty) const Padding(padding: EdgeInsets.only(bottom: 4), child: FieldLabel('Upcoming')),
        for (final i in upcoming) tile(i),
        if (past.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: FieldLabel('Past')),
        for (final i in past) tile(i, faded: true),
      ]),
    );
  }
}

class _EventForm extends StatefulWidget {
  const _EventForm({required this.store});
  final HubStore store;

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  final title = TextEditingController();
  DateTime date = _today();
  String? error;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Event title')),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (d != null) setState(() => date = d);
          },
          icon: const Icon(Icons.event),
          label: Text(fmtDate(date)),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            if (title.text.trim().isEmpty) {
              setState(() => error = 'Enter the event title.');
              return;
            }
            await widget.store.addEvent(title.text, date);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save event'),
        ),
      ]);
}
