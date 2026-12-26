// بنك الأسئلة المهيكَل: قراءة الأوراق المفرّعة وترتيبها وتصفيتها،
// وتحويل سؤال البنك إلى سؤال ورقة بهويات جديدة، ثم إدراجه/استبداله
// في الورقة الحالية عبر المتحكم كتابةً واحدة قابلة للتراجع.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/point_kind.dart';
import 'package:writing_questions_app/models/question_bank.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';

const String _fixtureJson = r'''
{
  "version": 1,
  "papers": [
    {"id": "math3", "grade": "middle3", "subject": "الرياضيات",
     "examType": "midYear", "year": 2025, "title": "رياضيات ثالث متوسط",
     "source": "مصدر تجريبي", "instruction": "أجب عن خمسة فقط"},
    {"id": "arabic6", "grade": "prep6lit", "subject": "اللغة العربية",
     "examType": "finalYear", "year": 2025, "title": "عربي سادس أدبي"}
  ],
  "questions": [
    {"id": "mq2", "paperId": "math3", "order": 2,
     "branches": [
       {"statement": "فرع أول", "marks": 10},
       {"statement": "فرع ثانٍ", "points": [{"text": "نقطة فرع"}]}
     ]},
    {"id": "mq1", "paperId": "math3", "order": 1,
     "statement": "عرّف خمساً مما يأتي:", "marks": 20,
     "points": [
       {"text": "اختر الصحيحة", "kind": "multipleChoice",
        "options": ["أ", "ب", "ج", "د"]},
       {"text": "نقطة عادية"}
     ]},
    {"id": "aq1", "paperId": "arabic6", "order": 1,
     "statement": "الأدب والنصوص", "marks": 30,
     "branches": [{"statement": "من هو الأديب؟", "marks": 4}]}
  ]
}
''';

QuestionBank _fixture() => QuestionBank.fromJsonString(_fixtureJson);

ExamWizardController _controllerWith(List<QuestionModel> questions) {
  return ExamWizardController(
    document: ExamDocument(
      name: 'اختبار البنك',
      header: ExamHeaderModel.initial(subject: 'الرياضيات'),
      questions: questions,
    ),
  );
}

Set<String> _allIdsOf(List<QuestionModel> questions) {
  final ids = <String>{};
  for (final question in questions) {
    ids.add(question.id);
    for (final item in question.items) {
      ids.add(item.id);
      for (final option in item.options) {
        ids.add(option.id);
      }
    }
    for (final branch in question.branches) {
      ids.add(branch.id);
      for (final item in branch.content.items) {
        ids.add(item.id);
        for (final option in item.options) {
          ids.add(option.id);
        }
      }
    }
  }
  return ids;
}

void main() {
  group('QuestionBank parsing and filtering', () {
    test('يرتّب أسئلة الورقة بترتيب المصدر ويصفّي بالأوراق', () {
      final bank = _fixture();

      expect(bank.availableGrades, <String>['middle3', 'prep6lit']);
      expect(bank.subjectsForGrade('middle3'), <String>['الرياضيات']);

      final mathPaper = bank.papersFor(grade: 'middle3').single;
      expect(mathPaper.examType, BankExamType.midYear);
      expect(
        bank.questionsForPaper(mathPaper.id).map((q) => q.id),
        <String>['mq1', 'mq2'],
      );

      expect(
        bank
            .papersFor(
              grade: 'prep6lit',
              subject: 'اللغة العربية',
              examType: BankExamType.finalYear,
            )
            .single
            .id,
        'arabic6',
      );
      expect(
        bank.papersFor(grade: 'prep6lit', subject: 'الرياضيات'),
        isEmpty,
      );
    });

    test('يتجاهل السجلات التالفة فرادى دون إسقاط البنك', () {
      final bank = QuestionBank.fromJsonString(r'''
      {
        "version": 1,
        "papers": [
          {"id": "ok", "grade": "middle1", "subject": "الأحياء",
           "examType": "midYear", "year": 2024, "title": "سليمة"},
          {"id": "bad", "grade": "middle1",
           "examType": "midYear", "year": 2024, "title": "بلا مادة"},
          "ليست خريطة"
        ],
        "questions": [
          {"id": "q1", "paperId": "ok", "order": 1, "marks": -5,
           "statement": "سؤال", "points": [{"text": " "}, {"text": "نقطة"}]},
          {"id": "q2", "paperId": "مجهولة", "order": 2, "statement": "يتيمة"},
          {"paperId": "ok", "order": 3, "statement": "بلا هوية"}
        ]
      }
      ''');
      expect(bank.papers.map((p) => p.id), <String>['ok']);
      // السؤال اليتيم وبلا الهوية سقطا، والدرجة السالبة صارت غائبة.
      expect(bank.questions, hasLength(1));
      expect(bank.questions.single.marks, isNull);
      expect(bank.questions.single.points, hasLength(1));
    });

    test('الجذر التالف يرمي FormatException', () {
      expect(
        () => QuestionBank.fromJsonString('[]'),
        throwsFormatException,
      );
      expect(
        () => QuestionBank.fromJsonString('{"papers": []}'),
        throwsFormatException,
      );
    });

    test('يشتق مفتاح الصف من نص الترويسة الحر', () {
      expect(BankGrades.keyFromArabicLabel('الثالث المتوسط'), 'middle3');
      expect(BankGrades.keyFromArabicLabel('الأول المتوسط'), 'middle1');
      expect(BankGrades.keyFromArabicLabel('السادس الأدبي'), 'prep6lit');
      expect(BankGrades.keyFromArabicLabel('الرابع العلمي'), 'prep4sci');
      expect(BankGrades.keyFromArabicLabel(''), isNull);
    });

    test('الملف المدمج الحقيقي سليم ومفرّع لكل أوراقه', () {
      final source = File('assets/question_bank.json').readAsStringSync();
      final bank = QuestionBank.fromJsonString(source);
      expect(bank.papers.length, greaterThanOrEqualTo(4));
      for (final grade in <String>[
        'middle1',
        'middle2',
        'middle3',
        'prep6lit',
      ]) {
        expect(bank.availableGrades, contains(grade), reason: grade);
      }
      for (final paper in bank.papers) {
        final questions = bank.questionsForPaper(paper.id);
        expect(questions, isNotEmpty, reason: paper.id);
        // قد لا تبدأ الورقة من 1 (ورقة عربي سادس أدبي صفحة ثانية: س4–س8)،
        // لكن ترتيب المصدر يجب أن يكون متزايداً دائماً.
        expect(questions.first.order, greaterThanOrEqualTo(1),
            reason: paper.id);
        for (var i = 1; i < questions.length; i++) {
          expect(
            questions[i].order,
            greaterThan(questions[i - 1].order),
            reason: paper.id,
          );
        }
      }
    });
  });

  group('BankQuestion.toQuestionModel', () {
    test('يولّد هويات جديدة كل مرة ويحفظ المحتوى والدرجات', () {
      final bank = _fixture();
      final source = bank.questionById('mq1')!;

      final first = source.toQuestionModel(questionNumber: 1);
      final second = source.toQuestionModel(questionNumber: 1);

      expect(first.id, isNot(second.id));
      expect(first.statement, 'عرّف خمساً مما يأتي:');
      expect(first.marksOverride, 20);
      expect(first.items, hasLength(2));
      expect(first.items.first.kind, PointKind.multipleChoice);
      expect(first.items.first.options.map((o) => o.text).toList(),
          <String>['أ', 'ب', 'ج', 'د']);
      expect(first.items.first.id, isNot(second.items.first.id));
      expect(
        first.items.first.options.first.id,
        isNot(second.items.first.options.first.id),
      );

      final withBranches = bank.questionById('mq2')!.toQuestionModel(
        questionNumber: 2,
      );
      expect(withBranches.branches, hasLength(2));
      expect(withBranches.branches.first.marks, 10);
      expect(
        withBranches.branches.last.content.items.single.text,
        'نقطة فرع',
      );
      expect(
        withBranches.branches.first.id,
        isNot(bank.questionById('mq2')!.toQuestionModel(questionNumber: 2).branches.first.id),
      );
    });
  });

  group('ExamWizardController bank insertion', () {
    test('إدراج ورقة كاملة في ورقة جديدة يستبدل السؤال الفارغ الوحيد', () {
      final bank = _fixture();
      final controller = _controllerWith(<QuestionModel>[
        QuestionModel(questionNumber: 1),
      ]);
      addTearDown(controller.dispose);

      final models = <QuestionModel>[
        for (var i = 0; i < bank.questionsForPaper('math3').length; i++)
          bank.questionsForPaper('math3')[i]
              .toQuestionModel(questionNumber: i + 1),
      ];
      final firstIndex = controller.insertQuestionsFromBank(models);

      expect(firstIndex, 0);
      expect(controller.questions, hasLength(2));
      expect(controller.questions[0].statement, 'عرّف خمساً مما يأتي:');
      expect(controller.questions[0].marksOverride, 20);
      expect(controller.questions[1].branches, hasLength(2));
      expect(
        controller.questions.map((q) => q.questionNumber),
        <int>[1, 2],
      );
      final ids = _allIdsOf(controller.questions);
      final total = controller.questions.fold<int>(
        0,
        (sum, q) =>
            sum +
            1 +
            q.items.length +
            q.items.fold<int>(0, (s, item) => s + item.options.length) +
            q.branches.fold<int>(
              0,
              (s, b) => s + 1 + b.content.items.length,
            ),
      );
      expect(ids, hasLength(total), reason: 'كل الهويات فريدة');

      // نقطة تراجع واحدة تعيد الورقة الفارغة كما كانت.
      expect(controller.canUndo, isTrue);
      controller.undo();
      expect(controller.questions, hasLength(1));
      expect(controller.questions.single.hasContent, isFalse);
    });

    test('إدراج السؤال نفسه مرتين يولّد نسختين بهويات مستقلة', () {
      final bank = _fixture();
      final controller = _controllerWith(<QuestionModel>[
        QuestionModel(questionNumber: 1, statement: 'سؤال موجود'),
      ]);
      addTearDown(controller.dispose);
      final model = bank.questionById('mq1')!.toQuestionModel(questionNumber: 2);

      controller.insertQuestionsFromBank(<QuestionModel>[model]);
      controller.insertQuestionsFromBank(<QuestionModel>[model]);

      expect(controller.questions, hasLength(3));
      expect(controller.questions[0].statement, 'سؤال موجود');
      expect(controller.questions[1].statement, 'عرّف خمساً مما يأتي:');
      expect(controller.questions[2].statement, 'عرّف خمساً مما يأتي:');
      expect(controller.questions[1].id, isNot(controller.questions[2].id));
      expect(
        controller.questions[1].items.first.id,
        isNot(controller.questions[2].items.first.id),
      );
      expect(
        controller.questions.map((q) => q.questionNumber),
        <int>[1, 2, 3],
      );
    });

    test('الإدراج عند موضع يُبقي ترتيب المصدر ويعيد الترقيم', () {
      final bank = _fixture();
      final controller = _controllerWith(<QuestionModel>[
        QuestionModel(questionNumber: 1, statement: 'أول'),
        QuestionModel(questionNumber: 2, statement: 'ثانٍ'),
      ]);
      addTearDown(controller.dispose);

      final firstIndex = controller.insertQuestionsFromBank(
        <QuestionModel>[
          bank.questionById('mq2')!.toQuestionModel(questionNumber: 99),
        ],
        atIndex: 1,
      );

      expect(firstIndex, 1);
      expect(controller.questions, hasLength(3));
      expect(controller.questions[1].branches, hasLength(2));
      expect(
        controller.questions.map((q) => q.questionNumber),
        <int>[1, 2, 3],
      );
      expect(controller.questions[2].statement, 'ثانٍ');
    });

    test('الاستبدال يحفظ موضع السؤال ورقمه ويغيّر محتواه بهوية جديدة', () {
      final bank = _fixture();
      final controller = _controllerWith(<QuestionModel>[
        QuestionModel(questionNumber: 1, statement: 'يبقى كما هو'),
        QuestionModel(questionNumber: 2, statement: 'قديم'),
      ]);
      addTearDown(controller.dispose);
      final oldId = controller.questions[1].id;

      final index = controller.replaceQuestionFromBank(
        1,
        bank.questionById('aq1')!.toQuestionModel(questionNumber: 7),
      );

      expect(index, 1);
      expect(controller.questions, hasLength(2));
      expect(controller.questions[0].statement, 'يبقى كما هو');
      expect(controller.questions[1].statement, 'الأدب والنصوص');
      expect(controller.questions[1].questionNumber, 2);
      expect(controller.questions[1].id, isNot(oldId));
      expect(controller.questions[1].branches.single.marks, 4);
    });

    test('النموذج الناتج يصلح للتسلسل (toMap/fromMap)', () {
      final bank = _fixture();
      final controller = _controllerWith(<QuestionModel>[
        QuestionModel(questionNumber: 1),
      ]);
      addTearDown(controller.dispose);
      controller.insertQuestionsFromBank(<QuestionModel>[
        bank.questionById('mq2')!.toQuestionModel(questionNumber: 1),
      ]);

      final restored = ExamDocument.fromMap(controller.document.toMap());
      expect(restored.questions.single.branches, hasLength(2));
      expect(
        restored.questions.single.branches.first.content.statement,
        'فرع أول',
      );
    });

  });
}
