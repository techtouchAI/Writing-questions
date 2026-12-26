// منتقي بنك الأسئلة في المعاينة: اختيار الصف والمادة يعرض الأوراق
// المفرّعة، وإدراج الورقة كاملة أو سؤالاً منفرداً يملأ الورقة الحالية
// بترتيب المصدر، واستبدال السؤال المحدد يبقيه في موضعه — وبعدها يبقى
// التحرير الكامل (المباشر على الورقة أو الخانات) ممكناً كالعادة.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/question_bank.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';
import 'package:writing_questions_app/views/wizard/exam_preview_screen.dart';
import 'package:writing_questions_app/views/wizard/question_bank_picker_sheet.dart';

const String _fixtureJson = r'''
{
  "version": 1,
  "papers": [
    {"id": "math3", "grade": "middle3", "subject": "الرياضيات",
     "examType": "midYear", "year": 2025, "title": "رياضيات ثالث متوسط"},
    {"id": "arabic6", "grade": "prep6lit", "subject": "اللغة العربية",
     "examType": "finalYear", "year": 2025, "title": "عربي سادس أدبي"}
  ],
  "questions": [
    {"id": "mq1", "paperId": "math3", "order": 1,
     "statement": "عرّف خمساً مما يأتي:", "marks": 20,
     "points": [{"text": "نقطة أولى"}]},
    {"id": "mq2", "paperId": "math3", "order": 2,
     "branches": [
       {"statement": "فرع من سؤال ثانٍ", "marks": 10}
     ]},
    {"id": "aq1", "paperId": "arabic6", "order": 1,
     "statement": "الأدب والنصوص",
     "branches": [{"statement": "من هو الأديب؟", "marks": 4}]}
  ]
}
''';

/// حarness يفتح المنتقي في ورقة سفلية حقيقية كما تفعل المعاينة.
Widget _sheetHarness(
  ExamWizardController controller, {
  QuestionBank? bank,
  int? replaceIndex,
}) {
  return Directionality(
    textDirection: TextDirection.rtl,
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey<String>('open-bank'),
              onPressed: () {
                unawaited(showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => QuestionBankPickerSheet(
                    controller: controller,
                    bank: bank,
                    replaceIndex: replaceIndex,
                  ),
                ));
              },
              child: const Text('افتح البنك'),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _preview(ExamWizardController controller) {
  return Directionality(
    textDirection: TextDirection.rtl,
    child: MaterialApp(
      home: ChangeNotifierProvider<ExamWizardController>.value(
        value: controller,
        child: ExamPreviewScreen(onBackToQuestions: () {}),
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester, Widget widget) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

ExamWizardController _emptyController({
  String subject = 'الرياضيات',
  String grade = 'الثالث المتوسط',
}) {
  final controller = ExamWizardController(
    document: ExamDocument(
      name: 'ورقة بنك',
      header: ExamHeaderModel.initial(subject: subject).copyWith(grade: grade),
      questions: <QuestionModel>[QuestionModel(questionNumber: 1)],
    ),
  );
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  testWidgets('تصفية المنتقي بالصف تعرض أوراق الصف المختار فقط',
      (tester) async {
    final controller = _emptyController();
    final bank = QuestionBank.fromJsonString(_fixtureJson);
    await _pump(tester, _sheetHarness(controller, bank: bank));

    await tester.tap(_key('open-bank'));
    await tester.pumpAndSettle();

    // الصف من الترويسة (الثالث المتوسط) والمادة (الرياضيات) مضبوطان مسبقاً.
    expect(_key('bank-paper-math3'), findsOneWidget);
    expect(_key('bank-paper-arabic6'), findsNothing);

    // التبديل إلى السادس الأدبي يعرض ورقته ويخفي ورقة الرياضيات.
    await tester.tap(_key('bank-grade-prep6lit'));
    await tester.pumpAndSettle();
    expect(_key('bank-paper-arabic6'), findsOneWidget);
    expect(_key('bank-paper-math3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('إدراج سؤال منفرد يضعه بعد المحدد بالهوية والترتيب الصحيحين',
      (tester) async {
    final controller = ExamWizardController(
      document: ExamDocument(
        name: 'ورقة بنك',
        header: ExamHeaderModel.initial(subject: 'الرياضيات'),
        questions: <QuestionModel>[
          QuestionModel(id: 'existing', questionNumber: 1, statement: 'أصلي'),
        ],
      ),
    );
    addTearDown(controller.dispose);
    final bank = QuestionBank.fromJsonString(_fixtureJson);
    await _pump(
      tester,
      _sheetHarness(controller, bank: bank, replaceIndex: 0),
    );

    await tester.tap(_key('open-bank'));
    await tester.pumpAndSettle();

    // الورقة الأولى موسّعة افتراضياً: زر إدراج سؤالها الأول ظاهر.
    expect(_key('bank-insert-question-mq1'), findsOneWidget);
    expect(_key('bank-replace-question-mq1'), findsOneWidget);
    await tester.tap(_key('bank-insert-question-mq1'));
    await tester.pumpAndSettle();

    // أُغلق المنتقي وأُدرج السؤال بعد الأصلي بهوية جديدة.
    expect(_key('bank-insert-question-mq1'), findsNothing);
    expect(controller.questions, hasLength(2));
    expect(controller.questions[0].statement, 'أصلي');
    expect(controller.questions[1].statement, 'عرّف خمساً مما يأتي:');
    expect(controller.questions[1].marksOverride, 20);
    expect(controller.questions[1].id, isNot('mq1'));
    expect(controller.questions[1].id, isNot('existing'));
    expect(
      controller.questions.map((q) => q.questionNumber),
      <int>[1, 2],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('استبدال السؤال المحدد يبقيه في موضعه ويمسح محتواه القديم',
      (tester) async {
    final controller = ExamWizardController(
      document: ExamDocument(
        name: 'ورقة بنك',
        header: ExamHeaderModel.initial(subject: 'اللغة العربية'),
        questions: <QuestionModel>[
          QuestionModel(
            id: 'old',
            questionNumber: 1,
            statement: 'منطوق قديم',
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    final bank = QuestionBank.fromJsonString(_fixtureJson);
    await _pump(
      tester,
      _sheetHarness(controller, bank: bank, replaceIndex: 0),
    );

    await tester.tap(_key('open-bank'));
    await tester.pumpAndSettle();
    // الصف الأول المتاح في البنك هو الثالث المتوسط — نحول للسادس الأدبي.
    await tester.tap(_key('bank-grade-prep6lit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('bank-replace-question-aq1'));
    await tester.pumpAndSettle();
    await tester.tap(_key('bank-replace-question-aq1'));
    await tester.pumpAndSettle();

    expect(controller.questions, hasLength(1));
    expect(controller.questions.single.statement, 'الأدب والنصوص');
    expect(controller.questions.single.id, isNot('old'));
    expect(controller.questions.single.branches, hasLength(1));
    expect(
      controller.questions.single.branches.single.content.statement,
      'من هو الأديب؟',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('زر البنك في المعاينة يملأ الورقة الفارغة من الأصل المدمج كاملة',
      (tester) async {
    final controller = _emptyController();
    await _pump(tester, _preview(controller));

    // الزر متاح في شريط التطبيق حتى بلا أي تحديد.
    expect(_key('preview-question-bank'), findsOneWidget);
    await tester.tap(_key('preview-question-bank'));
    // تحميل الأصل الحقيقي غير متزامن: نضخّ وننتظر في المنطقة الحقيقية
    // بالتناوب حتى يظهر زر الورقة (نفس نمط asset_completion_race_test).
    for (var i = 0;
        i < 200 &&
            _key('bank-insert-paper-math-middle3-mid-2025')
                .evaluate()
                .isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    await tester.pumpAndSettle();

    // البنك الحقيقي محمّل من assets/question_bank.json، والصف والمادة
    // مضبوطان من الترويسة فتظهر ورقة رياضيات الثالث المتوسط.
    expect(_key('bank-insert-paper-math-middle3-mid-2025'), findsOneWidget);
    await tester.ensureVisible(
      _key('bank-insert-paper-math-middle3-mid-2025'),
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('bank-insert-paper-math-middle3-mid-2025'));
    await tester.pumpAndSettle();

    expect(controller.questions, hasLength(6));
    expect(
      controller.questions.first.branches.first.content.statement,
      contains('جد الحد المفقود'),
    );
    expect(
      controller.questions.map((q) => q.questionNumber),
      <int>[1, 2, 3, 4, 5, 6],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('زر بنك الأسئلة في الشريط السياقي يظهر عند تحديد سؤال',
      (tester) async {
    final controller = ExamWizardController(
      document: ExamDocument(
        name: 'ورقة بنك',
        header: ExamHeaderModel.initial(subject: 'اللغة العربية'),
        questions: <QuestionModel>[
          QuestionModel(
            id: 'q1',
            questionNumber: 1,
            statement: 'نص السؤال',
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await _pump(tester, _preview(controller));

    await tester.tap(find.byKey(const ValueKey<String>('statement-q1')));
    await tester.pump();
    expect(_key('ctx-question-bank'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
