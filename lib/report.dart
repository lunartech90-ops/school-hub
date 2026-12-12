import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../grading.dart';
import '../models.dart';
import '../pdf_report.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// Green for the top band, amber in the middle, red for the bottom band.
Color gradeColor(GradingScheme scheme, GradeBand? band) {
  if (band == null) return Colors.grey;
  final n = scheme.bands.length;
  final i = scheme.bands.indexWhere((b) => identical(b, band) || b.grade == band.grade);
  final t = (n <= 1 || i < 0) ? 0.0 : i / (n - 1);
  const green = Color(0xFF1FA463), amber = Color(0xFFE59A12), red = Color(0xFFE5484D);
  return t < .5 ? Color.lerp(green, amber, t * 2)! : Color.lerp(amber, red, (t - .5) * 2)!;
}

class ReportCardPage extends StatefulWidget {
  const ReportCardPage({super.key, required this.store, required this.student});
  final HubStore store;
  final Student student;

  @override
  State<ReportCardPage> createState() => _ReportCardPageState();
}

class _ReportCardPageState extends State<ReportCardPage> {
  String examId = ''; // '' = all exams combined using their weights

  String _text(ReportData d, String examLabel) {
    final s = widget.student;
    final b = StringBuffer()
      ..writeln('${widget.store.school} – Report card')
      ..writeln('${s.name} • ${s.className} • ${s.admissionNo}')
      ..writeln(examLabel)
      ..writeln();
    for (final r in d.rows) {
      b.writeln(r.pct == null ? '${r.subject}: —' : '${r.subject}: ${fmtNum(r.pct!)}%  ${r.band!.grade}  ${r.band!.remark}');
    }
    if (d.average != null) {
      b
        ..writeln()
        ..writeln('Average: ${fmtNum(d.average!)}%  (${d.overall!.grade} – ${d.overall!.remark})')
        ..writeln('Total: ${fmtNum(d.total!)}/${fmtNum(d.totalOutOf)}')
        ..writeln('Points: ${d.points}')
        ..writeln('Position: ${d.position} of ${d.classSize}');
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Report card'),
        actions: [
          IconButton(
            tooltip: 'Print or save as PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded),
            onPressed: () => printReports(widget.store, [widget.student], examId: examId.isEmpty ? null : examId),
          ),
        ],
      ),
      body: ListenableBuilder(listenable: store, builder: (context, _) => _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final store = widget.store;
    final s = widget.student;
    final selected = examId.isEmpty || store.exams.any((e) => e.id == examId) ? examId : '';
    final data = store.report(s, examId: selected.isEmpty ? null : selected);
    final scheme = data.scheme;
    final examLabel = selected.isEmpty ? 'All exams combined (weighted)' : store.exams.firstWhere((e) => e.id == selected).name;
    final hasMarks = data.rows.any((r) => r.pct != null);

    return PageFrame(
      title: '',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(store.school, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text(s.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                Text('${s.className} • Stream ${s.stream} • ${s.admissionNo}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const Logo(kind: LogoKind.iconWhite, height: 50),
          ]),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Show results for'),
          items: [
            const DropdownMenuItem(value: '', child: Text('All exams combined (weighted)')),
            for (final e in store.exams) DropdownMenuItem(value: e.id, child: Text(e.name)),
          ],
          onChanged: (v) => setState(() => examId = v ?? ''),
        ),
        const SizedBox(height: 8),
        if (!hasMarks)
          const AppCard(child: EmptyState('No marks have been entered for this learner yet.', icon: Icons.assignment_outlined))
        else ...[
          for (final r in data.rows)
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.subject, style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (r.pct == null)
                      Text('No marks', style: TextStyle(fontSize: 12, color: mutedText(context)))
                    else if (selected.isEmpty && r.scores.length > 1)
                      Text(
                        [for (final e in store.exams) if (r.scores[e.id] != null) '${e.name.split(' ').first} ${fmtNum(r.scores[e.id]!)}'].join(' • '),
                        style: TextStyle(fontSize: 11, color: mutedText(context)),
                      )
                    else
                      Text(r.band!.remark, style: TextStyle(fontSize: 12, color: mutedText(context))),
                  ]),
                ),
                if (r.pct != null) ...[
                  Text('${fmtNum(r.pct!)}%', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(width: 10),
                  StatusChip(r.band!.grade, gradeColor(scheme, r.band)),
                ],
              ]),
            ),
          const SizedBox(height: 6),
          SectionCard(
            title: 'Summary',
            child: CardGrid(minWidth: 130, children: [
              _Stat('Average', '${fmtNum(data.average!)}%'),
              _Stat('Total', '${fmtNum(data.total!)} / ${fmtNum(data.totalOutOf)}'),
              _Stat('Points', '${data.points}${scheme.lowerPointsBetter ? ' (lower is better)' : ''}'),
              _Stat('Overall grade', '${data.overall!.grade} – ${data.overall!.remark}', color: gradeColor(scheme, data.overall)),
              _Stat('Class position', '${data.position} of ${data.classSize}'),
            ]),
          ),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _text(data, examLabel)));
              snack(context, 'Report copied. Paste it into a message or document.');
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy report as text'),
          ),
        ],
        const SizedBox(height: 6),
        SectionCard(
          title: 'Grading key • ${scheme.name}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Each subject is marked out of ${fmtNum(scheme.outOf)}.', style: TextStyle(fontSize: 12, color: mutedText(context))),
            const SizedBox(height: 6),
            for (var i = 0; i < scheme.bands.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  StatusChip(scheme.bands[i].grade, gradeColor(scheme, scheme.bands[i])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      i == 0
                          ? '${fmtNum(scheme.bands[i].min)}% and above'
                          : '${fmtNum(scheme.bands[i].min)}% to under ${fmtNum(scheme.bands[i - 1].min)}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Text('${scheme.bands[i].remark} • ${scheme.bands[i].points} pt', style: TextStyle(fontSize: 11, color: mutedText(context))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});
  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: tint(color ?? brandBlue, .08), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 11, color: mutedText(context))),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}
