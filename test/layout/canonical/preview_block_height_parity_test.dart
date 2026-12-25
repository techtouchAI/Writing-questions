// بوابة تشخيصية: هل ارتفاع كتلة السؤال وعنوانه في المعاينة الإنتاجية
// يساوي ارتفاعهما في الخطة القانونية التي يطبعها PDF؟
//
// الغرض من هذا الملف قياس الانحراف قبل إصلاحه، ثم تحويله إلى بوابة دائمة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:writing_questions_app/layout/canonical/canonical_layout_service.dart';
import 'package:writing_questions_app/layout/canonical/canonical_page_plan.dart';
import 'package:writing_questions_app/layout/canonical/flutter_text_metrics.dart';
import 'package:writing_questions_app/layout/canonical/layout_document.dart';
import 'package:writing_questions_app/layout/canonical/layout_units.dart';
import 'package:writing_questions_app/models/paper_text_style.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/paper_settings.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';
import 'package:writing_questions_app/views/wizard/exam_preview_screen.dart';

ExamDocument _document() => ExamDocument(
      name: 'قياس ارتفاع الكتل',
      header: ExamHeaderModel.initial(subject: 'الرياضيات'),
      settings: const PaperSettings(
        baseFontSize: 11,
        lineSpacing: 1.7,
        marginMm: 15,
      ),
      questions: <QuestionModel>[
        for (var index = 0; index < 5; index++)
          QuestionModel(
            id: 'hq${index + 1}',
            questionNumber: index + 1,
            statement: 'منطوق سؤال طويل يقيس الالتفاف في صف العنوان مقابل '
                'التخطيط القانوني الذي يطبعه PDF رقم ${index + 1} '
                'ويتضمن كلمات متعددة وأرقاماً ٢٠ و2026.',
            body: 'نص السؤال الاختياري الطويل يقيس ارتفاع الكتلة كاملة '
                'مقابل الخطة القانونية التي يطبعها PDF رقم ${index + 1} '
                'ويحمل كلمات متعددة وأرقاماً ٢٠ و2026 وفواصل.',
            bodyAlign: PaperAlign.justify,
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FlutterTextMetrics.ensureFontsLoaded();
  });

  testWidgets('ارتفاع كتلة السؤال وسطر العنوان في المعاينة يساوي الخطة',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = ExamWizardController(document: _document());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<ExamWizardController>.value(
          value: controller,
          child: ExamPreviewScreen(onBackToQuestions: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final layout = await CanonicalLayoutService.resolve(
      document: controller.document,
      sourceIr: controller.documentIr,
    );
    final plan = CanonicalPagePlan.fromLayout(layout);

    final lines = <String>[];
    for (final question in controller.questions) {
      final block = find.byKey(ValueKey<String>('question-block-${question.id}'));
      expect(block, findsOneWidget);
      final actualBlockHeight = tester.getSize(block).height;
      final plannedBlockHeight = plan.questionRectPx(question.id)!.height;
      final titleField = find.byKey(ValueKey<String>('statement-${question.id}'));
      final actualTitleHeight = tester.getSize(titleField).height;
      final plannedTitleHeight = LayoutUnits.ptToPx(
        plan.titleHeightPtOf(question.id)!,
      );
      final bodyField = find.byKey(ValueKey<String>('body-${question.id}'));
      final actualBodyHeight = tester.getSize(bodyField).height;
      final actualBodyWidth = tester.getSize(bodyField).width;
      var plannedBodyWidth = -1.0;
      var plannedBodyHeight = -1.0;
      for (final page in layout.pages) {
        for (final block in page.blocks) {
          if (block.semanticNodeId != question.id) continue;
          for (final child in block.children) {
            if (child.kind == LayoutBlockKind.body) {
              plannedBodyWidth = child.rect.width;
              plannedBodyHeight = child.rect.height;
            }
          }
        }
      }
      final hint = find.text('لا فروع بعد — انقر + لإضافة فرع.');
      final hintHeight = hint.evaluate().isEmpty
          ? -1.0
          : tester.getSize(hint.first).height;
      lines.add(
        '${question.id}: block actual=${actualBlockHeight.toStringAsFixed(2)} '
        'plan=${plannedBlockHeight.toStringAsFixed(2)} '
        'diff=${(actualBlockHeight - plannedBlockHeight).toStringAsFixed(2)} | '
        'title actual=${actualTitleHeight.toStringAsFixed(2)} '
        'plan=${plannedTitleHeight.toStringAsFixed(2)} '
        'diff=${(actualTitleHeight - plannedTitleHeight).toStringAsFixed(2)} | '
        'body actual=${actualBodyHeight.toStringAsFixed(2)}x'
        '${actualBodyWidth.toStringAsFixed(2)} '
        'plan=${plannedBodyHeight.toStringAsFixed(2)}x'
        '${plannedBodyWidth.toStringAsFixed(2)} | '
        'hint=$hintHeight',
      );
    }
    // يفشل عمداً في التشخيص ليعرض القياسات في سجل CI.
    expect(
      lines.join('\n'),
      isEmpty,
      reason: 'قياسات الارتفاع (كتلة / عنوان):\n${lines.join('\n')}',
    );
  });
}
