// Plain data models with JSON (de)serialisation.

import 'dart:typed_data';

/// Set by the app at start-up; returns the learner's photo bytes (loaded on demand,
/// only when the guardian agreed). Null when there is no photo.
Future<Uint8List?> Function(Student)? studentPhotoLoader;

const kClasses = <String>[
  'Baby Class',
  'Primary 1', 'Primary 2', 'Primary 3', 'Primary 4', 'Primary 5', 'Primary 6', 'Primary 7',
  'Senior 1', 'Senior 2', 'Senior 3', 'Senior 4', 'Senior 5', 'Senior 6',
];

const kDays = <String>['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];

enum Role { admin, deputy, registrar, teacher, parent }

extension RoleX on Role {
  /// Administrator or deputy head: manages everything academic.
  bool get isAdminLike => this == Role.admin || this == Role.deputy;

  /// Staff who may see every learner in the school.
  bool get seesWholeSchool => this == Role.admin || this == Role.deputy || this == Role.registrar;

  /// Anyone who can post announcements.
  bool get canPost => this != Role.parent;

  String get label {
    switch (this) {
      case Role.admin:
        return 'Administrator';
      case Role.deputy:
        return 'Deputy head';
      case Role.registrar:
        return 'Registrar';
      case Role.teacher:
        return 'Teacher';
      case Role.parent:
        return 'Parent';
    }
  }
}

class Student {
  Student({
    required this.id,
    required this.name,
    required this.className,
    this.stream = 'A',
    this.parentName = '',
    this.parentEmail = '',
    this.parentPhone = '',
    this.hasPhoto = false,
    this.photoConsent = false,
    this.admission = '',
  });
  final String id;
  String name, className, stream, parentName, parentEmail, parentPhone;

  /// A photo is stored for this learner (loaded on demand, never in lists).
  bool hasPhoto;

  /// The parent or guardian agreed to the photo being used.
  bool photoConsent;

  /// Assigned by the server when the learner is registered.
  String admission;

  /// Printed on the student card and encoded in the QR code.
  String get admissionNo => admission.isNotEmpty ? admission : 'SH-${id.substring(id.length > 5 ? id.length - 5 : 0).toUpperCase()}';

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'className': className, 'stream': stream,
        'parentName': parentName, 'parentEmail': parentEmail, 'parentPhone': parentPhone,
        'hasPhoto': hasPhoto, 'photoConsent': photoConsent, 'admissionNo': admissionNo,
      };

  /// Row for the `students` table.
  Map<String, dynamic> toRow(String schoolId) => {
        'id': id,
        'school_id': schoolId,
        'name': name,
        'class_name': className,
        'stream': stream,
        'parent_name': parentName,
        'parent_email': parentEmail,
        'parent_phone': parentPhone,
        'photo_consent': photoConsent,
      };

  factory Student.fromRow(Map<String, dynamic> r) => Student(
        id: r['id'] as String,
        name: r['name'] as String,
        className: r['class_name'] as String,
        stream: (r['stream'] ?? 'A') as String,
        parentName: (r['parent_name'] ?? '') as String,
        parentEmail: (r['parent_email'] ?? '') as String,
        parentPhone: (r['parent_phone'] ?? '') as String,
        photoConsent: (r['photo_consent'] ?? false) as bool,
        admission: (r['admission_no'] ?? '') as String,
      );
}

class Teacher {
  Teacher({
    required this.id,
    required this.name,
    required this.email,
    required this.subject,
    required this.className,
    this.phone = '',
  });
  final String id;
  String name, email, subject, className, phone;

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'email': email, 'subject': subject,
        'className': className, 'phone': phone,
      };
  Map<String, dynamic> toRow(String schoolId) => {
        'id': id, 'school_id': schoolId, 'name': name, 'email': email,
        'subject': subject, 'class_name': className, 'phone': phone,
      };
  factory Teacher.fromRow(Map<String, dynamic> r) => Teacher(
        id: r['id'] as String,
        name: r['name'] as String,
        email: r['email'] as String,
        subject: (r['subject'] ?? '') as String,
        className: (r['class_name'] ?? kClasses.first) as String,
        phone: (r['phone'] ?? '') as String,
      );
}

class Notice {
  Notice({required this.id, required this.title, required this.body, required this.date, this.author = ''});
  final String id;
  final String title, body, author;
  final DateTime date;

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'body': body, 'author': author, 'date': date.toIso8601String(),
      };
  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
        id: j['id'] as String,
        title: j['title'] as String,
        body: (j['body'] ?? '') as String,
        author: (j['author'] ?? '') as String,
        date: DateTime.parse(j['date'] as String),
      );
}

class Exam {
  Exam({required this.id, required this.name, required this.date, this.weight = 100, this.termId = ''});
  final String id;
  final String name;
  final DateTime date;

  /// Relative weight when several exams are combined into one result.
  final double weight;

  /// Term this exam belongs to ('' for exams created before terms existed).
  final String termId;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'date': date.toIso8601String(), 'weight': weight, 'termId': termId};
  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
        id: j['id'] as String,
        name: j['name'] as String,
        date: DateTime.parse(j['date'] as String),
        weight: ((j['weight'] ?? 100) as num).toDouble(),
        termId: (j['termId'] ?? '') as String,
      );
}

class Slot {
  Slot({
    required this.id,
    required this.className,
    required this.day,
    required this.start,
    required this.end,
    required this.subject,
    this.teacher = '',
  });
  final String id;
  final String className, day, start, end, subject, teacher;

  Map<String, dynamic> toJson() => {
        'id': id, 'className': className, 'day': day, 'start': start, 'end': end,
        'subject': subject, 'teacher': teacher,
      };
  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
        id: j['id'] as String,
        className: j['className'] as String,
        day: j['day'] as String,
        start: j['start'] as String,
        end: j['end'] as String,
        subject: j['subject'] as String,
        teacher: (j['teacher'] ?? '') as String,
      );
}

class CalEvent {
  CalEvent({required this.id, required this.title, required this.date});
  final String id;
  final String title;
  final DateTime date;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'date': date.toIso8601String()};
  factory CalEvent.fromJson(Map<String, dynamic> j) =>
      CalEvent(id: j['id'] as String, title: j['title'] as String, date: DateTime.parse(j['date'] as String));
}

/// A signed-in person (one row of `profiles`). Passwords never reach the app.
class Account {
  Account({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.teacherId,
    List<String>? studentIds,
    this.consentAt,
    this.mustChangePassword = false,
  }) : studentIds = studentIds ?? <String>[];
  final String id;
  String name, email;

  /// When this person accepted the privacy notice (null = not yet).
  DateTime? consentAt;
  final Role role;
  final String? teacherId;
  List<String> studentIds;

  /// True after an administrator issued a temporary password.
  bool mustChangePassword;

  factory Account.fromRow(Map<String, dynamic> r) => Account(
        id: r['id'] as String,
        name: r['full_name'] as String,
        email: r['email'] as String,
        role: Role.values.firstWhere((x) => x.name == r['role']),
        teacherId: r['teacher_id'] as String?,
        consentAt: r['consent_at'] == null ? null : DateTime.parse(r['consent_at'] as String).toLocal(),
        mustChangePassword: (r['must_change_password'] ?? false) as bool,
      );
}


/// One line in the activity log.
class LogEntry {
  LogEntry({required this.id, required this.at, required this.who, required this.role, required this.kind, required this.action, this.detail = ''});
  final String id;
  final DateTime at;
  final String who, role;

  /// academic, people, security, data or comms.
  final String kind;
  final String action, detail;

  Map<String, dynamic> toJson() => {
        'id': id, 'at': at.toIso8601String(), 'who': who, 'role': role, 'kind': kind, 'action': action, 'detail': detail,
      };
  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        id: j['id'] as String,
        at: DateTime.parse(j['at'] as String),
        who: (j['who'] ?? '') as String,
        role: (j['role'] ?? '') as String,
        kind: (j['kind'] ?? 'academic') as String,
        action: (j['action'] ?? '') as String,
        detail: (j['detail'] ?? '') as String,
      );
}

/// An in-app notification addressed to one login (created by the server).
class Notif {
  Notif({required this.id, required this.accountId, required this.at, required this.title, required this.body, required this.kind, this.read = false});
  final String id, accountId, title, body, kind;
  final DateTime at;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id, 'accountId': accountId, 'at': at.toIso8601String(), 'title': title, 'body': body, 'kind': kind, 'read': read,
      };
  factory Notif.fromJson(Map<String, dynamic> j) => Notif(
        id: j['id'] as String,
        accountId: j['accountId'] as String,
        at: DateTime.parse(j['at'] as String),
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        kind: (j['kind'] ?? 'info') as String,
        read: (j['read'] ?? false) as bool,
      );
}

/// A school term inside an academic year.
class TermInfo {
  TermInfo({required this.id, required this.year, required this.number, required this.start, required this.end});
  final String id;
  final int year, number;
  DateTime start, end;

  String get name => 'Term $number, $year';

  Map<String, dynamic> toJson() => {
        'id': id, 'year': year, 'number': number, 'start': start.toIso8601String(), 'end': end.toIso8601String(),
      };
  factory TermInfo.fromJson(Map<String, dynamic> j) => TermInfo(
        id: j['id'] as String,
        year: (j['year'] as num).toInt(),
        number: (j['number'] as num).toInt(),
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
      );
}

/// One learner's move during year-end promotion (kept so it can be undone).
class PromoMove {
  PromoMove({required this.studentId, required this.from, required this.to});
  final String studentId, from, to;

  Map<String, dynamic> toJson() => {'studentId': studentId, 'from': from, 'to': to};
  factory PromoMove.fromJson(Map<String, dynamic> j) =>
      PromoMove(studentId: j['studentId'] as String, from: j['from'] as String, to: j['to'] as String);
}

// ---- small helpers ---------------------------------------------------------

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String fmtDate(DateTime d) => '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String shortDay(DateTime d) => _wd[d.weekday - 1];

String greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

bool isValidEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());
