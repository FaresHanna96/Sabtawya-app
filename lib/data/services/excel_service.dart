import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/percent.dart';
import '../../core/utils/ranking.dart';
import '../models/attendance.dart';
import '../models/child.dart';
import '../models/competition.dart';
import '../models/event.dart';
import '../models/reports.dart';
import '../models/servant_activity.dart';
import 'competition_board.dart';

/// What the importer decided to do with one spreadsheet row.
enum ImportAction { insert, update, skip }

enum ImportMode {
  addNew(AppStrings.importModeAdd),
  updateExisting(AppStrings.importModeUpdate),
  addAndUpdate(AppStrings.importModeAddUpdate);

  const ImportMode(this.label);

  final String label;
}

/// One parsed spreadsheet row, plus the validation verdict attached later by
/// [ChildImportService].
class ImportRow {
  ImportRow({
    required this.rowNumber,
    required this.name,
    this.gender,
    this.birthDate,
    this.code,
    this.mobile,
    this.motherMobile,
    this.fatherMobile,
    this.confessionFather,
    this.school,
    this.address,
    this.notes,
  });

  final int rowNumber;
  final String name;
  final Gender? gender;
  final DateTime? birthDate;
  final String? code;
  final String? mobile;
  final String? motherMobile;
  final String? fatherMobile;
  final String? confessionFather;
  final String? school;
  final String? address;
  final String? notes;

  /// Problems found while reading the cell, e.g. a missing name.
  final List<String> parseErrors = <String>[];

  /// Problems found while matching the row against the database. Kept apart
  /// from [parseErrors] so changing the import mode can re-decide the row
  /// without losing or duplicating the parse verdict.
  final List<String> importErrors = <String>[];

  /// Why a valid row is being skipped, e.g. the child already exists and the
  /// chosen mode only adds new ones. Not an error.
  String? note;

  ImportAction action = ImportAction.skip;

  /// The matched existing child, when the row is an update.
  Child? existing;

  /// True when the matched child currently sits in a different class and the
  /// import will move them into the selected one.
  bool movesClass = false;

  /// Registered children (any class) this new row looks like. A warning only.
  List<SimilarChild> similar = const <SimilarChild>[];

  /// The person ticked "لا تضف" on a look-alike row. Kept when the row is
  /// resolved again (another mode), because it is the person's own choice.
  bool skipLookAlike = false;

  /// Everything to show against the row in the preview.
  List<String> get errors => <String>[...parseErrors, ...importErrors];

  bool get hasErrors => parseErrors.isNotEmpty || importErrors.isNotEmpty;

  /// Drops the matching verdict so the row can be resolved again under a
  /// different [ImportMode].
  void resetResolution() {
    importErrors.clear();
    note = null;
    existing = null;
    movesClass = false;
    similar = const <SimilarChild>[];
    action = ImportAction.skip;
  }

  /// Builds the row to insert. Only called once the row has a gender.
  Child toNewChild(String classId) => Child(
        id: '',
        classId: classId,
        fullName: name,
        gender: gender ?? Gender.boy,
        isActive: true,
        birthDate: birthDate,
        code: code,
        mobile: mobile,
        motherMobile: motherMobile,
        fatherMobile: fatherMobile,
        confessionFather: confessionFather,
        school: school,
        address: address,
        notes: notes,
      );

  /// Merges this row onto an existing child.
  ///
  /// A blank cell leaves the stored value alone, so a partial sheet can be used
  /// to top up a few columns without wiping the rest.
  Child applyTo(Child current, String classId) => Child(
        id: current.id,
        classId: classId,
        fullName: name.isEmpty ? current.fullName : name,
        gender: gender ?? current.gender,
        isActive: current.isActive,
        birthDate: birthDate ?? current.birthDate,
        code: code ?? current.code,
        mobile: mobile ?? current.mobile,
        // The parents' names are no longer asked for: what is stored stays.
        motherName: current.motherName,
        motherMobile: motherMobile ?? current.motherMobile,
        fatherName: current.fatherName,
        fatherMobile: fatherMobile ?? current.fatherMobile,
        confessionFather: confessionFather ?? current.confessionFather,
        isDeacon: current.isDeacon,
        school: school ?? current.school,
        address: address ?? current.address,
        notes: notes ?? current.notes,
      );
}

class ExcelParseResult {
  const ExcelParseResult({this.rows = const <ImportRow>[], this.error});

  final List<ImportRow> rows;
  final String? error;

  bool get isFailure => error != null;
}

/// Reads and writes the `.xlsx` files used for import and export.
///
/// Excel is only a transport format here. The database stays the source of
/// truth, so nothing in this file writes a score or a derived total.
/// One child's line on the reports screen (already narrowed to the period
/// and class the user picked).
class ChildScoreRow {
  const ChildScoreRow({
    required this.className,
    required this.childName,
    required this.attended,
    required this.total,
    required this.points,
  });

  final String className;
  final String childName;
  final int attended;
  final int total;
  final int points;
}

/// One line of the birthdays screen, as listed (already narrowed to the
/// months and class the user picked).
class BirthdayRow {
  const BirthdayRow({
    required this.name,
    required this.birthDate,
    required this.turningAge,
    this.className,
    this.role,
    this.mobile,
    this.girl = false,
  });

  final String name;
  final DateTime birthDate;
  final int turningAge;
  final String? className;

  /// Servants only: أمين الخدمة / خادم / خادم عام.
  final String? role;
  final String? mobile;
  final bool girl;
}

/// One class's line on the reports screen.
class ClassScoreRow {
  const ClassScoreRow({
    required this.className,
    required this.children,
    required this.points,
    required this.maxPoints,
    required this.attended,
    required this.held,
  });

  final String className;
  final int children;
  final int points;
  final int maxPoints;

  /// Saturdays came / held, summed over the class's children: the %.
  final int attended;
  final int held;
}

class ExcelService {
  const ExcelService._();

  /// Column order of the import template and the children export.
  static const List<String> childColumns = <String>[
    AppStrings.childName,
    AppStrings.gender,
    AppStrings.birthDate,
    AppStrings.childMobile,
    AppStrings.motherMobile,
    AppStrings.fatherMobile,
    AppStrings.confessionFather,
    AppStrings.school,
    AppStrings.address,
    AppStrings.childCode,
    AppStrings.notes,
  ];

  /// Header synonyms, normalised. Arabic and English headings both resolve, so
  /// a sheet exported from the old spreadsheets still imports.
  static const Map<String, List<String>> _headerAliases =
      <String, List<String>>{
    'name': <String>[
      'اسم المخدوم',
      'اسم الطالب',
      'الاسم',
      'اسم',
      'المخدوم',
      'child name',
      'student name',
      'name',
      'full name',
    ],
    'gender': <String>[
      'النوع',
      'الجنس',
      'ولد او بنت',
      'ولد/بنت',
      'gender',
      'sex',
      'boy/girl',
    ],
    'birth_date': <String>[
      'تاريخ الميلاد',
      'الميلاد',
      'تاريخ الميلاد الميلادي',
      'السن',
      'birth date',
      'birthdate',
      'date of birth',
      'dob',
    ],
    'mobile': <String>[
      'موبايل المخدوم',
      'موبايل الطالب',
      'الموبايل',
      'موبايل',
      'تليفون',
      'رقم الموبايل',
      'child mobile',
      'student mobile',
      'mobile',
      'phone',
    ],
    'mother_mobile': <String>[
      'موبايل الام',
      'تليفون الام',
      'mother mobile',
      'mother phone',
    ],
    'father_mobile': <String>[
      'موبايل الاب',
      'تليفون الاب',
      'father mobile',
      'father phone',
    ],
    'confession_father': <String>[
      'اب الاعتراف',
      'ابو الاعتراف',
      'الاب الروحي',
      'اب اعتراف',
      'confession father',
      'father of confession',
    ],
    'school': <String>['المدرسه', 'مدرسه', 'school'],
    'address': <String>[
      'العنوان',
      'عنوان',
      'السكن',
      'المنطقه',
      'address',
      'location',
    ],
    'code': <String>[
      'كود المخدوم',
      'كود الطالب',
      'الكود',
      'كود',
      'رقم المخدوم',
      'child code',
      'student id',
      'code',
      'id',
    ],
    'notes': <String>['ملاحظات', 'ملحوظات', 'notes', 'note', 'remarks'],
  };

  // ---------------------------------------------------------------- importing

  static ExcelParseResult parseChildren(List<int> bytes) {
    final Excel book;
    try {
      book = Excel.decodeBytes(bytes);
    } catch (_) {
      return const ExcelParseResult(error: AppStrings.importMissingHeader);
    }

    final sheet =
        book.tables.values.where((table) => table.rows.isNotEmpty).firstOrNull;
    if (sheet == null) {
      return const ExcelParseResult(error: AppStrings.importEmptyFile);
    }

    final allRows = sheet.rows;
    final headerIndex = _findHeaderRow(allRows);
    if (headerIndex == null) {
      return const ExcelParseResult(error: AppStrings.importMissingHeader);
    }

    final columns = _mapColumns(allRows[headerIndex]);
    if (!columns.containsKey('name')) {
      return const ExcelParseResult(error: AppStrings.importMissingHeader);
    }

    final parsed = <ImportRow>[];
    for (var i = headerIndex + 1; i < allRows.length; i++) {
      final cells = allRows[i];
      if (_isBlankRow(cells)) continue;

      final name = _textAt(cells, columns['name']);
      final row = ImportRow(
        // Spreadsheet rows are 1-based for the user.
        rowNumber: i + 1,
        name: name,
        gender: Gender.tryParse(_textAt(cells, columns['gender'])),
        birthDate: _dateAt(cells, columns['birth_date']),
        code: _nullableAt(cells, columns['code']),
        mobile: _nullableAt(cells, columns['mobile']),
        motherMobile: _nullableAt(cells, columns['mother_mobile']),
        fatherMobile: _nullableAt(cells, columns['father_mobile']),
        confessionFather: _nullableAt(cells, columns['confession_father']),
        school: _nullableAt(cells, columns['school']),
        address: _nullableAt(cells, columns['address']),
        notes: _nullableAt(cells, columns['notes']),
      );

      if (name.isEmpty) row.parseErrors.add(AppStrings.importErrorNameMissing);
      if (row.gender == null && columns.containsKey('gender')) {
        row.parseErrors.add(AppStrings.importErrorGenderMissing);
      }
      if (!_isValidMobile(row.mobile) ||
          !_isValidMobile(row.motherMobile) ||
          !_isValidMobile(row.fatherMobile)) {
        row.parseErrors.add(AppStrings.importErrorMobile);
      }
      if (row.birthDate != null && row.birthDate!.isAfter(DateTime.now())) {
        row.parseErrors.add(AppStrings.importErrorBirthDate);
      }

      parsed.add(row);
    }

    if (parsed.isEmpty) {
      return const ExcelParseResult(error: AppStrings.importEmptyFile);
    }
    return ExcelParseResult(rows: parsed);
  }

  /// Scans the first few rows for the one that looks like a header.
  static int? _findHeaderRow(List<List<Data?>> rows) {
    final limit = rows.length < 10 ? rows.length : 10;
    for (var i = 0; i < limit; i++) {
      if (_mapColumns(rows[i]).containsKey('name')) return i;
    }
    return null;
  }

  /// Maps a logical field name to its column index in this sheet.
  static Map<String, int> _mapColumns(List<Data?> headerCells) {
    final result = <String, int>{};
    for (var index = 0; index < headerCells.length; index++) {
      final heading = _normalise(_cellText(headerCells[index]));
      if (heading.isEmpty) continue;

      for (final entry in _headerAliases.entries) {
        if (result.containsKey(entry.key)) continue;
        if (entry.value.any((alias) => _normalise(alias) == heading)) {
          result[entry.key] = index;
          break;
        }
      }
    }
    return result;
  }

  /// Lowercases, collapses whitespace, and folds the Arabic letter variants
  /// that differ only by hamza or final form, so "الأم" matches "الام".
  static String _normalise(String value) {
    var text = value.trim().toLowerCase();
    text = text.replaceAll(RegExp(r'[\u0617-\u061A\u064B-\u0652\u0640]'), '');
    text = text
        .replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ئ', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ة', 'ه');
    text = text.replaceAll(RegExp(r'[_\-./\\]'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ');
    return text.trim();
  }

  static bool _isBlankRow(List<Data?> cells) =>
      cells.every((cell) => _cellText(cell).isEmpty);

  static String _textAt(List<Data?> cells, int? index) {
    if (index == null || index >= cells.length) return '';
    return _cellText(cells[index]);
  }

  static String? _nullableAt(List<Data?> cells, int? index) {
    final text = _textAt(cells, index);
    return text.isEmpty ? null : text;
  }

  static DateTime? _dateAt(List<Data?> cells, int? index) {
    if (index == null || index >= cells.length) return null;
    final value = cells[index]?.value;

    if (value is DateCellValue) return value.asDateTimeLocal();
    if (value is DateTimeCellValue) return value.asDateTimeLocal();

    final text = _textAt(cells, index);
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    // Accept d/M/yyyy and d-M-yyyy, the usual hand-typed forms.
    final parts = text.split(RegExp(r'[/\-.]'));
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null && year > 1900) {
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
          return DateTime(year, month, day);
        }
      }
    }
    return null;
  }

  static String _cellText(Data? cell) {
    final value = cell?.value;
    if (value == null) return '';

    if (value is DoubleCellValue) {
      final number = value.value;
      // Excel stores whole numbers as doubles; avoid a trailing ".0".
      return number == number.roundToDouble()
          ? number.toInt().toString()
          : number.toString();
    }
    return value.toString().trim();
  }

  static bool _isValidMobile(String? value) {
    if (value == null) return true;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return true;
    return digits.length >= 7 && digits.length <= 15;
  }

  // ---------------------------------------------------------------- exporting

  static List<int> childrenTemplate() {
    final (book, sheet) = _book(AppStrings.childrenTitle);
    // Opens right-to-left so the first column sits on the right, as the
    // Arabic headings read.
    sheet.isRTL = true;
    // How to fill it in, above the table. The importer finds the heading row
    // by itself, so these lines cost nothing.
    sheet.appendRow(<CellValue?>[_text('قالب استيراد المخدومين')]);
    sheet.appendRow(<CellValue?>[
      _text('اكتب كل مخدوم في سطر • الاسم والنوع (ولد / بنت) لازم يتكتبوا • '
          'الباقي اختياري • امسح السطرين الأمثلة قبل ما ترفع الملف • '
          'التاريخ بالشكل 2015-03-14'),
    ]);
    sheet.appendRow(<CellValue?>[]);
    // The child code is generated by the app, so the file never asks for it.
    sheet.appendRow(templateColumns.map(_text).toList());
    // Two illustrative rows so the expected gender wording is obvious.
    sheet.appendRow(<CellValue?>[
      _text('مينا جورج'),
      _text(AppStrings.boy),
      _text('2015-03-14'),
      _text('01000000000'),
      _text('01100000000'),
      _text('01200000000'),
      _text('أبونا يوسف'),
      _text('مدرسة النيل'),
      _text('شبرا'),
      _text(''),
    ]);
    sheet.appendRow(<CellValue?>[
      _text('مريم سمير'),
      _text(AppStrings.girl),
      _text('2016-08-02'),
      _text(''),
      _text('01100000001'),
      _text('01200000001'),
      _text('أبونا يوسف'),
      _text('مدرسة النيل'),
      _text('شبرا'),
      _text(''),
    ]);
    return _encode(book, minColumnWidth: 24, bodyRowHeight: 26);
  }

  /// The import template's columns: the export's, without the generated code.
  static List<String> get templateColumns =>
      childColumns.where((c) => c != AppStrings.childCode).toList();

  /// The children list. [scope] is the line under the title, e.g. the classes.
  static List<int> childrenWorkbook({
    required List<Child> children,
    required String Function(String classId) classNameOf,
    String? scope,
  }) {
    final (book, sheet) = _book(AppStrings.childrenTitle);
    List<String> info(List<Child> rs) {
      final boys = rs.where((c) => c.gender == Gender.boy).length;
      final noPhone = rs
          .where((c) =>
              (c.mobile ?? '').isEmpty &&
              (c.motherMobile ?? '').isEmpty &&
              (c.fatherMobile ?? '').isEmpty)
          .length;
      return <String>[
        '${AppStrings.childrenCount}: ${rs.length}   •   '
            '${AppStrings.boy}: $boys   •   ${AppStrings.girl}: ${rs.length - boys}'
            '   •   ${AppStrings.no} ${AppStrings.active}: '
            '${rs.where((c) => !c.isActive).length}   •   '
            'بدون أي رقم موبايل: $noPhone',
      ];
    }

    _writeByClass<Child>(
      book,
      sheet,
      banner: (target, rs, cls) => _banner(
        target,
        AppStrings.exportChildren,
        scope: cls == null ? scope : '${AppStrings.classLabel}: $cls',
        info: info(rs),
      ),
      header: <CellValue?>[
        _text(AppStrings.classLabel),
        ...childColumns.map(_text),
        _text(AppStrings.age),
        _text(AppStrings.active),
      ],
      rows: children,
      classOf: (c) => classNameOf(c.classId),
      cells: (child, _) => <CellValue?>[
        _text(classNameOf(child.classId)),
        _text(child.fullName),
        _text(child.gender.label),
        _text(child.birthDate == null
            ? ''
            : AppDateUtils.toIsoDate(child.birthDate!)),
        _text(child.mobile),
        _text(child.motherMobile),
        _text(child.fatherMobile),
        _text(child.confessionFather),
        _text(child.school),
        _text(child.address),
        _text(child.code),
        _text(child.notes),
        child.ageYears == null ? null : IntCellValue(child.ageYears!),
        _text(child.isActive ? AppStrings.yes : AppStrings.no),
      ],
    );
    return _encode(book);
  }

  static CellValue? _mark(AttendanceEntry e, bool on) =>
      e.isRecorded ? _text(on ? '✓' : '✗') : null;

  static String _attendanceSummary(Iterable<AttendanceEntry> entries) {
    final list = entries.toList();
    final recorded = list.where((e) => e.isRecorded).toList();
    final came = recorded.where((e) => e.isPresent).length;
    final notRecorded = list.length - recorded.length;
    return '${AppStrings.xlsCame}: $came من '
        '${recorded.length}   •   ${AppStrings.xlsAbsent}: ${recorded.length - came}'
        '${notRecorded > 0 ? '   •   لسه متسجلش: $notRecorded' : ''}'
        '   •   ${AppStrings.xlsPoints}: ${recorded.fold<int>(0, (a, e) => a + e.score)}';
  }

  static const _attendanceLegend = <String>[
    '✓ = حضر   •   ✗ = غاب   •   الخانة الفاضية = لسه متسجلش',
    AppStrings.xlsLegendPoints,
    AppStrings.xlsLegendFilter,
  ];

  /// One Saturday's sheet for a class, matching the on-screen grid.
  static List<int> attendanceSheetWorkbook({
    required String className,
    required DateTime sessionDate,
    required List<AttendanceEntry> entries,
  }) {
    final (book, sheet) = _book(AppStrings.attendanceTitle);
    _banner(
      sheet,
      AppStrings.exportAttendanceSheet,
      scope: '${AppStrings.classLabel}: $className   •   '
          '${AppDateUtils.formatDayDate(sessionDate)}',
      info: [_attendanceSummary(entries)],
    );
    sheet.appendRow(<CellValue?>[
      _text(AppStrings.childName),
      _text(AppStrings.gender),
      _text(AppStrings.sundaySchoolShort),
      _text(AppStrings.vespersShort),
      _text(AppStrings.massShort),
      _text(AppStrings.confessionShort),
      _text(AppStrings.xlsPoints),
      _text(AppStrings.maxPoints),
    ]);

    for (final e in entries) {
      sheet.appendRow(<CellValue?>[
        _text(e.child.fullName),
        _text(e.child.gender.label),
        _mark(e, e.sundaySchool),
        _mark(e, e.vespers),
        _mark(e, e.mass),
        _mark(e, e.confession),
        e.isRecorded ? IntCellValue(e.score) : null,
        IntCellValue(e.maxScore),
      ]);
    }
    _addLegend(book, _attendanceLegend);
    return _encode(book);
  }

  static List<int> attendanceSheetsWorkbook({
    required DateTime sessionDate,
    required List<({String className, AttendanceEntry entry})> rows,
  }) {
    final (book, sheet) = _book(AppStrings.attendanceTitle);
    _writeByClass<({String className, AttendanceEntry entry})>(
      book,
      sheet,
      banner: (target, rs, cls) => _banner(
        target,
        AppStrings.exportAttendanceSheet,
        scope: '${cls == null ? '' : '${AppStrings.classLabel}: $cls   •   '}'
            '${AppDateUtils.formatDayDate(sessionDate)}',
        info: [_attendanceSummary(rs.map((r) => r.entry))],
      ),
      header: <CellValue?>[
        _text(AppStrings.classLabel),
        _text(AppStrings.childName),
        _text(AppStrings.gender),
        _text(AppStrings.sundaySchoolShort),
        _text(AppStrings.vespersShort),
        _text(AppStrings.massShort),
        _text(AppStrings.confessionShort),
        _text(AppStrings.xlsPoints),
        _text(AppStrings.maxPoints),
      ],
      rows: rows,
      classOf: (r) => r.className,
      cells: (r, _) {
        final e = r.entry;
        return <CellValue?>[
          _text(r.className),
          _text(e.child.fullName),
          _text(e.child.gender.label),
          _mark(e, e.sundaySchool),
          _mark(e, e.vespers),
          _mark(e, e.mass),
          _mark(e, e.confession),
          e.isRecorded ? IntCellValue(e.score) : null,
          IntCellValue(e.maxScore),
        ];
      },
    );
    _addLegend(book, _attendanceLegend);
    return _encode(book);
  }

  static const _childLegend = <String>[
    AppStrings.xlsLegendPct,
    AppStrings.xlsLegendPoints,
    AppStrings.xlsLegendRank,
    AppStrings.xlsLegendLevels,
    AppStrings.xlsLegendColors,
    AppStrings.xlsLegendFilter,
  ];

  static List<int> monthlyWorkbook(List<ChildMonthlyReport> report,
      {String? scope}) {
    final (book, sheet) = _book(AppStrings.monthlyReport);

    final byChild = <String, List<ChildMonthlyReport>>{};
    for (final r in report) {
      (byChild[r.childId] ??= <ChildMonthlyReport>[]).add(r);
    }
    final children = [
      for (final rows in byChild.values) _MonthlyChild(rows),
    ]..sort((a, b) {
        // Most طايو first, then attendance, as the screens rank.
        final byPoints = b.points.compareTo(a.points);
        if (byPoints != 0) return byPoints;
        final byPct = b.percentage.compareTo(a.percentage);
        return byPct != 0 ? byPct : a.name.compareTo(b.name);
      });

    _writeByClass<_MonthlyChild>(
      book,
      sheet,
      banner: (target, rs, cls) => _banner(
        target,
        AppStrings.monthlyReport,
        scope: <String>[
          if (cls != null) '${AppStrings.classLabel}: $cls',
          if (scope != null && scope.isNotEmpty) scope,
        ].join('   •   '),
        info: _childSummary(rs.map((c) => (name: c.name, pct: c.percentage))),
      ),
      header: <CellValue?>[
        _text(AppStrings.classLabel),
        _text(AppStrings.childName),
        _text(AppStrings.gender),
        _text(AppStrings.xlsAttended),
        _text(AppStrings.xlsHeld),
        _text(AppStrings.xlsMissed),
        _text(AppStrings.xlsPoints),
        _text(AppStrings.xlsAttendancePct),
        _text(AppStrings.xlsLevel),
      ],
      rows: children,
      classOf: (c) => c.className,
      cells: (c, _) => <CellValue?>[
        _text(c.className),
        _text(c.name),
        _text(c.gender.label),
        IntCellValue(c.attended),
        IntCellValue(c.held),
        IntCellValue(c.held - c.attended),
        IntCellValue(c.points),
        _pct(c.percentage),
        _text(levelOf(c.percentage)),
      ],
    );
    _addLegend(book, _childLegend);
    return _encode(book);
  }

  static List<int> yearlyWorkbook(
    List<ChildYearReport> report, {
    Map<String, int>? sessionsHeldByChild,
    String? scope,
  }) {
    final (book, sheet) = _book(AppStrings.overallReport);
    int heldOf(ChildYearReport r) =>
        sessionsHeldByChild?[r.childId] ?? r.sessionsTotal;
    double pctOf(ChildYearReport r) =>
        heldOf(r) > 0 ? r.sessionsAttended / heldOf(r) * 100 : r.percentage;

    // Most طايو first, then attendance: the rank within each class. Names
    // only order the lines of children who share one.
    final ranked = [...report]..sort((a, b) {
        final byStanding =
            compareStanding(a.total, pctOf(a), b.total, pctOf(b));
        return byStanding != 0
            ? byStanding
            : a.childName.compareTo(b.childName);
      });
    _overallByClass<ChildYearReport>(
      book,
      sheet,
      ranked,
      scope: scope,
      className: (r) => r.className,
      childName: (r) => r.childName,
      pctOf: pctOf,
      tied: (a, b) => a.total == b.total && pctOf(a) == pctOf(b),
      header: <CellValue?>[
        _text(AppStrings.gender),
        _text(AppStrings.birthDate),
        _text(AppStrings.school),
        _text(AppStrings.mobile),
        _text(AppStrings.xlsAttended),
        _text(AppStrings.xlsHeld),
        _text(AppStrings.xlsMissed),
        _text(AppStrings.xlsPoints),
      ],
      cells: (row) {
        final held = heldOf(row);
        return <CellValue?>[
          _text(row.gender.label),
          _text(row.birthDate == null
              ? ''
              : AppDateUtils.formatDate(row.birthDate!)),
          _text(row.school),
          _text(row.childMobile),
          IntCellValue(row.sessionsAttended),
          IntCellValue(held),
          IntCellValue(held - row.sessionsAttended),
          IntCellValue(row.total),
        ];
      },
    );
    _addLegend(book, _childLegend);
    return _encode(book);
  }

  static List<String> _classSummary(
      Iterable<({String name, double pct})> items) {
    final list = items.toList();
    if (list.length < 2) return const <String>[];
    final best = list.reduce((a, b) => b.pct > a.pct ? b : a);
    final worst = list.reduce((a, b) => b.pct < a.pct ? b : a);
    final avg = list.fold<double>(0, (a, i) => a + i.pct) / list.length;
    return <String>[
      '${AppStrings.xlsAverage(avg)}   •   '
          '${AppStrings.xlsBest(best.name, best.pct)}   •   '
          'الأقل حضورًا: ${worst.name} (${worst.pct.round()}%)',
    ];
  }

  static List<int> classReportWorkbook(List<ClassYearScore> report,
      {String? scope}) {
    final (book, sheet) = _book(AppStrings.classReport);
    // Best attendance first (the view's % is Saturdays came over held).
    final ranked = [...report]..sort((a, b) {
        final byPct = b.percentage.compareTo(a.percentage);
        return byPct != 0 ? byPct : b.points.compareTo(a.points);
      });
    _banner(
      sheet,
      AppStrings.classReport,
      scope: scope,
      info: _classSummary(
          ranked.map((r) => (name: r.className, pct: r.percentage))),
    );
    sheet.appendRow(<CellValue?>[
      _text(AppStrings.rank),
      _text(AppStrings.classLabel),
      _text(AppStrings.childrenCount),
      _text(AppStrings.attendancePoints),
      _text(AppStrings.xlsAttendancePct),
      _text(AppStrings.xlsLevel),
    ]);
    for (var i = 0; i < ranked.length; i++) {
      final row = ranked[i];
      sheet.appendRow(<CellValue?>[
        IntCellValue(i + 1),
        _text(row.className),
        IntCellValue(row.children),
        IntCellValue(row.points),
        _pct(row.percentage),
        _text(levelOf(row.percentage)),
      ]);
    }
    _addLegend(book, _childLegend);
    return _encode(book);
  }

  static List<int> childScoresWorkbook(List<ChildScoreRow> rows,
      {String? scope}) {
    final (book, sheet) = _book(AppStrings.overallReport);
    double pctOf(ChildScoreRow r) => percentOf(r.attended, r.total);
    // [rows] come best first. The first sheet ranks everyone together, as the
    // screen does; each class's own sheet ranks that class.
    _overallByClass<ChildScoreRow>(
      book,
      sheet,
      rows,
      scope: scope,
      className: (r) => r.className,
      childName: (r) => r.childName,
      pctOf: pctOf,
      tied: (a, b) => a.points == b.points && pctOf(a) == pctOf(b),
      rankTogether: true,
      header: <CellValue?>[
        _text(AppStrings.xlsAttended),
        _text(AppStrings.xlsHeld),
        _text(AppStrings.xlsPoints),
      ],
      cells: (row) => <CellValue?>[
        IntCellValue(row.attended),
        IntCellValue(row.total),
        IntCellValue(row.points),
      ],
    );
    _addLegend(book, [
      for (final line in _childLegend)
        line == AppStrings.xlsLegendRank ? AppStrings.xlsLegendRankAll : line,
    ]);
    return _encode(book);
  }

  static List<int> classScoresWorkbook(List<ClassScoreRow> rows,
      {String? scope}) {
    final (book, sheet) = _book(AppStrings.classReport);
    double pctOf(ClassScoreRow r) => percentOf(r.attended, r.held);
    _banner(
      sheet,
      AppStrings.classReport,
      scope: scope,
      info: _classSummary(rows.map((r) => (name: r.className, pct: pctOf(r)))),
    );
    sheet.appendRow(<CellValue?>[
      _text(AppStrings.rank),
      _text(AppStrings.classLabel),
      _text(AppStrings.childrenCount),
      _text(AppStrings.attendancePoints),
      _text(AppStrings.xlsAttendancePct),
      _text(AppStrings.xlsLevel),
    ]);
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      sheet.appendRow(<CellValue?>[
        IntCellValue(i + 1),
        _text(row.className),
        IntCellValue(row.children),
        IntCellValue(row.points),
        _pct(pctOf(row)),
        _text(levelOf(pctOf(row))),
      ]);
    }
    _addLegend(book, _childLegend);
    return _encode(book);
  }

  /// The birthdays screen, in the order it lists them (by day of the month).
  /// [servants] adds the role column the servants tab shows.
  static List<int> birthdaysWorkbook(
    List<BirthdayRow> rows, {
    required bool servants,
    String? scope,
  }) {
    final (book, sheet) = _book(AppStrings.birthdaysTitle);
    List<String> info(List<BirthdayRow> rs) {
      if (rs.isEmpty) return const <String>[];
      final months = <int, int>{};
      for (final r in rs) {
        months[r.birthDate.month] = (months[r.birthDate.month] ?? 0) + 1;
      }
      final perMonth = months.keys.toList()..sort();
      return <String>[
        '${AppStrings.xlsCount(rs.length)}   •   '
            '${perMonth.map((m) => '${AppDateUtils.monthName(m)}: ${months[m]}').join('   •   ')}',
      ];
    }

    final header = <CellValue?>[
      _text(AppStrings.classLabel),
      _text(AppStrings.dayOfMonth),
      _text(AppStrings.month),
      _text(AppStrings.personName),
      if (servants) _text(AppStrings.role),
      _text(AppStrings.birthDate),
      _text(AppStrings.turningAgeColumn),
      _text(AppStrings.mobile),
    ];
    List<CellValue?> cells(BirthdayRow row, int _) => <CellValue?>[
          _text(row.className),
          IntCellValue(row.birthDate.day),
          _text(AppDateUtils.monthName(row.birthDate.month)),
          _text(row.name),
          if (servants) _text(row.role),
          _text(AppDateUtils.formatDate(row.birthDate)),
          IntCellValue(row.turningAge),
          _text(row.mobile),
        ];
    if (servants) {
      // A servant can serve several classes: one list, in the screen's order.
      _banner(sheet, AppStrings.birthdaysTitle, scope: scope, info: info(rows));
      sheet.appendRow(header);
      for (final row in rows) {
        sheet.appendRow(cells(row, 0));
      }
    } else {
      _writeByClass<BirthdayRow>(
        book,
        sheet,
        banner: (target, rs, cls) => _banner(
          target,
          AppStrings.birthdaysTitle,
          scope: <String>[
            if (cls != null) '${AppStrings.classLabel}: $cls',
            if (scope != null && scope.isNotEmpty) scope,
          ].join('   •   '),
          info: info(rs),
        ),
        header: header,
        rows: rows,
        classOf: (r) => r.className ?? '',
        cells: cells,
      );
    }
    return _encode(book);
  }

  static List<int> activityWorkbook(List<ChildActivityRate> rows,
      {String? scope}) {
    final (book, sheet) = _book(AppStrings.activityReport);
    final names = <String>[
      AppStrings.sundaySchoolShort,
      AppStrings.vespersShort,
      AppStrings.massShort,
      AppStrings.confessionShort,
    ];
    List<String> info(List<ChildActivityRate> rs) {
      if (rs.isEmpty) return const <String>[];
      final parts = <String>[
        for (var i = 0; i < 4; i++)
          '${names[i]}: ${(rs.fold<double>(0, (a, r) => a + r.rate(r.counts[i])) / rs.length).round()}%',
      ];
      return <String>[
        '${AppStrings.childrenCount}: ${rs.length}   •   متوسط الحضور في - ${parts.join('   •   ')}',
      ];
    }

    _writeByClass<ChildActivityRate>(
      book,
      sheet,
      banner: (target, rs, cls) => _banner(
        target,
        AppStrings.activityReport,
        scope: <String>[
          if (cls != null) '${AppStrings.classLabel}: $cls',
          if (scope != null && scope.isNotEmpty) scope,
        ].join('   •   '),
        info: info(rs),
      ),
      header: <CellValue?>[
        _text(AppStrings.classLabel),
        _text(AppStrings.childName),
        _text(AppStrings.saturdaysHeld),
        for (final n in names) _text('$n (مرة)'),
        for (final n in names) _text('$n %'),
      ],
      rows: rows,
      classOf: (r) => r.className,
      cells: (r, _) => <CellValue?>[
        _text(r.className),
        _text(r.childName),
        IntCellValue(r.held),
        for (final c in r.counts) IntCellValue(c),
        for (final c in r.counts) _pct(r.rate(c)),
      ],
    );
    _addLegend(book, const <String>[
      'كل ممارسة روحية ليها عمودين: عدد المرات اللي حضرها، ونسبتها من السبوت اللي اتعملت',
      AppStrings.xlsLegendLevels,
      AppStrings.xlsLegendColors,
      AppStrings.xlsLegendFilter,
    ]);
    return _encode(book);
  }

  // ------------------------------------------------------ competition exports

  /// One sheet per competition plus a cumulative sheet over the same set,
  /// ordered by total mark, highest first.
  static List<int> competitionsWorkbook({
    required List<Competition> competitions,
    required List<Child> children,
    required List<CompetitionMark> marks,
    required String Function(String classId) classNameOf,
    String? scope,
  }) {
    final byCompetition = <String, Map<String, int>>{};
    for (final m in marks) {
      (byCompetition[m.competitionId] ??= <String, int>{})[m.childId] = m.mark;
    }
    final ordered = [...competitions]
      ..sort((a, b) => a.weekDate.compareTo(b.weekDate));

    final book = Excel.createExcel();
    final usedNames = <String>{};
    String sheetName(Competition c) {
      var base = c.title.replaceAll(RegExp(r'[\\/*?:\[\]]'), ' ').trim();
      if (base.isEmpty) base = AppStrings.competitionPaper;
      if (base.length > 28) base = base.substring(0, 28);
      var name = base;
      for (var i = 2; !usedNames.add(name); i++) {
        name = '$base $i';
      }
      return name;
    }

    // Cumulative sheet first.
    final totals = <String, int>{};
    for (final c in ordered) {
      byCompetition[c.id]?.forEach((childId, mark) {
        totals[childId] = (totals[childId] ?? 0) + mark;
      });
    }
    final totalMax = ordered.fold<int>(0, (sum, c) => sum + c.maxMark);
    final ranked = children.where((c) => totals.containsKey(c.id)).toList()
      ..sort((a, b) {
        final byTotal = totals[b.id]!.compareTo(totals[a.id]!);
        return byTotal != 0 ? byTotal : a.fullName.compareTo(b.fullName);
      });

    usedNames.add(AppStrings.cumulativeScores);
    final summary = book[AppStrings.cumulativeScores];
    book.setDefaultSheet(AppStrings.cumulativeScores);
    _banner(
      summary,
      AppStrings.cumulativeScores,
      scope: scope,
      info: ranked.isEmpty
          ? const <String>[]
          : <String>[
              '${AppStrings.xlsCount(ranked.length)}   •   '
                  '${AppStrings.papersCountLabel(ordered.length)}   •   '
                  'الأول: ${ranked.first.fullName} (${totals[ranked.first.id]} من $totalMax)',
            ],
    );
    summary.appendRow(<CellValue?>[
      _text(AppStrings.rank),
      _text(AppStrings.childName),
      _text(AppStrings.classLabel),
      for (final c in ordered)
        _text(
            '${c.title} (${AppDateUtils.formatDate(c.weekDate)}) / ${c.maxMark}'),
      _text('${AppStrings.totalMarks} / $totalMax'),
      _text('نسبة الدرجة %'),
    ]);
    var rank = 0;
    int? previous;
    for (var i = 0; i < ranked.length; i++) {
      final child = ranked[i];
      final total = totals[child.id]!;
      if (total != previous) rank = i + 1; // ties share a rank
      previous = total;
      summary.appendRow(<CellValue?>[
        IntCellValue(rank),
        _text(child.fullName),
        _text(classNameOf(child.classId)),
        for (final c in ordered)
          byCompetition[c.id]?[child.id] == null
              ? null
              : IntCellValue(byCompetition[c.id]![child.id]!),
        IntCellValue(total),
        _pct(percentOf(total, totalMax)),
      ]);
    }

    for (final c in ordered) {
      final sheet = book[sheetName(c)];
      final marksOf = byCompetition[c.id] ?? const <String, int>{};
      final rows = children.where((ch) => marksOf.containsKey(ch.id)).toList()
        ..sort((a, b) {
          final byMark = marksOf[b.id]!.compareTo(marksOf[a.id]!);
          return byMark != 0 ? byMark : a.fullName.compareTo(b.fullName);
        });
      final marksList = [for (final ch in rows) marksOf[ch.id]!];
      _banner(
        sheet,
        c.title,
        scope: AppDateUtils.formatDayDate(c.weekDate),
        info: marksList.isEmpty
            ? const <String>[]
            : <String>[
                '${AppStrings.xlsCount(marksList.length)}   •   '
                    'الدرجة الكبرى: ${c.maxMark}   •   '
                    'الأعلى: ${marksList.reduce((a, b) => a > b ? a : b)}   •   '
                    'المتوسط: ${(marksList.fold<int>(0, (a, b) => a + b) / marksList.length).toStringAsFixed(1)}',
              ],
      );
      sheet.appendRow(<CellValue?>[
        _text(AppStrings.rank),
        _text(AppStrings.childName),
        _text(AppStrings.classLabel),
        _text('${AppStrings.mark} / ${c.maxMark}'),
        _text('نسبة الدرجة %'),
      ]);
      var r = 0;
      int? last;
      for (var i = 0; i < rows.length; i++) {
        final mark = marksOf[rows[i].id]!;
        if (mark != last) r = i + 1;
        last = mark;
        sheet.appendRow(<CellValue?>[
          IntCellValue(r),
          _text(rows[i].fullName),
          _text(classNameOf(rows[i].classId)),
          IntCellValue(mark),
          _pct(percentOf(mark, c.maxMark)),
        ]);
      }
    }

    if (book.tables.containsKey('Sheet1')) book.delete('Sheet1');
    return _encode(book);
  }

  /// The grades laid out like the Google sheet they replaced, which the app's
  /// import reads back: every paper of the year or of [stageIds], then how many
  /// of each class are in each level, then what each level starts from. A
  /// level and a percentage are out of the papers held so far.
  static List<int> competitionGradesWorkbook(CompetitionBoard board,
      {Set<String> stageIds = const {}}) {
    final all = board.papersIn(stageIds);
    final held = [
      for (final p in all)
        if (board.hasMarks(p.id)) p,
    ];
    // One stage alone is its own total.
    final together = stageIds.length != 1;
    final stages = [
      for (final s in board.stages)
        if ((stageIds.isEmpty || stageIds.contains(s.id)) &&
            board.papersOf(s.id).isNotEmpty)
          s,
    ];
    int full(List<Competition> papers) =>
        papers.fold(0, (sum, p) => sum + p.maxMark);
    CellValue? level(BoardScore score) => score.level == null
        ? null
        : _text(AppStrings.competitionLevelOf(score.level!.label));

    final book = Excel.createExcel();
    final grades = book[AppStrings.xlsGrades];
    book.setDefaultSheet(AppStrings.xlsGrades);
    final over = <CellValue?>[null, null, null];
    final header = <CellValue?>[
      _text('#'),
      _text(AppStrings.personName),
      _text(AppStrings.classLabel),
    ];
    final spans = <(int, int)>[];
    for (final s in stages) {
      final papers = board.papersOf(s.id);
      spans.add((header.length, header.length + papers.length + 1));
      header.addAll([
        for (final p in papers) _text(p.title),
        _text(AppStrings.xlsStageTotal(s.name, full(papers))),
        _text(AppStrings.xlsStageLevel(s.name)),
      ]);
      over.addAll([
        _text(s.name),
        ...List.filled(papers.length + 1, null),
      ]);
    }
    if (together) {
      spans.add((header.length, header.length + 2));
      over.addAll([
        _text(stageIds.isEmpty
            ? AppStrings.competitionWhole
            : AppStrings.xlsChosenStages),
        null,
        null,
      ]);
      header.addAll([
        _text(AppStrings.xlsYearTotal(full(all))),
        _text(AppStrings.xlsYearPercent(full(held))),
        _text(AppStrings.xlsOverallLevel),
      ]);
    }
    grades
      ..appendRow(over)
      ..appendRow(header);
    for (final (i, child) in board.children.indexed) {
      final year = board.scoreIn(child.id, held);
      grades.appendRow(<CellValue?>[
        IntCellValue(i + 1),
        _text(child.name),
        _text(child.className),
        for (final s in stages) ...[
          for (final p in board.papersOf(s.id))
            switch (board.markOf(child.id, p.id)) {
              null => null,
              final mark => IntCellValue(mark),
            },
          ...switch (board.scoreOf(child.id, stageId: s.id)) {
            BoardScore(level: null) => const [null, null],
            final score => [IntCellValue(score.total), level(score)],
          },
        ],
        if (together)
          ...year.level == null
              ? const [null, null, null]
              : [IntCellValue(year.total), _pct(year.percent), level(year)],
      ]);
    }
    for (final (from, to) in spans) {
      grades.merge(
        CellIndex.indexByColumnRow(columnIndex: from, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: to, rowIndex: 0),
      );
    }

    final summary = book[AppStrings.xlsLevelsSummary];
    _banner(summary, AppStrings.xlsLevelsSummary);
    summary.appendRow(<CellValue?>[
      _text(AppStrings.competitionStage),
      _text(AppStrings.classLabel),
      _text(AppStrings.childrenCount),
      for (final l in CompetitionLevel.values) _text(l.label),
    ]);
    final soFar = stageIds.isNotEmpty
        ? AppStrings.xlsChosenStages
        : held.length == all.length
            ? AppStrings.competitionWhole
            : AppStrings.competitionSoFar;
    for (final (counted, name) in [
      if (together) (held, soFar),
      for (final s in stages) (board.countedIn(s.id), s.name),
    ]) {
      if (counted.isEmpty) continue;
      final classes = board.classLevelsIn(counted);
      void line(String className, List<int> counts) => summary.appendRow([
            _text(name),
            _text(className),
            for (final n in counts) IntCellValue(n),
          ]);
      final totals = List.filled(5, 0);
      for (final c in classes) {
        final counts = [c.children, c.first, c.second, c.third, c.none];
        for (final (i, n) in counts.indexed) {
          totals[i] += n;
        }
        line(c.className, counts);
      }
      line(AppStrings.total, totals);
    }

    final levels = book[AppStrings.levelsTitle];
    levels.appendRow(
        [_text(AppStrings.xlsLevel), _text(AppStrings.xlsLevelFrom)]);
    for (final (l, pct) in [
      (CompetitionLevel.first, board.levels.firstPct),
      (CompetitionLevel.second, board.levels.secondPct),
      (CompetitionLevel.third, board.levels.thirdPct),
    ]) {
      levels.appendRow([
        _text(AppStrings.competitionLevelOf(l.label)),
        DoubleCellValue(pct / 100),
      ]);
    }

    if (book.tables.containsKey('Sheet1')) book.delete('Sheet1');
    return _encode(book, headerRows: const {AppStrings.xlsGrades: 1});
  }

  // ------------------------------------------------------------ event export

  /// The tabs offered in the export, in order: everyone, the booked, then
  /// those who have not booked. The payment states of the booked are on the
  /// screen only.
  static const eventTabs = <String>[
    AppStrings.all,
    AppStrings.bookedTab,
    AppStrings.tripNotBooked,
  ];

  /// How many children fall under each of [eventTabs].
  static Map<String, int> eventTabCounts(List<ChildEventBalance> balances) => {
        for (final e in eventTabFilter.entries)
          e.key: balances.where(e.value).length,
      };

  /// Which children each filter of the event screen holds. Shared by the
  /// screen (its lists and counts) and the export, so they always agree. A
  /// child who reserved without paying is حاجزين and حاجز بدون دفع.
  static final eventTabFilter = <String, bool Function(ChildEventBalance)>{
    AppStrings.all: (_) => true,
    AppStrings.bookedTab: (b) => b.isBooked,
    AppStrings.bookedNoPay: (b) => b.isBooked && !b.isPaid,
    AppStrings.partialPay: (b) => b.totalPaid > 0 && b.remaining > 0,
    AppStrings.paidInFull: (b) => b.totalPaid > 0 && b.remaining <= 0,
    AppStrings.tripNotBooked: (b) => !b.isBooked,
  };

  /// A trip's payments: one sheet for each chosen status ([tabs], from
  /// [eventTabs], kept in the screen's order). Each sheet holds only that
  /// status's children, grouped by class then name, and ends with totals.
  static List<int> eventWorkbook({
    required List<ChildEventBalance> balances,
    required Map<String, Map<String, double>> methodByChild,
    required Map<String, String> phones,
    required String Function(String classId) classNameOf,
    List<String> tabs = const [AppStrings.all],
    String? eventName,
  }) {
    String status(ChildEventBalance b) => !b.isBooked
        ? AppStrings.tripNotBooked
        : b.totalPaid == 0
            ? AppStrings.bookedNoPay
            : b.remaining <= 0
                ? AppStrings.paidInFull
                : AppStrings.partialPay;

    final sorted = [...balances]..sort((a, b) {
        final byClass =
            classNameOf(a.classId).compareTo(classNameOf(b.classId));
        return byClass != 0 ? byClass : a.childName.compareTo(b.childName);
      });

    final chosen = eventTabFilter.keys.where(tabs.contains).toList();
    if (chosen.isEmpty) chosen.add(AppStrings.all);

    final book = Excel.createExcel();
    book.setDefaultSheet(chosen.first);
    for (final tab
        in eventTabFilter.entries.where((e) => chosen.contains(e.key))) {
      final sheet = book[tab.key];
      sheet.isRTL = true;
      final rows = sorted.where(tab.value).toList();
      _banner(
        sheet,
        eventName == null || eventName.isEmpty
            ? tab.key
            : '$eventName - ${tab.key}',
        info: <String>[
          '${AppStrings.xlsCount(rows.length)}   •   '
              '${AppStrings.totalPaid}: ${rows.fold<double>(0, (a, b) => a + b.totalPaid).round()}   •   '
              '${AppStrings.remaining}: ${rows.fold<double>(0, (a, b) => a + (b.remaining < 0 ? 0 : b.remaining)).round()}',
        ],
      );
      sheet.appendRow(<CellValue?>[
        _text(AppStrings.serialNo),
        _text(AppStrings.childName),
        _text(AppStrings.classLabel),
        _text(AppStrings.mobile),
        _text(AppStrings.eventCost),
        _text(AppStrings.totalPaid),
        _text(AppStrings.paymentMethodCash),
        _text(AppStrings.paymentMethodTayo),
        _text(AppStrings.remaining),
        _text(AppStrings.paymentStatus),
      ]);
      var cost = 0.0, paid = 0.0, cash = 0.0, tayo = 0.0, left = 0.0;
      for (var i = 0; i < rows.length; i++) {
        final b = rows[i];
        final m = methodByChild[b.childId] ?? const <String, double>{};
        final remaining = b.remaining < 0 ? 0.0 : b.remaining;
        cost += b.cost;
        paid += b.totalPaid;
        cash += m['cash'] ?? 0;
        tayo += m['tayo'] ?? 0;
        left += remaining;
        sheet.appendRow(<CellValue?>[
          IntCellValue(i + 1),
          _text(b.childName),
          _text(classNameOf(b.classId)),
          _text(phones[b.childId]),
          DoubleCellValue(b.cost),
          DoubleCellValue(b.totalPaid),
          DoubleCellValue(m['cash'] ?? 0),
          DoubleCellValue(m['tayo'] ?? 0),
          DoubleCellValue(remaining),
          _text(status(b)),
        ]);
      }
      sheet.appendRow(<CellValue?>[
        null,
        _text('${AppStrings.total} (${rows.length})'),
        null,
        null,
        DoubleCellValue(cost),
        DoubleCellValue(paid),
        DoubleCellValue(cash),
        DoubleCellValue(tayo),
        DoubleCellValue(left),
        null,
      ]);
    }

    if (book.tables.containsKey('Sheet1')) book.delete('Sheet1');
    return _encode(book);
  }

  // ------------------------------------------------- servant activity exports

  /// «تقرير سنوي - الخدام»: one sheet, the servants under their class (the
  /// general servants last), most committed first. Sunday school
  /// and the meeting are out of the Saturdays held so far; a visit and a
  /// confession are expected once a month, so they are out of the months of
  /// [heldSaturdays]. [activitySaturdays] of them were a نشاط ترفيهي, with no
  /// prep expected. [classOf] is the class name by servant id.
  static List<int> servantYearlyWorkbook({
    required List<ServantActivitySummary> summaries,
    required List<DateTime> heldSaturdays,
    int activitySaturdays = 0,
    Map<String, String> classOf = const {},
    String? scope,
  }) {
    final (book, sheet) = _book(AppStrings.exportServantYearly);
    final held = heldSaturdays.length;
    final months = {for (final d in heldSaturdays) (d.year, d.month)}.length;
    final prepHeld = held - activitySaturdays;

    // Doing more than expected in one never makes up for another. The
    // confession and the preps are shown, but not in the average.
    double share(int count, int expected) =>
        percentOf(count, expected).clamp(0, 100).toDouble();
    double overall(ServantActivitySummary s) =>
        (share(s.sundaySchoolCount, held) +
            share(s.servantMeetingCount, held) +
            share(s.visitCount, months)) /
        3;
    CellValue? practice(int count, int? expected) => _text(
          AppStrings.xlsPractice(
            count,
            expected == null || expected <= 0 ? null : share(count, expected),
          ),
        );
    double averageOf(List<ServantActivitySummary> list) => list.isEmpty
        ? 0
        : list.fold<double>(0, (a, s) => a + overall(s)) / list.length;

    final ranked = [...summaries]..sort((a, b) {
        final byRate = overall(b).compareTo(overall(a));
        return byRate != 0
            ? byRate
            : ArabicSort.compare(a.servantName, b.servantName);
      });
    final weakestFirst = [
      for (final s in ranked.reversed)
        if (overall(s) < 50) s.servantName,
    ];
    int atLevel(String level) =>
        ranked.where((s) => levelOf(overall(s)) == level).length;
    final byClass = <String, List<ServantActivitySummary>>{};
    final general = <ServantActivitySummary>[];
    for (final s in ranked) {
      (s.classesCount == 0
              ? general
              : byClass[classOf[s.servantId] ?? AppStrings.rsvpNoClass] ??= [])
          .add(s);
    }
    final groups = <(String, List<ServantActivitySummary>)>[
      for (final name in byClass.keys.toList()..sort(compareClassNames))
        (name, byClass[name]!),
      if (general.isNotEmpty) (AppStrings.generalServantsGroup, general),
    ];
    final hasPending = ranked.any((s) => s.pendingPreps > 0);

    _banner(
      sheet,
      AppStrings.exportServantYearly,
      scope: <String>[
        if (scope != null && scope.isNotEmpty) scope,
        'عدد السبوت: $held',
      ].join('   •   '),
      info: ranked.isEmpty
          ? const <String>[]
          : <String>[
              <String>[
                'عدد الخدام: ${ranked.length}',
                AppStrings.xlsCommitmentAverage(averageOf(ranked)),
                for (final (level, limits) in const [
                  (AppStrings.xlsLevelExcellent, '75% أو أكتر'),
                  (AppStrings.xlsLevelGood, '50% لـ 74%'),
                  (AppStrings.xlsLevelFollowUp, 'أقل من 50%'),
                ])
                  '$level ($limits): ${atLevel(level)}',
              ].join('   •   '),
              AppStrings.xlsNeedFollowUp(weakestFirst),
              AppStrings.xlsServantCommitmentMeaning,
              AppStrings.xlsServantExpected(held, months),
            ],
    );
    sheet.appendRow(<CellValue?>[
      _text(AppStrings.xlsServantName),
      _text(AppStrings.xlsOutOf('مدارس الأحد', held)),
      _text(AppStrings.xlsOutOf(AppStrings.servantMeetingShort, held)),
      _text(AppStrings.xlsOutOf('الافتقاد', months)),
      _text(AppStrings.xlsOutOf('الاعتراف', months)),
      _text(AppStrings.xlsOutOf('تحضير مقبول', prepHeld)),
      if (hasPending) _text(AppStrings.prepPending),
      _text('متوسط الالتزام %'),
      _text(AppStrings.xlsLevel),
    ]);
    final columns = sheet.maxColumns;
    for (final (name, servants) in groups) {
      // One filled cell: [_formatAsTable] makes it a heading row, here a bar
      // over the whole table. The mark in front keeps «3 ولاد» right to left.
      final row = sheet.maxRows;
      sheet.appendRow(<CellValue?>[
        _text('\u200F$name   •   '
            '${AppStrings.xlsCommitmentAverage(averageOf(servants))}'),
      ]);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        CellIndex.indexByColumnRow(columnIndex: columns - 1, rowIndex: row),
      );
      for (final s in servants) {
        sheet.appendRow(<CellValue?>[
          _text(s.servantName),
          practice(s.sundaySchoolCount, held),
          practice(s.servantMeetingCount, held),
          practice(s.visitCount, months),
          practice(s.confessionCount, months),
          practice(s.totalPreps, s.expectedPreps(prepHeld)),
          if (hasPending) IntCellValue(s.pendingPreps),
          _pct(overall(s)),
          _text(levelOf(overall(s))),
        ]);
      }
    }
    // Sorting or filtering would tear the servants from their class.
    return _arabicPage(_encode(
      book,
      bodyRowHeight: 36,
      filterButtons: false,
    ));
  }

  static List<int> servantMonthlyWorkbook({
    required List<ServantMonthlyReport> data,
    required String monthLabel,
  }) {
    final (book, sheet) = _book(AppStrings.exportServantMonthly);
    int totalOf(ServantMonthlyReport r) =>
        r.sundaySchool + r.servantMeeting + r.visit + r.confession;
    final ranked = [...data]..sort((a, b) {
        final byTotal = totalOf(b).compareTo(totalOf(a));
        return byTotal != 0 ? byTotal : a.servantName.compareTo(b.servantName);
      });
    final noVisit = [
      for (final r in ranked)
        if (r.visit == 0) r.servantName,
    ];
    final idle = [
      for (final r in ranked)
        if (totalOf(r) == 0) r.servantName,
    ];
    _banner(
      sheet,
      AppStrings.exportServantMonthly,
      scope: monthLabel,
      info: ranked.isEmpty
          ? const <String>[]
          : <String>[
              'عدد الخدام: ${ranked.length}   •   '
                  'الأكتر في الممارسات الروحية: ${ranked.first.servantName} (${totalOf(ranked.first)})',
              'لم يفتقد هذا الشهر: ${noVisit.isEmpty ? 'الكل افتقد 👌' : noVisit.join('، ')}',
              if (idle.isNotEmpty) 'مفيش أي ممارسة روحية مسجلة: ${idle.join('، ')}',
            ],
    );
    sheet.appendRow(<CellValue?>[
      _text(AppStrings.rank),
      _text(AppStrings.xlsServantName),
      _text('حضور مدارس الأحد'),
      _text('حضور اجتماع الخدمة'),
      _text('الافتقاد'),
      _text('الاعتراف'),
      _text('تحضير الدرس'),
      _text(AppStrings.xlsServantTotal),
    ]);

    for (var i = 0; i < ranked.length; i++) {
      final r = ranked[i];
      sheet.appendRow(<CellValue?>[
        IntCellValue(i + 1),
        _text(r.servantName),
        IntCellValue(r.sundaySchool),
        IntCellValue(r.servantMeeting),
        IntCellValue(r.visit),
        IntCellValue(r.confession),
        IntCellValue(r.prepsCount),
        IntCellValue(totalOf(r)),
      ]);
    }
    _addLegend(book, const <String>[
      'كل رقم = عدد المرات اللي الخادم عمل فيها الممارسة الروحية دي في الشهر',
      'مجموع الممارسات الروحية = مدارس الأحد + اجتماع الخدمة + الافتقاد + الاعتراف (من غير تحضير الدرس)',
      'الترتيب = الأكتر في الممارسات الروحية أولًا. الذهبي والفضي والبرونزي = أول ٣',
      AppStrings.xlsLegendFilter,
    ]);
    return _encode(book);
  }

  // ------------------------------------------------------- friendly helpers

  /// One decimal, kept as a number so the column still sorts and filters.
  static DoubleCellValue _pct(double value) =>
      DoubleCellValue(double.parse(value.toStringAsFixed(1)));

  /// ممتاز / جيد / محتاج متابعة for an attendance percentage.
  @visibleForTesting
  static String levelOf(double pct) => pct >= 75
      ? AppStrings.xlsLevelExcellent
      : pct >= 50
          ? AppStrings.xlsLevelGood
          : AppStrings.xlsLevelFollowUp;

  /// The lines every sheet opens with: the report's name, what it covers and
  /// when it was made, then [info] (the summary), then a blank row. They are
  /// single-cell rows, so [_formatAsTable] still finds the real header below.
  static void _banner(
    Sheet sheet,
    String title, {
    String? scope,
    List<String> info = const <String>[],
  }) {
    sheet.appendRow(<CellValue?>[_text(title)]);
    sheet.appendRow(<CellValue?>[
      _text(<String>[
        if (scope != null && scope.isNotEmpty) scope,
        '${AppStrings.xlsExportedOn}: ${AppDateUtils.formatDate(DateTime.now())}',
      ].join('   •   ')),
    ]);
    for (final line in info) {
      sheet.appendRow(<CellValue?>[_text(line)]);
    }
    sheet.appendRow(<CellValue?>[]);
  }

  /// Count, average, best, and who needs a follow-up, for children rows.
  static List<String> _childSummary(
    Iterable<({String name, double pct})> items,
  ) {
    final list = items.toList();
    if (list.isEmpty) return const <String>[];
    final avg = list.fold<double>(0, (a, i) => a + i.pct) / list.length;
    final best = list.reduce((a, b) => b.pct > a.pct ? b : a);
    final follow = [
      for (final i in list)
        if (i.pct < 50) i.name,
    ];
    return <String>[
      '${AppStrings.childrenCount}: ${list.length}   •   '
          '${AppStrings.xlsAverage(avg)}   •   '
          '${AppStrings.xlsBest(best.name, best.pct)}',
      AppStrings.xlsNeedFollowUp(follow),
    ];
  }

  /// The «اقرأني» sheet: a few plain lines on how to read the report.
  static void _addLegend(Excel book, List<String> lines) {
    final sheet = book[AppStrings.xlsHowToRead];
    sheet.isRTL = true;
    sheet.appendRow(<CellValue?>[_text(AppStrings.xlsHowToRead)]);
    sheet.appendRow(<CellValue?>[]);
    for (final line in lines) {
      sheet.appendRow(<CellValue?>[_text(line)]);
    }
    sheet.setColumnWidth(0, 95);
    final wrap = CellStyle(
      textWrapping: TextWrapping.WrapText,
      verticalAlign: VerticalAlign.Center,
    );
    for (var r = 0; r < sheet.rows.length; r++) {
      final cell =
          sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r));
      cell.cellStyle = r == 0
          ? CellStyle(
              bold: true,
              fontSize: 14,
              fontColorHex: ExcelColor.fromHexString('#1F3A5F'),
            )
          : wrap;
      if (r >= 2) sheet.setRowHeight(r, 30);
    }
  }

  // ------------------------------------------------------------------ helpers

  /// Writes [rows] grouped by class: the first sheet holds everyone, class
  /// after class (no separator rows, so its column filters work), and when
  /// there is more than one class each class also gets a sheet of its own.
  /// [cells] gets each row and its position inside its class (for a rank
  /// that restarts per class). Rows keep their order inside a class.
  /// Each row's place within its class, for [rows] already best first.
  static Map<T, int> _placesByClass<T>(
    List<T> rows, {
    required String Function(T row) classOf,
    required bool Function(T a, T b) tied,
  }) {
    final groups = <String, List<T>>{};
    for (final row in rows) {
      (groups[classOf(row)] ??= <T>[]).add(row);
    }
    final result = Map<T, int>.identity();
    for (final group in groups.values) {
      final places = sharedPlaces<T>(group, tied);
      for (var i = 0; i < group.length; i++) {
        result[group[i]] = places[i];
      }
    }
    return result;
  }

  /// «التقرير الشامل», one sheet per class: rank (restarting in each class,
  /// [rows] best first), class and child, then [header]/[cells], then the
  /// attendance % and its level. The banner names the class and [scope].
  static void _overallByClass<T>(
    Excel book,
    Sheet sheet,
    List<T> rows, {
    required String? scope,
    required String Function(T) className,
    required String Function(T) childName,
    required double Function(T) pctOf,
    required bool Function(T, T) tied,
    required List<CellValue?> header,
    required List<CellValue?> Function(T) cells,
    bool rankTogether = false,
  }) {
    final places = _placesByClass<T>(rows, classOf: className, tied: tied);
    List<CellValue?> line(T row, int place) => <CellValue?>[
          IntCellValue(place),
          _text(className(row)),
          _text(childName(row)),
          ...cells(row),
          _pct(pctOf(row)),
          _text(levelOf(pctOf(row))),
        ];
    final together = rankTogether ? sharedPlaces<T>(rows, tied) : null;
    _writeByClass<T>(
      book,
      sheet,
      banner: (target, rs, cls) => _banner(
        target,
        AppStrings.overallReport,
        scope: <String>[
          if (cls != null) '${AppStrings.classLabel}: $cls',
          if (scope != null && scope.isNotEmpty) scope,
        ].join('   •   '),
        info: _childSummary(rs.map((r) => (name: childName(r), pct: pctOf(r)))),
      ),
      header: <CellValue?>[
        _text(AppStrings.rank),
        _text(AppStrings.classLabel),
        _text(AppStrings.childName),
        ...header,
        _text(AppStrings.xlsAttendancePct),
        _text(AppStrings.xlsLevel),
      ],
      rows: rows,
      classOf: className,
      cells: (row, _) => line(row, places[row]!),
      mainLines: together == null
          ? null
          : [for (var i = 0; i < rows.length; i++) line(rows[i], together[i])],
    );
  }

  /// The whole list on [main] (class by class, or [mainLines] as they are),
  /// then a sheet per class when there are several.
  static void _writeByClass<T>(
    Excel book,
    Sheet main, {
    required List<CellValue?> header,
    required List<T> rows,
    required String Function(T row) classOf,
    required List<CellValue?> Function(T row, int indexInClass) cells,
    void Function(Sheet sheet, List<T> rows, String? className)? banner,
    List<List<CellValue?>>? mainLines,
  }) {
    final groups = <String, List<T>>{};
    for (final row in rows) {
      (groups[classOf(row)] ??= <T>[]).add(row);
    }
    final names = groups.keys.toList()..sort(compareClassNames);

    banner?.call(main, rows, null);
    main.appendRow(header);
    if (mainLines != null) {
      mainLines.forEach(main.appendRow);
    } else {
      for (final name in names) {
        final group = groups[name]!;
        for (var i = 0; i < group.length; i++) {
          main.appendRow(cells(group[i], i));
        }
      }
    }
    if (names.length < 2) return;

    final used = <String>{...book.tables.keys};
    for (final name in names) {
      final sheet = book[_sheetName(name, used)];
      final group = groups[name]!;
      banner?.call(sheet, group, name);
      sheet.appendRow(header);
      for (var i = 0; i < group.length; i++) {
        sheet.appendRow(cells(group[i], i));
      }
    }
  }

  static final _classPattern = RegExp(r'^\s*(\d+)\s*(ولاد|بنات)\s*$');

  /// Class names in the app's order: "3 ولاد", "3 بنات", "4 ولاد"...;
  /// names that do not follow that pattern come after, alphabetically.
  @visibleForTesting
  static int compareClassNames(String a, String b) {
    final ma = _classPattern.firstMatch(a);
    final mb = _classPattern.firstMatch(b);
    if (ma != null && mb != null) {
      final ya = int.parse(ma.group(1)!);
      final yb = int.parse(mb.group(1)!);
      if (ya != yb) return ya.compareTo(yb);
      final boysA = ma.group(2) == 'ولاد';
      final boysB = mb.group(2) == 'ولاد';
      if (boysA != boysB) return boysA ? -1 : 1;
      return 0;
    }
    if (ma != null) return -1;
    if (mb != null) return 1;
    return a.compareTo(b);
  }

  /// A valid, unused sheet name: at most 31 characters, none of : \ / ? * [ ].
  static String _sheetName(String name, Set<String> used) {
    var base = name.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
    if (base.isEmpty) base = '-';
    if (base.length > 31) base = base.substring(0, 31);
    var candidate = base;
    for (var n = 2; used.contains(candidate); n++) {
      final suffix = ' ($n)';
      candidate = base.length + suffix.length > 31
          ? base.substring(0, 31 - suffix.length) + suffix
          : base + suffix;
    }
    used.add(candidate);
    return candidate;
  }

  static (Excel, Sheet) _book(String sheetName) {
    final book = Excel.createExcel();
    final sheet = book[sheetName];
    book.setDefaultSheet(sheetName);
    // createExcel seeds a "Sheet1" that would otherwise ship empty.
    if (sheetName != 'Sheet1' && book.tables.containsKey('Sheet1')) {
      book.delete('Sheet1');
    }
    return (book, sheet);
  }

  static CellValue? _text(String? value) =>
      (value == null || value.isEmpty) ? null : TextCellValue(value);

  /// Gives every sheet the look of an Excel table: a coloured bold header,
  /// bordered cells, banded rows and sized columns. Every export goes through
  /// [_encode], so none is left plain.
  /// Styles each sheet as a table and returns its range per sheet name
  /// (header row to last row, every column), for the filter buttons.
  static Map<String, String> _formatAsTable(
    Excel book, {
    double minColumnWidth = 10,
    double? bodyRowHeight,
    Map<String, int> headerRows = const {},
  }) {
    final ranges = <String, String>{};
    final border = Border(
      borderStyle: BorderStyle.Thin,
      borderColorHex: ExcelColor.fromHexString('#B8C2CC'),
    );
    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#1F3A5F'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    CellStyle body(bool banded, {bool wrap = false}) => CellStyle(
          textWrapping: wrap ? TextWrapping.WrapText : null,
          backgroundColorHex:
              banded ? ExcelColor.fromHexString('#EEF3F8') : ExcelColor.none,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
          leftBorder: border,
          rightBorder: border,
          topBorder: border,
          bottomBorder: border,
        );

    CellStyle tint(String hex, {bool bold = true}) => CellStyle(
          bold: bold,
          backgroundColorHex: ExcelColor.fromHexString(hex),
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
          leftBorder: border,
          rightBorder: border,
          topBorder: border,
          bottomBorder: border,
        );
    // Traffic light for a % column and the level words; medals for the top 3.
    CellStyle? pctStyle(double v) => v >= 75
        ? tint('#D9EAD3')
        : v >= 50
            ? tint('#FFF2CC')
            : tint('#F4CCCC');
    CellStyle? levelStyle(String t) =>
        (t == AppStrings.xlsLevelExcellent || t == AppStrings.paidInFull)
            ? tint('#D9EAD3')
            : (t == AppStrings.xlsLevelGood || t == AppStrings.partialPay)
                ? tint('#FFF2CC')
                : (t == AppStrings.xlsLevelFollowUp ||
                        t == AppStrings.bookedNoPay ||
                        t == AppStrings.tripNotBooked)
                    ? tint('#F4CCCC')
                    : null;
    CellStyle? medalStyle(num v) => v == 1
        ? tint('#FFD966')
        : v == 2
            ? tint('#D9D9D9')
            : v == 3
                ? tint('#F4B183')
                : null;

    for (final entry in book.tables.entries) {
      final sheet = entry.value;
      sheet.isRTL = true;
      final rows = sheet.rows;
      if (rows.isEmpty) continue;

      bool filled(Data? c) => c?.value != null && '${c!.value}'.isNotEmpty;
      // The header is the first row that has more than one filled cell; rows
      // before it are titles and stay as they are.
      // One named in [headerRows] has headings over its header instead.
      final given = headerRows[entry.key];
      final headerRow =
          given ?? rows.indexWhere((r) => r.where(filled).length > 1);
      if (headerRow < 0) continue;

      final columns = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
      final widths = List<double>.filled(columns, minColumnWidth);

      // The lines above the table: a big title, then the scope and summary
      // lines, each spread over the table's full width.
      for (var r = 0; r < headerRow; r++) {
        if (!rows[r].any(filled)) continue;
        if (given != null) {
          for (var c = 0; c < columns; c++) {
            sheet
                .cell(
                    CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
                .cellStyle = headerStyle;
          }
          continue;
        }
        final cell =
            sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r));
        cell.cellStyle = r == 0
            ? CellStyle(
                bold: true,
                fontSize: 16,
                fontColorHex: ExcelColor.white,
                backgroundColorHex: ExcelColor.fromHexString('#1F3A5F'),
                horizontalAlign: HorizontalAlign.Center,
                verticalAlign: VerticalAlign.Center,
              )
            : CellStyle(
                fontSize: 11,
                backgroundColorHex: ExcelColor.fromHexString('#EEF3F8'),
                horizontalAlign: HorizontalAlign.Center,
                verticalAlign: VerticalAlign.Center,
                textWrapping: TextWrapping.WrapText,
              );
        sheet.setRowHeight(r, r == 0 ? 30 : 24);
        if (columns > 1) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
            CellIndex.indexByColumnRow(columnIndex: columns - 1, rowIndex: r),
          );
        }
      }
      final headings = <String>[
        for (var c = 0; c < columns; c++)
          c < rows[headerRow].length && filled(rows[headerRow][c])
              ? '${rows[headerRow][c]!.value}'
              : '',
      ];
      var lastRow = headerRow;
      for (var r = rows.length - 1; r > headerRow; r--) {
        if (rows[r].any(filled)) {
          lastRow = r;
          break;
        }
      }
      ranges[entry.key] = '${columnLetter(0)}${headerRow + 1}:'
          '${columnLetter(columns - 1)}${lastRow + 1}';

      for (var r = headerRow; r < rows.length; r++) {
        final cells = rows[r];
        final isGroupRow = r > headerRow && cells.where(filled).length == 1;
        final isBlank = cells.where(filled).isEmpty;
        if (isBlank) continue;
        for (var c = 0; c < columns; c++) {
          final cell = sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r),
          );
          if (r == headerRow) {
            cell.cellStyle = headerStyle;
          } else if (isGroupRow) {
            cell.cellStyle = headerStyle;
          } else {
            final value = c < cells.length ? cells[c]?.value : null;
            final heading = headings[c];
            CellStyle? special;
            if (value is DoubleCellValue || value is IntCellValue) {
              final n = value is DoubleCellValue
                  ? value.value
                  : (value as IntCellValue).value.toDouble();
              if (heading.contains('%')) {
                special = pctStyle(n);
              } else if (heading == AppStrings.rank) {
                special = medalStyle(n);
              }
            } else if (value is TextCellValue &&
                (heading == AppStrings.xlsLevel ||
                    heading == AppStrings.paymentStatus)) {
              special = levelStyle('$value');
            }
            cell.cellStyle = special ??
                body((r - headerRow).isEven, wrap: '$value'.contains('\n'));
          }
          // A heading on two lines is as wide as its longer one.
          final length = c < cells.length && filled(cells[c])
              ? '${cells[c]!.value}'
                  .split('\n')
                  .fold(0, (w, line) => line.length > w ? line.length : w)
              : 0;
          if (!isGroupRow && length + 4 > widths[c]) {
            widths[c] = (length + 4).toDouble();
          }
        }
      }
      for (var c = 0; c < columns; c++) {
        sheet.setColumnWidth(c, widths[c].clamp(10, 45).toDouble());
      }
      sheet.setRowHeight(headerRow, bodyRowHeight == null ? 32 : 36);
      if (bodyRowHeight != null) {
        for (var r = headerRow + 1; r <= lastRow; r++) {
          sheet.setRowHeight(r, bodyRowHeight);
        }
      }
      // Room for the filter button next to each heading.
      for (var c = 0; c < columns; c++) {
        if (widths[c] < 14) sheet.setColumnWidth(c, 14);
      }
    }
    return ranges;
  }

  static List<int> _encode(
    Excel book, {
    double minColumnWidth = 10,
    double? bodyRowHeight,
    Map<String, int> headerRows = const {},
    bool filterButtons = true,
  }) {
    final ranges = _formatAsTable(
      book,
      minColumnWidth: minColumnWidth,
      bodyRowHeight: bodyRowHeight,
      headerRows: headerRows,
    );
    final bytes = book.encode();
    if (bytes == null) {
      throw Exception(AppStrings.somethingWentWrong);
    }
    return withFilterButtons(bytes, ranges, buttons: filterButtons);
  }

  /// "A", "B", ... "Z", "AA" for a 0-based column.
  @visibleForTesting
  static String columnLetter(int index) {
    var n = index + 1;
    var out = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      out = String.fromCharCode(65 + r) + out;
      n = (n - 1) ~/ 26;
    }
    return out;
  }

  /// Adds Excel's filter buttons (AutoFilter) to the header row of each
  /// sheet in [ranges] (sheet name -> "A1:H40"). The excel package cannot
  /// write them, so the saved file's XML is patched: an `<autoFilter>` after
  /// the sheet data, and the hidden _FilterDatabase name Excel expects.
  /// Also keeps the header row in view while scrolling, which is all it does
  /// without [buttons].
  /// If anything about the file is unexpected, it is returned unchanged.
  @visibleForTesting
  static List<int> withFilterButtons(
    List<int> xlsx,
    Map<String, String> ranges, {
    bool buttons = true,
  }) {
    if (ranges.isEmpty) return xlsx;
    try {
      final zip = ZipDecoder().decodeBytes(xlsx);
      String? read(String name) {
        final f = zip.findFile(name);
        return f == null ? null : utf8.decode(f.content as List<int>);
      }

      final workbook = read('xl/workbook.xml');
      final rels = read('xl/_rels/workbook.xml.rels');
      if (workbook == null || rels == null) return xlsx;

      final targets = <String, String>{};
      for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(rels)) {
        final tag = m.group(0)!;
        final id = RegExp(r'Id="([^"]+)"').firstMatch(tag)?.group(1);
        final target = RegExp(r'Target="([^"]+)"').firstMatch(tag)?.group(1);
        if (id != null && target != null) {
          targets[id] =
              target.startsWith('/') ? target.substring(1) : 'xl/$target';
        }
      }

      final names = <String>[];
      final changed = <String, String>{};
      final sheetTags =
          RegExp(r'<sheet\b[^>]*/>').allMatches(workbook).toList();
      for (var i = 0; i < sheetTags.length; i++) {
        final tag = sheetTags[i].group(0)!;
        final name = _xmlUnescape(
            RegExp(r'name="([^"]*)"').firstMatch(tag)?.group(1) ?? '');
        final rid = RegExp(r'r:id="([^"]+)"').firstMatch(tag)?.group(1);
        final ref = ranges[name];
        final path = rid == null ? null : targets[rid];
        if (ref == null || path == null) continue;
        final xml = changed[path] ?? read(path);
        if (xml == null ||
            xml.contains('<autoFilter') ||
            !xml.contains('</sheetData>')) {
          continue;
        }
        changed[path] = _freezeRows(
          buttons
              ? xml.replaceFirst(
                  '</sheetData>', '</sheetData><autoFilter ref="$ref"/>')
              : xml,
          int.tryParse(
                  RegExp(r'^[A-Z]+(\d+)').firstMatch(ref)?.group(1) ?? '') ??
              1,
        );
        if (!buttons) continue;
        final abs = ref.split(':').map((c) {
          final m = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(c)!;
          return '\$${m.group(1)}\$${m.group(2)}';
        }).join(':');
        final quoted = "'${name.replaceAll("'", "''")}'";
        names.add('<definedName name="_xlnm._FilterDatabase" '
            'localSheetId="$i" hidden="1">'
            '${_xmlEscape('$quoted!$abs')}</definedName>');
      }
      if (changed.isEmpty) return xlsx;

      // Exactly one <definedNames> may exist: the excel package already
      // writes an empty <definedNames/>, so fill that one (a second block
      // makes Excel report the file as damaged).
      var newWorkbook = workbook;
      if (names.isNotEmpty) {
        final list = names.join();
        if (workbook.contains('<definedNames/>')) {
          newWorkbook = workbook.replaceFirst(
              '<definedNames/>', '<definedNames>$list</definedNames>');
        } else if (workbook.contains('<definedNames>')) {
          newWorkbook =
              workbook.replaceFirst('<definedNames>', '<definedNames>$list');
        } else {
          newWorkbook = workbook.replaceFirst(
              '</sheets>', '</sheets><definedNames>$list</definedNames>');
        }
      }
      changed['xl/workbook.xml'] = newWorkbook;

      final out = Archive();
      for (final file in zip.files) {
        final text = changed[file.name];
        if (text == null) {
          out.addFile(file);
        } else {
          final data = utf8.encode(text);
          out.addFile(ArchiveFile(file.name, data.length, data));
        }
      }
      return ZipEncoder().encode(out) ?? xlsx;
    } catch (_) {
      return xlsx;
    }
  }

  /// Keeps the rows down to the table's heading ([rows] of them) in view while
  /// scrolling. Left unchanged if the sheet's view is not the plain shape the
  /// excel package writes.
  static String _freezeRows(String xml, int rows) {
    if (rows < 1 || xml.contains('<pane ')) return xml;
    final view = RegExp(r'<sheetView\b([^>]*?)\s*/>').firstMatch(xml);
    if (view == null) return xml;
    return xml.replaceRange(
      view.start,
      view.end,
      '<sheetView${view.group(1)}><pane ySplit="$rows" '
      'topLeftCell="A${rows + 1}" activePane="bottomLeft" state="frozen"/>'
      '<selection pane="bottomLeft"/></sheetView>',
    );
  }

  /// Opens every sheet right to left and prints it landscape on A4, all its
  /// columns on one page. The excel package has no page setup and drops
  /// [Sheet.isRTL] when it saves, so the file's XML is patched; a file of an
  /// unexpected shape is returned unchanged.
  static List<int> _arabicPage(List<int> xlsx) {
    try {
      final out = Archive();
      for (final file in ZipDecoder().decodeBytes(xlsx).files) {
        if (!file.name.startsWith('xl/worksheets/sheet')) {
          out.addFile(file);
          continue;
        }
        final xml = utf8.decode(file.content as List<int>);
        final margins = RegExp(r'<pageMargins\b[^>]*/>').firstMatch(xml);
        final root = RegExp(r'<worksheet\b[^>]*>').firstMatch(xml);
        if (margins == null ||
            root == null ||
            xml.contains('<sheetPr') ||
            xml.contains('<pageSetup')) {
          return xlsx;
        }
        final data = utf8.encode(
          '${xml.substring(0, root.end)}'
          '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>'
          '${xml.substring(root.end, margins.end).replaceFirst('<sheetView ', '<sheetView rightToLeft="1" ')}'
          '<pageSetup paperSize="9" orientation="landscape" '
          'fitToWidth="1" fitToHeight="0"/>'
          '${xml.substring(margins.end)}',
        );
        out.addFile(ArchiveFile(file.name, data.length, data));
      }
      return ZipEncoder().encode(out) ?? xlsx;
    } catch (_) {
      return xlsx;
    }
  }

  static String _xmlEscape(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _xmlUnescape(String v) => v
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}

/// One child's chosen months added together, for
/// [ExcelService.monthlyWorkbook].
class _MonthlyChild {
  _MonthlyChild(List<ChildMonthlyReport> rows)
      : name = rows.first.childName,
        className = rows.first.className,
        gender = rows.first.gender,
        attended = rows.fold(0, (a, r) => a + r.sessionsAttended),
        held = rows.fold(0, (a, r) => a + r.sessionsTotal),
        points = rows.fold(0, (a, r) => a + r.total);

  final String name;
  final String className;
  final Gender gender;
  final int attended;
  final int held;
  final int points;

  double get percentage => percentOf(attended, held);
}
