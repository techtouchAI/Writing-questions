// الشريط السياقي السفلي في المعاينة: أدوات الكتابة اليومية (سؤال/فرع/
// نقطة جدد، الدرجة بحقل مباشر، معادلة بصرية، حذف المحدَّد صراحة) من مكان
// واحد ثابت خارج هندسة الورقة — مسار الكتابة المبسّط «الورقة هي المحرّر».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:writing_questions_app/models/branch_model.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';
import 'package:writing_questions_app/views/widgets/visual_equation_editor.dart';
import 'package:writing_questions_app/views/wizard/exam_preview_screen.dart';

ExamDocument _document() {
  return ExamDocument(
    name: 'شريط سياقي',
    header: ExamHeaderModel.initial(subject: 'اللغة العربية'),
    questions: <QuestionModel>[
      QuestionModel(
        id: 'q1',
        questionNumber: 1,
        statement: 'نص السؤال',
        branches: <BranchModel>[
          BranchModel(
            id: 'q1a',
            content: BranchContent(statement: 'منطوق الفرع'),
          ),
        ],
      ),
    ],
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

Future<void> _pumpPreview(
    WidgetTester tester, ExamWizardController controller) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_preview(controller));
  // سطح الورقة يرسم من خطة المحرك وحسمها غير متزامن.
  await tester.pumpAndSettle();
}

Finder _ctx(String key) => find.byKey(ValueKey<String>(key));

void main() {
  testWidgets('ينشئ فرعاً ونقطة وسؤالاً ويكتب درجة السؤال مباشرة',
      (tester) async {
    final controller = ExamWizardController(document: _document());
    addTearDown(controller.dispose);
    await _pumpPreview(tester, controller);

    // تحديد السؤال بالنقر على منطوقه في الورقة.
    await tester.tap(find.byKey(const ValueKey<String>('statement-q1')));
    await tester.pump();
    expect(_ctx('ctx-add-branch'), findsOneWidget);

    // فرع جديد بلمسة من الشريط، ويصير هو المحدَّد.
    await tester.tap(_ctx('ctx-add-branch'));
    await tester.pumpAndSettle();
    expect(controller.questions.single.branches, hasLength(2));

    // إعادة تحديد السؤال وكتابة درجته في حقل الشريط — لا حوار.
    await tester.tap(find.byKey(const ValueKey<String>('statement-q1')));
    await tester.pump();
    await tester.enterText(_ctx('ctx-marks-field'), '15');
    await tester.pump();
    expect(controller.questions.single.marksOverride, 15);

    // نقطة على مستوى السؤال المحدَّد.
    await tester.tap(_ctx('ctx-add-point'));
    await tester.pumpAndSettle();
    expect(controller.questions.single.items, hasLength(1));

    // سؤال جديد كامل من الشريط نفسه.
    await tester.tap(_ctx('ctx-add-question'));
    await tester.pumpAndSettle();
    expect(controller.questions, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('درجة الفرع من الشريط وحذفه بالتحديد الصريح', (tester) async {
    final controller = ExamWizardController(document: _document());
    addTearDown(controller.dispose);
    await _pumpPreview(tester, controller);

    // تحديد الفرع بالنقر على منطوقه: حقل الدرجة يستهدف الفرع.
    await tester.tap(find.byKey(const ValueKey<String>('branch-statement-q1a')));
    await tester.pump();
    await tester.enterText(_ctx('ctx-marks-field'), '5');
    await tester.pump();
    expect(
      controller.document.branchAt(
        const BranchRef(questionIndex: 0, branchIndex: 0),
      ).marks,
      5,
    );

    // الحذف من الشريط يعمل على الفرع المحدَّد صراحة.
    await tester.tap(_ctx('ctx-delete'));
    await tester.pumpAndSettle();
    expect(controller.questions.single.branches, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('زر المعادلة يفتح المحرّر البصري للحقل النشط', (tester) async {
    final controller = ExamWizardController(document: _document());
    addTearDown(controller.dispose);
    await _pumpPreview(tester, controller);

    await tester.tap(find.byKey(const ValueKey<String>('statement-q1')));
    await tester.pump();
    await tester.tap(_ctx('ctx-math'));
    await tester.pumpAndSettle();

    expect(find.byType(VisualEquationEditor), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
