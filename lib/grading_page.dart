import 'package:flutter/material.dart';

import '../grading.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const _levels = <String, ({String title, String range})>{
  'primary': (title: 'Primary classes', range: 'Baby Class to Primary 7'),
  'secondary': (title: 'Secondary classes', range: 'Senior 1 to Senior 6'),
};

/// Admin screen: choose the grading scheme and subjects for each level, and
/// create or edit schemes (including fully custom ones).
class GradingPage extends StatelessWidget {
  const GradingPage({super.key, required this.store});
  final HubStore store;

  Future<void> _addSubject(BuildContext context, String level) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add subject'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Subject name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Add')),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.trim().isEmpty) return;
    final err = await store.setSubjects(level, [...store.subjectsForClass(level == 'primary' ? 'Primary 1' : 'Senior 1'), name]);
    if (err != null && context.mounted) snack(context, err);
  }

  Future<void> _removeSubject(BuildContext context, String level, String subject) async {
    final current = store.subjectsForClass(level == 'primary' ? 'Primary 1' : 'Senior 1');
    if (current.length <= 1) {
      snack(context, 'Keep at least one subject.');
      return;
    }
    final ok = await confirm(context, 'Remove subject', 'Remove $subject from this level? Marks already entered are kept but will no longer count.', action: 'Remove');
    if (!ok) return;
    await store.setSubjects(level, [
      for (final s in current)
        if (s != subject) s,
    ]);
  }

  void _openEditor(BuildContext context, {GradingScheme? existing, bool duplicate = false}) {
    GradingScheme draft;
    if (existing == null) {
      draft = GradingScheme(
        id: store.newId(),
        name: '',
        outOf: 100,
        bands: [
          GradeBand(grade: 'A', min: 75, points: 4, remark: 'Excellent'),
          GradeBand(grade: 'B', min: 60, points: 3, remark: 'Good'),
          GradeBand(grade: 'C', min: 40, points: 2, remark: 'Fair'),
          GradeBand(grade: 'F', min: 0, points: 0, remark: 'Fail'),
        ],
      );
    } else if (duplicate) {
      draft = existing.copyWith(id: store.newId(), name: '${existing.name} (copy)');
    } else {
      draft = existing.copyWith();
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchemeEditorPage(store: store, scheme: draft, isNew: existing == null || duplicate)));
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Grading',
      subtitle: 'Marks scaling, grades and subjects for primary and secondary',
      action: FilledButton.icon(onPressed: () => _openEditor(context), icon: const Icon(Icons.add), label: const Text('New scheme')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final entry in _levels.entries)
          Builder(builder: (_) {
            final level = entry.key;
            final sample = level == 'primary' ? 'Primary 1' : 'Senior 1';
            final scheme = store.schemeForClass(sample);
            final subjects = store.subjectsForClass(sample);
            return SectionCard(
              title: entry.value.title,
              trailing: Text(entry.value.range, style: TextStyle(fontSize: 11, color: mutedText(context))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DropdownButtonFormField<String>(
                  value: scheme.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Grading scheme'),
                  items: [for (final s in store.schemes) DropdownMenuItem(value: s.id, child: Text(s.name, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) {
                    if (v != null) store.assignScheme(level, v);
                  },
                ),
                const SizedBox(height: 6),
                Text('Each subject is marked out of ${fmtNum(scheme.outOf)} and scaled to a percentage.', style: TextStyle(fontSize: 12, color: mutedText(context))),
                const SizedBox(height: 12),
                const FieldLabel('Subjects'),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final s in subjects) InputChip(label: Text(s), onDeleted: () => _removeSubject(context, level, s)),
                  ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Add subject'), onPressed: () => _addSubject(context, level)),
                ]),
              ]),
            );
          }),
        SectionCard(
          title: 'Grading schemes',
          child: Column(children: [
            for (final s in store.schemes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          'Out of ${fmtNum(s.outOf)} • ${s.bands.length} grades • ${s.lowerPointsBetter ? 'lower points are better' : 'higher points are better'}',
                          style: TextStyle(fontSize: 11, color: mutedText(context)),
                        ),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') _openEditor(context, existing: s);
                        if (v == 'copy') _openEditor(context, existing: s, duplicate: true);
                        if (v == 'delete') {
                          final ok = await confirm(context, 'Delete scheme', 'Delete "${s.name}"?');
                          if (!ok) return;
                          final err = await store.deleteScheme(s);
                          if (err != null && context.mounted) snack(context, err);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'copy', child: Text('Duplicate')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final b in List.of(s.bands)..sort((a, b) => b.min.compareTo(a.min))) StatusChip('${b.grade}  ≥${fmtNum(b.min)}%', brandBlue),
                  ]),
                  const Divider(height: 22),
                ]),
              ),
          ]),
        ),
        SectionCard(
          title: 'How marks are calculated',
          child: Text(
            'Marks are scaled to a percentage using the scheme\'s "out of" value, then graded using that level\'s scheme. '
            'The report card adds up the subjects, averages them, gives the overall grade and works out the class position automatically. '
            'When several exams are combined, each counts by its weight, which you set when creating the exam.',
            style: TextStyle(color: mutedText(context)),
          ),
        ),
        TextButton.icon(
          onPressed: () async {
            final ok = await confirm(context, 'Reset grading', 'Restore the built-in primary and secondary schemes and subject lists? Custom schemes will be removed. Marks are kept.', action: 'Reset');
            if (ok) await store.resetGrading();
          },
          icon: const Icon(Icons.restore_rounded),
          label: const Text('Reset grading to defaults'),
        ),
      ]),
    );
  }
}

class _BandCtrl {
  _BandCtrl(GradeBand b)
      : grade = TextEditingController(text: b.grade),
        min = TextEditingController(text: fmtNum(b.min)),
        points = TextEditingController(text: b.points.toString()),
        remark = TextEditingController(text: b.remark);
  final TextEditingController grade, min, points, remark;

  void dispose() {
    grade.dispose();
    min.dispose();
    points.dispose();
    remark.dispose();
  }
}

class SchemeEditorPage extends StatefulWidget {
  const SchemeEditorPage({super.key, required this.store, required this.scheme, required this.isNew});
  final HubStore store;
  final GradingScheme scheme;
  final bool isNew;

  @override
  State<SchemeEditorPage> createState() => _SchemeEditorPageState();
}

class _SchemeEditorPageState extends State<SchemeEditorPage> {
  late final name = TextEditingController(text: widget.scheme.name);
  late final outOf = TextEditingController(text: fmtNum(widget.scheme.outOf));
  late bool lowerBetter = widget.scheme.lowerPointsBetter;
  late final List<_BandCtrl> rows = [for (final b in widget.scheme.bands) _BandCtrl(b)];
  String? error;

  @override
  void dispose() {
    name.dispose();
    outOf.dispose();
    for (final r in rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final out = double.tryParse(outOf.text.trim());
    if (out == null) {
      setState(() => error = 'Enter the maximum mark per subject as a number.');
      return;
    }
    final bands = <GradeBand>[];
    for (final r in rows) {
      final min = double.tryParse(r.min.text.trim());
      final pts = int.tryParse(r.points.text.trim());
      if (min == null || pts == null) {
        setState(() => error = 'Every grade needs a starting % and points, as numbers.');
        return;
      }
      bands.add(GradeBand(grade: r.grade.text.trim(), min: min, points: pts, remark: r.remark.text.trim()));
    }
    final draft = GradingScheme(id: widget.scheme.id, name: name.text.trim(), outOf: out, bands: bands, lowerPointsBetter: lowerBetter);
    final err = await widget.store.saveScheme(draft);
    if (!mounted) return;
    if (err != null) {
      setState(() => error = err);
      return;
    }
    Navigator.pop(context);
    snack(context, 'Scheme saved.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.isNew ? 'New grading scheme' : 'Edit grading scheme')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Scheme name')),
                const SizedBox(height: 10),
                TextField(
                  controller: outOf,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Marks per subject (out of)', helperText: 'Marks are scaled to a percentage using this number.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: lowerBetter,
                  onChanged: (v) => setState(() => lowerBetter = v),
                  title: const Text('Lower points are better'),
                  subtitle: const Text('Turn on for aggregate systems such as D1 = 1 point, F9 = 9 points.'),
                ),
                const SizedBox(height: 4),
                const FieldLabel('Grades'),
                Text('Each grade starts at a percentage. The lowest grade must start at 0.', style: TextStyle(fontSize: 12, color: mutedText(context))),
                const SizedBox(height: 6),
                for (var i = 0; i < rows.length; i++)
                  AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
                      Row(children: [
                        Expanded(flex: 2, child: TextField(controller: rows[i].grade, decoration: const InputDecoration(labelText: 'Grade'))),
                        const SizedBox(width: 8),
                        Expanded(flex: 2, child: TextField(controller: rows[i].min, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'From %'))),
                        const SizedBox(width: 8),
                        Expanded(flex: 2, child: TextField(controller: rows[i].points, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Points'))),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: TextField(controller: rows[i].remark, decoration: const InputDecoration(labelText: 'Remark (optional)'))),
                        IconButton(
                          tooltip: 'Remove grade',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: rows.length <= 1
                              ? null
                              : () => setState(() {
                                  final removed = rows.removeAt(i);
                                  removed.dispose();
                                }),
                        ),
                      ]),
                    ]),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => rows.add(_BandCtrl(GradeBand(grade: '', min: 0, points: 0)))),
                    icon: const Icon(Icons.add),
                    label: const Text('Add grade'),
                  ),
                ),
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
                FilledButton(onPressed: _save, child: const Text('Save scheme')),
              ]),
            ),
          ),
        ),
      );
}
