import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'grading.dart';
import 'models.dart';
import 'store.dart';

String _esc(Object? v) {
  final s = v == null ? '' : v.toString();
  return (s.contains(',') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
}

String _csv(List<List<Object?>> rows) => '\uFEFF${rows.map((r) => r.map(_esc).join(',')).join('\r\n')}\r\n';

String studentsCsv(HubStore s) => _csv([
      ['Admission no', 'Name', 'Class', 'Stream', 'Parent', 'Parent email', 'Parent phone', 'Attendance %'],
      for (final x in s.students)
        [x.admissionNo, x.name, x.className, x.stream, x.parentName, x.parentEmail, x.parentPhone, s.attendanceRate(x.id)?.toStringAsFixed(1) ?? ''],
    ]);

String teachersCsv(HubStore s) => _csv([
      ['Name', 'Email', 'Subject', 'Class', 'Phone'],
      for (final t in s.teachers) [t.name, t.email, t.subject, t.className, t.phone],
    ]);

String attendanceCsv(HubStore s) {
  final rows = <List<Object?>>[
    ['Date', 'Admission no', 'Name', 'Class', 'Status'],
  ];
  final keys = s.attendance.keys.toList()..sort();
  for (final k in keys) {
    final parts = k.split('|');
    final st = s.studentById(parts[1]) ?? s.alumni.where((a) => a.id == parts[1]).cast<Student?>().firstOrNull;
    rows.add([parts[0], st?.admissionNo ?? '', st?.name ?? 'Removed learner', st?.className ?? '', s.attendance[k]! ? 'Present' : 'Absent']);
  }
  return _csv(rows);
}

String resultsCsv(HubStore s) {
  final rows = <List<Object?>>[
    ['Exam', 'Term', 'Admission no', 'Name', 'Class', 'Subject', 'Mark', 'Out of', 'Percent', 'Grade'],
  ];
  for (final e in s.exams) {
    for (final st in [...s.students, ...s.alumni]) {
      final scheme = s.schemeForClass(st.className);
      for (final sub in s.subjectsForClass(st.className)) {
        final v = s.scoreOf(e.id, st.id, sub);
        if (v == null) continue;
        rows.add([e.name, s.termLabel(e.termId), st.admissionNo, st.name, st.className, sub, fmtNum(v), fmtNum(scheme.outOf), fmtNum(scheme.pct(v)), scheme.bandFor(scheme.pct(v)).grade]);
      }
    }
  }
  return _csv(rows);
}

/// Everything held about one learner (for a parent's data request).
String learnerCsv(HubStore s, Student st) {
  final rows = <List<Object?>>[
    ['SECTION', 'FIELD', 'VALUE'],
    ['Profile', 'Name', st.name],
    ['Profile', 'Admission no', st.admissionNo],
    ['Profile', 'Class', '${st.className} ${st.stream}'],
    ['Profile', 'Parent', st.parentName],
    ['Profile', 'Parent email', st.parentEmail],
    ['Profile', 'Parent phone', st.parentPhone],
    ['Profile', 'Photo stored', st.hasPhoto ? 'Yes (parent consent: ${st.photoConsent ? 'yes' : 'no'})' : 'No'],
  ];
  final att = s.attendance.keys.where((k) => k.endsWith('|${st.id}')).toList()..sort();
  for (final k in att) {
    rows.add(['Attendance', k.split('|')[0], s.attendance[k]! ? 'Present' : 'Absent']);
  }
  for (final e in s.exams) {
    for (final sub in s.subjectsForClass(st.className)) {
      final v = s.scoreOf(e.id, st.id, sub);
      if (v != null) rows.add(['Results', '${e.name} - $sub', fmtNum(v)]);
    }
  }
  return _csv(rows);
}

/// Opens the system share sheet with a text file (CSV or JSON).
Future<void> shareTextFile(String filename, String content, {String mime = 'text/csv'}) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  await Share.shareXFiles(
    [XFile.fromData(bytes, mimeType: mime, name: filename)],
    fileNameOverrides: [filename],
    subject: filename,
  );
}
