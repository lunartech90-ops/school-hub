import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'grading.dart';
import 'models.dart';
import 'store.dart';

const _navy = PdfColor.fromInt(0xFF2B2A8F);
const _blue = PdfColor.fromInt(0xFF2F4FCF);
const _pale = PdfColor.fromInt(0xFFEEF0FB);

String _ascii(String s) => s
    .replaceAll('\u2019', "'")
    .replaceAll('\u2013', '-')
    .replaceAll('\u2014', '-')
    .replaceAll('\u00b7', '-')
    .replaceAll(RegExp(r'[^\x20-\x7E]'), '');

/// Name of what the report covers: one exam, one term or all terms.
String reportScopeLabel(HubStore store, String? examId) {
  if (examId != null && examId.isNotEmpty) {
    for (final e in store.exams) {
      if (e.id == examId) return e.name;
    }
  }
  if (store.viewTerm == 'all') return 'All terms combined';
  final tid = store.viewTerm.isEmpty ? store.currentTermId : store.viewTerm;
  return store.termLabel(tid);
}

pw.Widget _cell(String text, {bool bold = false, PdfColor? color, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(_ascii(text), textAlign: align, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color)),
    );

pw.Page _page(HubStore store, Student s, pw.MemoryImage? logo, String? examId, Uint8List? photo) {
  final d = store.report(s, examId: (examId == null || examId.isEmpty) ? null : examId);
  final scope = reportScopeLabel(store, examId);
  final showPhoto = photo != null && s.photoConsent;
  final single = examId != null && examId.isNotEmpty;

  final rows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: _pale),
      children: [
        _cell('Subject', bold: true),
        _cell(single ? 'Mark' : 'Percent', bold: true, align: pw.TextAlign.center),
        _cell('Grade', bold: true, align: pw.TextAlign.center),
        _cell('Points', bold: true, align: pw.TextAlign.center),
        _cell('Remark', bold: true),
      ],
    ),
    for (final r in d.rows)
      pw.TableRow(children: [
        _cell(r.subject),
        _cell(
          r.pct == null ? '-' : (single && r.scores.isNotEmpty ? '${fmtNum(r.scores.values.first)}/${fmtNum(d.scheme.outOf)}' : '${fmtNum(r.pct!)}%'),
          align: pw.TextAlign.center,
        ),
        _cell(r.band?.grade ?? '-', bold: true, align: pw.TextAlign.center),
        _cell(r.band == null ? '-' : '${r.band!.points}', align: pw.TextAlign.center),
        _cell(r.band?.remark ?? ''),
      ]),
  ];

  final key = (List.of(d.scheme.bands)..sort((a, b) => b.min.compareTo(a.min))).map((b) => '${b.grade} ${fmtNum(b.min)}%+').join('   ');

  return pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(34),
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        if (logo != null) pw.SizedBox(height: 58, child: pw.Image(logo)),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(_ascii(store.school), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _navy)),
            pw.Text('Learner Report Card', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
            pw.Text(_ascii(scope), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ]),
        ),
        if (showPhoto)
          pw.Container(
            width: 62,
            height: 72,
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
            child: pw.Image(pw.MemoryImage(photo!), fit: pw.BoxFit.cover),
          ),
      ]),
      pw.SizedBox(height: 6),
      pw.Divider(color: _blue, thickness: 1.5),
      pw.SizedBox(height: 6),
      pw.Row(children: [
        pw.Expanded(child: pw.Text('Name: ${_ascii(s.name)}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))),
        pw.Expanded(child: pw.Text('Class: ${_ascii(s.className)} ${_ascii(s.stream)}', style: const pw.TextStyle(fontSize: 11))),
        pw.Expanded(child: pw.Text('Admission no: ${s.admissionNo}', style: const pw.TextStyle(fontSize: 11))),
      ]),
      pw.SizedBox(height: 14),
      if (d.average == null)
        pw.Text('No marks have been entered yet for this report.', style: const pw.TextStyle(fontSize: 11))
      else ...[
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: .6),
          columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(1.4), 2: pw.FlexColumnWidth(1), 3: pw.FlexColumnWidth(1), 4: pw.FlexColumnWidth(2.4)},
          children: rows,
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: _pale, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            _stat('Average', '${fmtNum(d.average!)}%'),
            _stat('Total', '${fmtNum(d.total!)} / ${fmtNum(d.totalOutOf)}'),
            _stat('Points', '${d.points}'),
            _stat('Overall grade', '${d.overall!.grade}${d.overall!.remark.isEmpty ? '' : ' (${d.overall!.remark})'}'),
            _stat('Position', d.position == null ? '-' : '${ordinal(d.position!)} of ${d.classSize}'),
          ]),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Grading: $key${d.scheme.lowerPointsBetter ? '   (lower points are better)' : ''}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
      pw.SizedBox(height: 22),
      pw.Text('Class teacher comment:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Container(height: 40, decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: .6))),
      pw.Spacer(),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        _sign('Class teacher'),
        _sign('Head teacher'),
        _sign('Parent / guardian'),
      ]),
      pw.SizedBox(height: 10),
      pw.Text('Generated by SchoolHub on ${fmtDate(DateTime.now())}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    ]),
  );
}

pw.Widget _stat(String label, String value) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      pw.Text(_ascii(value), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _navy)),
    ]);

pw.Widget _sign(String label) => pw.Column(children: [
      pw.Container(width: 130, height: 1, color: PdfColors.grey600),
      pw.SizedBox(height: 3),
      pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ]);

/// One page per learner (use a single learner for one report card).
Future<pw.Document> buildReportDoc(HubStore store, List<Student> students, {String? examId}) async {
  pw.MemoryImage? logo;
  try {
    logo = pw.MemoryImage((await rootBundle.load('assets/images/logo_full.png')).buffer.asUint8List());
  } catch (_) {
    logo = null;
  }
  final doc = pw.Document(title: '${store.school} report cards', author: store.school);
  for (final s in students) {
    doc.addPage(_page(store, s, logo, examId, await store.photoBytes(s)));
  }
  return doc;
}

/// Opens the print / save-as-PDF / share preview.
Future<void> printReports(HubStore store, List<Student> students, {String? examId, String? name}) async {
  final doc = await buildReportDoc(store, students, examId: examId);
  final file = _ascii(name ?? (students.length == 1 ? 'Report card - ${students.first.name}' : 'Report cards - ${store.school}'));
  await Printing.layoutPdf(name: '$file.pdf', onLayout: (format) async => doc.save());
}
