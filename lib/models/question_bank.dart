/// بنك أسئلة مهيكَل: أوراق كاملة مفرّعة سؤالاً سؤالاً (منطوق/محتوى/فروع/
/// نقاط/درجات) لكل صف ومادة، تُدرَج في الورقة الحالية بترتيب المصدر ثم
/// تبقى قابلة للتحرير الكامل كبقية الأسئلة.
///
/// مصدر البيانات ملف أصل (asset) واحد `assets/question_bank.json`:
///
/// ```json
/// {
///   "version": 1,
///   "papers": [
///     {"id": "...", "grade": "middle3", "subject": "الرياضيات",
///      "examType": "midYear", "year": 2025, "title": "...",
///      "source": "...", "sourceUrl": "...", "instruction": "..."}
///   ],
///   "questions": [
///     {"id": "...", "paperId": "...", "order": 1,
///      "statement": "...", "body": "...", "marks": 20,
///      "points":   [{"text": "...", "kind": "plain", "marks": 0,
///                     "options": ["...", "..."]}],
///      "branches": [{"statement": "...", "body": "...", "marks": 10,
///                    "points": [{"text": "..."}]}]}
///   ]
/// }
/// ```
///
/// القراءة متسامحة في الحقول الإضافية، صارمة فقط في هوية الورقة/السؤال:
/// سجل بلا `id` أو ورقة بلا صف/مادة يُتجاهَل، وسؤال يشير إلى ورقة غير
/// معروفة يُتجاهَل — سجل تالف واحد لا يُسقط البنك كله.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'branch_item.dart';
import 'branch_model.dart';
import 'point_kind.dart';
import 'question_model.dart';
import 'question_option.dart';

/// نوع الورقة في البنك: نصف السنة أو نهاية السنة (فقط — لا شهري/تمهيدي).
enum BankExamType {
  midYear('midYear', 'نصف السنة'),
  finalYear('finalYear', 'نهاية السنة');

  const BankExamType(this.key, this.arabicLabel);

  final String key;
  final String arabicLabel;

  static BankExamType? parse(Object? value) {
    final normalized = value?.toString().trim() ?? '';
    for (final type in BankExamType.values) {
      if (type.key == normalized) {
        return type;
      }
    }
    return null;
  }
}

/// صفوف البنك ومفاتيحها في ملف البيانات، وتسمياتها العربية للعرض.
abstract final class BankGrades {
  static const Map<String, String> labels = <String, String>{
    'middle1': 'الأول المتوسط',
    'middle2': 'الثاني المتوسط',
    'middle3': 'الثالث المتوسط',
    'prep4sci': 'الرابع العلمي',
    'prep4lit': 'الرابع الأدبي',
    'prep5sci': 'الخامس العلمي',
    'prep5lit': 'الخامس الأدبي',
    'prep6sci': 'السادس العلمي',
    'prep6lit': 'السادس الأدبي',
  };

  /// ترتيب العرض الطبيعي للصفوف (المتوسط ثم الإعدادي).
  static const List<String> orderedKeys = <String>[
    'middle1',
    'middle2',
    'middle3',
    'prep4sci',
    'prep4lit',
    'prep5sci',
    'prep5lit',
    'prep6sci',
    'prep6lit',
  ];

  static String labelFor(String gradeKey) => labels[gradeKey] ?? gradeKey;

  /// يشتق مفتاح صف من نص الترويسة الحر (مثل «الثالث المتوسط» أو
  /// «السادس الأدبي»)؛ يعيد `null` إن لم يُتعرّف الصف.
  static String? keyFromArabicLabel(String arabic) {
    final text = arabic.trim();
    if (text.isEmpty) {
      return null;
    }
    // مطابقة مباشرة مع التسميات المعروفة أولاً.
    for (final entry in labels.entries) {
      if (entry.value == text) {
        return entry.key;
      }
    }
    const ordinals = <String, int>{
      'الأول': 1,
      'الاول': 1,
      'الثاني': 2,
      'الثالث': 3,
      'الرابع': 4,
      'الخامس': 5,
      'السادس': 6,
    };
    int? gradeNumber;
    for (final entry in ordinals.entries) {
      if (text.contains(entry.key)) {
        gradeNumber = entry.value;
        break;
      }
    }
    if (gradeNumber == null) {
      return null;
    }
    if (text.contains('متوسط')) {
      return gradeNumber <= 3 ? 'middle$gradeNumber' : null;
    }
    if (text.contains('إعدادي') || text.contains('اعدادي')) {
      if (gradeNumber < 4) {
        return null;
      }
      final branch = (text.contains('أدبي') || text.contains('ادبي'))
          ? 'lit'
          : 'sci';
      return 'prep$gradeNumber$branch';
    }
    return null;
  }
}

/// ورقة كاملة في البنك (مجموعة أسئلة مرتّبة من مصدر واحد).
class BankPaper {
  const BankPaper({
    required this.id,
    required this.grade,
    required this.subject,
    required this.examType,
    required this.year,
    required this.title,
    this.source = '',
    this.sourceUrl = '',
    this.instruction = '',
  });

  final String id;

  /// مفتاح الصف (مثل `middle3` أو `prep6lit`) — انظر [BankGrades].
  final String grade;

  final String subject;
  final BankExamType examType;
  final int year;
  final String title;
  final String source;
  final String sourceUrl;

  /// ملاحظة الورقة الأصلية (الإجابة عن خمسة أسئلة فقط... إلخ).
  final String instruction;

  String get gradeLabel => BankGrades.labelFor(grade);

  /// يقرأ ورقة؛ يعيد `null` للسجل التالف (بلا هوية/صف/مادة/نوع).
  static BankPaper? tryFromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, Object?>.from(value);
    final id = _text(map['id']);
    final grade = _text(map['grade']);
    final subject = _text(map['subject']);
    final examType = BankExamType.parse(map['examType']);
    if (id.isEmpty || grade.isEmpty || subject.isEmpty || examType == null) {
      return null;
    }
    final rawYear = map['year'];
    final year = rawYear is num ? rawYear.toInt() : int.tryParse('$rawYear') ?? 0;
    return BankPaper(
      id: id,
      grade: grade,
      subject: subject,
      examType: examType,
      year: year,
      title: _text(map['title']),
      source: _text(map['source']),
      sourceUrl: _text(map['sourceUrl']),
      instruction: _text(map['instruction']),
    );
  }
}

/// نقطة واحدة داخل سؤال بنك أو أحد فروعه.
class BankPoint {
  const BankPoint({
    required this.text,
    this.kind = PointKind.plain,
    this.marks,
    this.options = const <String>[],
  });

  final String text;
  final PointKind kind;

  /// درجة النقطة إن ذُكرت في المصدر (`null` = بلا درجة معلنة).
  final double? marks;

  /// خيارات «اختيار من متعدد» الصريحة في البيانات (إن وُجدت).
  final List<String> options;

  static BankPoint? tryFromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, Object?>.from(value);
    final text = _text(map['text']);
    final options = <String>[
      for (final entry in _listFrom(map['options'])) _text(entry),
    ];
    if (text.isEmpty && options.every((option) => option.isEmpty)) {
      return null;
    }
    return BankPoint(
      text: text,
      kind: PointKind.parse(map['kind']),
      marks: _marks(map['marks']),
      options: options.isEmpty ? const <String>[] : options,
    );
  }

  /// يحوّل النقطة إلى عنصر ورقة جديد الهوية (كل إدراج يولّد هويات جديدة).
  BranchItem toBranchItem() {
    return BranchItem(
      text: text,
      kind: kind,
      options: kind == PointKind.multipleChoice && options.isNotEmpty
          ? <QuestionOption>[
              for (final option in options) QuestionOption(text: option),
            ]
          : null,
      marks: marks ?? 0,
    );
  }
}

/// فرع سؤال في البنك.
class BankBranch {
  const BankBranch({
    this.statement = '',
    this.body = '',
    this.marks,
    this.points = const <BankPoint>[],
  });

  final String statement;
  final String body;

  /// درجة الفرع إن ذُكرت في المصدر (`null` = صفر، فيُجمع من نقاطه).
  final double? marks;

  final List<BankPoint> points;

  static BankBranch? tryFromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, Object?>.from(value);
    final points = _pointsFrom(map['points']);
    return BankBranch(
      statement: _text(map['statement']),
      body: _text(map['body']),
      marks: _marks(map['marks']),
      points: points,
    );
  }

  BranchModel toBranchModel() {
    return BranchModel(
      content: BranchContent(
        statement: statement,
        body: body,
        items: <BranchItem>[for (final point in points) point.toBranchItem()],
      ),
      marks: marks ?? 0,
    );
  }
}

/// سؤال بنك واحد بترتيبه الأصلي داخل أورقته.
class BankQuestion {
  const BankQuestion({
    required this.id,
    required this.paperId,
    required this.order,
    this.statement = '',
    this.body = '',
    this.marks,
    this.points = const <BankPoint>[],
    this.branches = const <BankBranch>[],
  });

  /// هوية البنك الثابتة (للاختيار والربط بالمنتقي — لا تُستخدم هويةً على
  /// الورقة؛ كل إدراج يولّد هويات جديدة عبر [toQuestionModel]).
  final String id;
  final String paperId;

  /// موضع السؤال في المصدر (1-based) — أساس ترتيب الإدراج.
  final int order;

  final String statement;
  final String body;

  /// درجة السؤال الصريحة في المصدر، تُثبّت عند الإدراج (`marksOverride`).
  /// `null` = الدرجة تُجمع تلقائياً من الفروع والنقاط.
  final double? marks;

  final List<BankPoint> points;
  final List<BankBranch> branches;

  static BankQuestion? tryFromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, Object?>.from(value);
    final id = _text(map['id']);
    final paperId = _text(map['paperId']);
    if (id.isEmpty || paperId.isEmpty) {
      return null;
    }
    final rawOrder = map['order'];
    final order = rawOrder is num
        ? rawOrder.toInt()
        : int.tryParse('$rawOrder') ?? 0;
    final points = _pointsFrom(map['points']);
    final branches = _branchesFrom(map['branches']);
    return BankQuestion(
      id: id,
      paperId: paperId,
      order: order,
      statement: _text(map['statement']),
      body: _text(map['body']),
      marks: _marks(map['marks']),
      points: points,
      branches: branches,
    );
  }

  /// ملخص قصير للمعاينة في المنتقي: المنطوق وإلا أول فرع وإلا أول نقطة.
  String get previewText {
    if (statement.trim().isNotEmpty) {
      return statement.trim();
    }
    for (final branch in branches) {
      if (branch.statement.trim().isNotEmpty) {
        return branch.statement.trim();
      }
    }
    for (final point in points) {
      if (point.text.trim().isNotEmpty) {
        return point.text.trim();
      }
    }
    return body.trim();
  }

  /// يحوّل السؤال إلى سؤال ورقة بهويات جديدة كلياً (سؤال/فروع/نقاط/خيارات)
  /// ورقم موضع يُعاد حسابه من موقع الإدراج — المحتوى والدرجات كما في المصدر.
  QuestionModel toQuestionModel({required int questionNumber}) {
    return QuestionModel(
      questionNumber: questionNumber < 1 ? 1 : questionNumber,
      statement: statement,
      body: body,
      marksOverride: marks,
      items: <BranchItem>[for (final point in points) point.toBranchItem()],
      branches: <BranchModel>[
        for (final branch in branches) branch.toBranchModel(),
      ],
    );
  }

}

/// بنك الأسئلة كاملاً: أوراقه وأسئلته المفرّعة.
class QuestionBank {
  const QuestionBank({
    required this.papers,
    required this.questions,
    this.version = 1,
  });

  final List<BankPaper> papers;
  final List<BankQuestion> questions;
  final int version;

  static const QuestionBank empty = QuestionBank(
    papers: <BankPaper>[],
    questions: <BankQuestion>[],
  );

  /// يقرأ البنك من نص JSON. الجذر التالف يرمي [FormatException]، أما
  /// السجلات التالفة فرادى فتُتجاهَل (انظر ترويسة الملف).
  factory QuestionBank.fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('QuestionBank: جذر البيانات يجب أن يكون خريطة.');
    }
    final root = Map<String, Object?>.from(decoded);
    final rawPapers = root['papers'];
    final rawQuestions = root['questions'];
    if (rawPapers is! List || rawQuestions is! List) {
      throw const FormatException(
        'QuestionBank: حقلا papers وquestions يجب أن يكونا قائمتين.',
      );
    }
    final papers = <BankPaper>[];
    for (final entry in rawPapers) {
      final paper = BankPaper.tryFromMap(entry);
      if (paper != null) {
        papers.add(paper);
      }
    }
    final paperIds = <String>{for (final paper in papers) paper.id};
    final questions = <BankQuestion>[];
    for (final entry in rawQuestions) {
      final question = BankQuestion.tryFromMap(entry);
      if (question != null && paperIds.contains(question.paperId)) {
        questions.add(question);
      }
    }
    final rawVersion = root['version'];
    return QuestionBank(
      papers: papers,
      questions: questions,
      version: rawVersion is num ? rawVersion.toInt() : 1,
    );
  }

  /// الصفوف التي فيها أوراق فعلاً، بترتيب العرض الطبيعي.
  List<String> get availableGrades {
    final result = <String>[];
    for (final key in BankGrades.orderedKeys) {
      if (papers.any((paper) => paper.grade == key)) {
        result.add(key);
      }
    }
    for (final paper in papers) {
      if (!result.contains(paper.grade)) {
        result.add(paper.grade);
      }
    }
    return result;
  }

  /// مواد صف معيّن موجودة في البنك (أبجدياً).
  List<String> subjectsForGrade(String grade) {
    final subjects = <String>{
      for (final paper in papers)
        if (paper.grade == grade) paper.subject,
    }.toList()
      ..sort();
    return subjects;
  }

  /// أوراق مطابقة للمرشحات (الصف إلزامي منطقياً؛ المادة ونوع الورقة
  /// اختياريان)، الأحدث سنة أولاً ثم بترتيب المصدر.
  List<BankPaper> papersFor({
    String? grade,
    String? subject,
    BankExamType? examType,
  }) {
    final filtered = papers.where((paper) {
      if (grade != null && paper.grade != grade) {
        return false;
      }
      if (subject != null && subject.isNotEmpty && paper.subject != subject) {
        return false;
      }
      if (examType != null && paper.examType != examType) {
        return false;
      }
      return true;
    }).toList();
    filtered.sort((a, b) {
      final byYear = b.year.compareTo(a.year);
      return byYear != 0 ? byYear : a.id.compareTo(b.id);
    });
    return filtered;
  }

  /// أسئلة ورقة بترتيب المصدر (`order` ثم كما وردت في الملف).
  List<BankQuestion> questionsForPaper(String paperId) {
    final indexed = <(int, BankQuestion)>[];
    for (var i = 0; i < questions.length; i++) {
      if (questions[i].paperId == paperId) {
        indexed.add((i, questions[i]));
      }
    }
    indexed.sort((a, b) {
      final byOrder = a.$2.order.compareTo(b.$2.order);
      return byOrder != 0 ? byOrder : a.$1.compareTo(b.$1);
    });
    return <BankQuestion>[for (final entry in indexed) entry.$2];
  }

  BankQuestion? questionById(String id) {
    for (final question in questions) {
      if (question.id == id) {
        return question;
      }
    }
    return null;
  }

  BankPaper? paperById(String id) {
    for (final paper in papers) {
      if (paper.id == id) {
        return paper;
      }
    }
    return null;
  }
}

String _text(Object? value) => value?.toString().trim() ?? '';

double? _marks(Object? value) {
  final parsed =
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
  return parsed == null || !parsed.isFinite || parsed < 0 ? null : parsed;
}

List<Object?> _listFrom(Object? value) {
  return value is List ? value.cast<Object?>() : const <Object?>[];
}

List<BankPoint> _pointsFrom(Object? value) {
  final points = <BankPoint>[];
  for (final entry in _listFrom(value)) {
    final point = BankPoint.tryFromMap(entry);
    if (point != null) {
      points.add(point);
    }
  }
  return points;
}

List<BankBranch> _branchesFrom(Object? value) {
  final branches = <BankBranch>[];
  for (final entry in _listFrom(value)) {
    final branch = BankBranch.tryFromMap(entry);
    if (branch != null) {
      branches.add(branch);
    }
  }
  return branches;
}

/// تحميل بنك الأسئلة من الأصول المدمجة في التطبيق.
abstract final class QuestionBankRepository {
  static const String assetPath = 'assets/question_bank.json';

  static Future<QuestionBank> load() async {
    final source = await rootBundle.loadString(assetPath);
    return QuestionBank.fromJsonString(source);
  }
}
