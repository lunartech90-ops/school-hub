// Grading schemes. A scheme turns a percentage into a grade, a remark and points.
// Primary and secondary levels each point at one scheme (editable in the app),
// and each level has its own subject list.

class GradeBand {
  GradeBand({required this.grade, required this.min, required this.points, this.remark = ''});

  /// Label shown on report cards, e.g. "D1" or "A".
  String grade;

  /// Lowest percentage (0-100) that earns this grade.
  double min;

  /// Points for this grade (summed on the report card).
  int points;

  /// Short comment, e.g. "Excellent".
  String remark;

  GradeBand copy() => GradeBand(grade: grade, min: min, points: points, remark: remark);

  Map<String, dynamic> toJson() => {'grade': grade, 'min': min, 'points': points, 'remark': remark};

  factory GradeBand.fromJson(Map<String, dynamic> j) => GradeBand(
        grade: (j['grade'] ?? '') as String,
        min: ((j['min'] ?? 0) as num).toDouble(),
        points: ((j['points'] ?? 0) as num).toInt(),
        remark: (j['remark'] ?? '') as String,
      );
}

class GradingScheme {
  GradingScheme({
    required this.id,
    required this.name,
    required this.outOf,
    required this.bands,
    this.lowerPointsBetter = false,
  });

  final String id;
  String name;

  /// Maximum mark for one subject in one exam (e.g. 100, or 50 for short tests).
  double outOf;

  /// Kept sorted from the highest boundary to the lowest.
  List<GradeBand> bands;

  /// True for aggregate-style systems (D1 = 1 point, F9 = 9 points).
  bool lowerPointsBetter;

  /// Percentage for a raw mark.
  double pct(double score) => !outOf.isFinite || outOf <= 0 || !score.isFinite ? 0 : score * 100 / outOf;

  void sortBands() => bands.sort((a, b) => b.min.compareTo(a.min));

  /// Band for a **percentage** (0-100).
  GradeBand bandFor(double percent) {
    if (bands.isEmpty) {
      throw StateError('A grading scheme must contain at least one grade band.');
    }
    // Clamp display/calculation inputs so floating-point noise cannot produce
    // a grade outside the defined 0–100 percentage scale.
    final safePercent = percent.isFinite ? percent.clamp(0.0, 100.0).toDouble() : 0.0;
    final sorted = List<GradeBand>.of(bands)..sort((a, b) => b.min.compareTo(a.min));
    for (final b in sorted) {
      if (safePercent + 1e-9 >= b.min) return b;
    }
    return sorted.last;
  }

  /// A message describing the first problem, or null if the scheme is usable.
  String? validate() {
    if (name.trim().isEmpty) return 'Give the scheme a name.';
    if (!outOf.isFinite || outOf <= 0) return 'Marks per subject must be a finite number greater than 0.';
    if (bands.isEmpty) return 'Add at least one grade.';
    for (final b in bands) {
      if (b.grade.trim().isEmpty) return 'Every grade needs a label.';
      if (!b.min.isFinite || b.min < 0 || b.min > 100) return 'Grade boundaries must be finite values between 0 and 100%.';
      if (b.points < 0) return 'Points cannot be negative.';
    }
    if (!bands.any((b) => b.min == 0)) return 'The lowest grade must start at 0% so every mark gets a grade.';
    if (bands.map((b) => b.min).toSet().length != bands.length) return 'Two grades start at the same percentage.';
    if (bands.map((b) => b.grade.trim().toLowerCase()).toSet().length != bands.length) return 'Grade labels must be different from each other (including letter case).';
    return null;
  }

  GradingScheme copyWith({String? id, String? name}) => GradingScheme(
        id: id ?? this.id,
        name: name ?? this.name,
        outOf: outOf,
        bands: [for (final b in bands) b.copy()],
        lowerPointsBetter: lowerPointsBetter,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'outOf': outOf,
        'lowerPointsBetter': lowerPointsBetter,
        'bands': bands.map((b) => b.toJson()).toList(),
      };

  factory GradingScheme.fromJson(Map<String, dynamic> j) {
    final s = GradingScheme(
      id: j['id'] as String,
      name: (j['name'] ?? 'Scheme') as String,
      outOf: ((j['outOf'] ?? 100) as num).toDouble(),
      lowerPointsBetter: (j['lowerPointsBetter'] ?? false) as bool,
      bands: ((j['bands'] ?? const []) as List).map((e) => GradeBand.fromJson(e as Map<String, dynamic>)).toList(),
    );
    s.sortBands();
    return s;
  }
}

// ---------------------------------------------------------------- levels

const primaryDefaultId = 'scheme_primary';
const secondaryDefaultId = 'scheme_secondary';

/// 'primary' for Baby Class and Primary 1-7, otherwise 'secondary'.
String levelOf(String className) =>
    (className == 'Baby Class' || className.startsWith('Primary')) ? 'primary' : 'secondary';

const kDefaultSubjects = <String, List<String>>{
  'primary': ['English', 'Mathematics', 'Science', 'Social Studies'],
  'secondary': ['English', 'Mathematics', 'Biology', 'Chemistry', 'Physics', 'History', 'Geography'],
};

/// Starting points for the two levels. Schools can edit these or add their own.
List<GradingScheme> defaultSchemes() => [
      GradingScheme(
        id: primaryDefaultId,
        name: 'Primary (D1 – F9)',
        outOf: 100,
        lowerPointsBetter: true,
        bands: [
          GradeBand(grade: 'D1', min: 90, points: 1, remark: 'Distinction'),
          GradeBand(grade: 'D2', min: 80, points: 2, remark: 'Distinction'),
          GradeBand(grade: 'C3', min: 70, points: 3, remark: 'Credit'),
          GradeBand(grade: 'C4', min: 60, points: 4, remark: 'Credit'),
          GradeBand(grade: 'C5', min: 55, points: 5, remark: 'Credit'),
          GradeBand(grade: 'C6', min: 50, points: 6, remark: 'Credit'),
          GradeBand(grade: 'P7', min: 45, points: 7, remark: 'Pass'),
          GradeBand(grade: 'P8', min: 40, points: 8, remark: 'Pass'),
          GradeBand(grade: 'F9', min: 0, points: 9, remark: 'Fail'),
        ],
      ),
      GradingScheme(
        id: secondaryDefaultId,
        name: 'Secondary (A – E)',
        outOf: 100,
        bands: [
          GradeBand(grade: 'A', min: 80, points: 5, remark: 'Excellent'),
          GradeBand(grade: 'B', min: 70, points: 4, remark: 'Very good'),
          GradeBand(grade: 'C', min: 60, points: 3, remark: 'Good'),
          GradeBand(grade: 'D', min: 50, points: 2, remark: 'Fair'),
          GradeBand(grade: 'E', min: 0, points: 1, remark: 'Needs improvement'),
        ],
      ),
    ];

// ---------------------------------------------------------- report data

class SubjectRow {
  const SubjectRow({required this.subject, required this.scores, required this.pct, required this.band});
  final String subject;

  /// examId -> raw mark
  final Map<String, double> scores;

  /// Percentage (weighted across exams when several are combined), or null.
  final double? pct;
  final GradeBand? band;
}

class ReportData {
  const ReportData({
    required this.scheme,
    required this.rows,
    required this.average,
    required this.total,
    required this.totalOutOf,
    required this.points,
    required this.overall,
    required this.position,
    required this.classSize,
  });

  final GradingScheme scheme;
  final List<SubjectRow> rows;
  final double? average;
  final double? total;
  final double totalOutOf;
  final int? points;
  final GradeBand? overall;
  final int? position;
  final int classSize;
}

// -------------------------------------------------------------- formatting

/// 80 -> "80", 72.5 -> "72.5"
String fmtNum(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

/// 1 -> "1st", 2 -> "2nd", 11 -> "11th"
String ordinal(int n) {
  final r100 = n % 100;
  if (r100 >= 11 && r100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1:
      return '${n}st';
    case 2:
      return '${n}nd';
    case 3:
      return '${n}rd';
    default:
      return '${n}th';
  }
}
