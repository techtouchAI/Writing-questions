// خانات السؤال: الطريقة الثانية للكتابة بجانب الكتابة المباشرة على
// الورقة — تُفتح من الشريط السياقي للسؤال المحدد، وتُحفظ تعديلاتها فوراً
// في مكان السؤال وفروعه على الورقة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:writing_questions_app/models/branch_model.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';
import 'package:writing_questions_app/views/widgets/mixed_content_editor.dart';
import 'package:writing_questions_app/views/wizard/exam_preview_screen.dart';
import 'package:writing_questions_app/views/wizard/question_fields_sheet.dart';

ExamDocument _document() {
  return ExamDocument(
    name: 'خانات',
    header: ExamHeaderModel.initial(subject: 'اللغة العربية'),
    questions: <QuestionModel>[
      QuestionModel(
        id: 'q1',
        questionNumber: 1,
        statement: 'منطوق أصلي',
        branches: <BranchModel>[
          BranchModel(
            id: 'q1a',
            content: BranchContent(statement: 'منطوق الفرع الأصلي'),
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
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('تفتح من الشريط وتكتب المنطوق والدرجة والفروع والنقاط في مكانها',
      (tester) async {
    final controller = ExamWizardController(document: _document());
    addTearDown(controller.dispose);
    await _pumpPreview(tester, controller);

    // تحديد السؤال ثم فتح خاناته من الشريط السياقي.
    await tester.tap(find.byKey(const ValueKey<String>('statement-q1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('ctx-fields')));
    await tester.pumpAndSettle();

    expect(find.byType(QuestionFieldsSheet), findsOneWidget);
    expect(find.text('خانات السؤال'), findsOneWidget);
    expect(find.text('منطوق السؤال'), findsOneWidget);
    expect(find.text('نص السؤال (اختياري)'), findsOneWidget);
    expect(find.text('منطوق الفرع'), findsOneWidget);

    // درجة السؤال بحقل الخانات المباشر.
    await tester.enterText(
      find.byKey(const ValueKey<String>('sheet-question-marks')),
      '12',
    );
    await tester.pump();
    expect(controller.questions.single.marksOverride, 12);

    // منطوق الفرع يُكتب من حقل الخانات الغني (نفس محرر الورقة) فيُحفظ
    // في النموذج فور إغلاق المحرر، بلا مغادرة مكان السؤال.
    await tester.tap(
      find.byKey(const ValueKey<String>('sheet-branch-statement-q1a')),
    );
    await tester.pump();
    await tester.pump();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(MixedContentEditor),
            matching: find.byType(TextField),
          )
          .first,
      'منطوق فرع مكتوب بالخانات',
    );
    await tester.tap(find.text('حفظ المحتوى'));
    await tester.pump();
    await tester.pump();
    expect(
      controller.questions.single.branches.single.content.statement,
      'منطوق فرع مكتوب بالخانات',
    );

    // فرع جديد ونقطة للسؤال من داخل الورقة نفسها.
    await tester.tap(find.byKey(const ValueKey<String>('sheet-add-branch')));
    await tester.pumpAndSettle();
    expect(controller.questions.single.branches, hasLength(2));

    await tester.tap(
      find.byKey(const ValueKey<String>('sheet-question-add-point')),
    );
    await tester.pumpAndSettle();
    expect(controller.questions.single.items, hasLength(1));

    // الإغلاق يعيد للورقة حيث السؤال وفروعه في مكانهم المعدّل.
    await tester.tap(find.byKey(const ValueKey<String>('sheet-done')));
    await tester.pumpAndSettle();
    expect(find.byType(QuestionFieldsSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
