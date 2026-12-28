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
    // للسؤال فرع موجود: نص السؤال العام لا يظهر (للفروع نصوصها الخاصة).
    expect(find.text('نص السؤال (اختياري)'), findsNothing);
    expect(find.text('منطوق الفرع'), findsOneWidget);

    // درجة السؤال بحقل الخانات المباشر.
    await tester.enterText(
      find.byKey(const ValueKey<String>('sheet-question-marks')),
      '12',
    );
    await tester.pump();
    expect(controller.questions.single.marksOverride, 12);

    // منطوق الفرع يُكتب مباشرة داخل خانته في ورقة الخانات نفسها — بلا
    // حوار متداخل وبلا زر حفظ: يصل النموذج فور الكتابة.
    await tester.tap(
      find.byKey(const ValueKey<String>('sheet-branch-statement-q1a')),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('حفظ المحتوى'), findsNothing);
    await tester.enterText(
      find.descendant(
        of: find.byKey(
          const ValueKey<String>('sheet-branch-statement-q1a'),
        ),
        matching: find.byType(TextField),
      ),
      'منطوق فرع مكتوب بالخانات',
    );
    await tester.pump();
    expect(
      controller.questions.single.branches.single.content.statement,
      'منطوق فرع مكتوب بالخانات',
    );

    // حذف الفرع الأخير يعيد إظهار نص السؤال (سؤال بلا فروع)، وإضافة
    // فرع جديد تخفيه من جديد.
    await tester.tap(
      find.byKey(const ValueKey<String>('sheet-delete-branch-q1a')),
    );
    await tester.pumpAndSettle();
    expect(controller.questions.single.branches, isEmpty);
    expect(find.text('نص السؤال (اختياري)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('sheet-add-branch')));
    await tester.pumpAndSettle();
    expect(controller.questions.single.branches, hasLength(1));
    expect(find.text('نص السؤال (اختياري)'), findsNothing);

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
