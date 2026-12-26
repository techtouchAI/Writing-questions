// بوابة دائمة: ارتفاع كتلة السؤال وعنوانه ونصّه في المعاينة الإنتاجية
// يساوي ارتفاعه في الخطة القانونية التي يطبعها PDF، ومواضع قمم الكتل
// لا تنزاح تراكمياً (زحف الأسئلة).
//
// الخلفية: قياس تشخيصي سابق أظهر أن صفّ العنوان مطابق تماماً (diff=0)
// لكن الكتلة أطول من الخطة بثبات 35.00px لكل سؤال بلا فروع، وهو تلميح
// «لا فروع بعد» (نص 31px + حشوة 4px) داخل عمود الكتلة: عنصر تحرير كان
// يحجز هندسة ورق لا تُطبع في PDF فيزحف كل ما بعده. أُزيل التلميح من
// سطح الورقة، وهذه البوابة تمنع عودة أي عنصر غير مطبوع إلى هندسة الكتلة.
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

/// سماحية القياس بالبكسل المنطقي: كسر سطر واحد أو عنصر غير مطبوع واحد
/// يتجاوزها بأضعاف (التلميح المحذوف كان 35px).
const double kParityTolerancePx = 2.0;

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

    // لا عنصر تحرير داخل هندسة الكتلة: تلميح الفرع الفارغ أُزيل من سطح
    // الورقة (يظهر إرشاده في شاشة إعداد السؤال لا على الورقة المطبوعة).
    expect(find.textContaining('لا فروع بعد'), findsNothing);
    expect(find.textContaining('No branches yet'), findsNothing);

    String? previousId;
    var previousActualTop = 0.0;
    var previousPlanTopPx = 0.0;
    var previousPageIndex = -1;

    for (final question in controller.questions) {
      final plannedRect = plan.questionRectPx(question.id);
      expect(plannedRect, isNotNull,
          reason: 'لا خطة للسؤال ${question.id}');
      final rect = plannedRect!;
      final plannedBlockHeight = rect.height;

      final block =
          find.byKey(ValueKey<String>('question-block-${question.id}'));
      expect(block, findsOneWidget);
      final actualBlockHeight = tester.getSize(block).height;
      expect(
        actualBlockHeight,
        closeTo(plannedBlockHeight, kParityTolerancePx),
        reason: '${question.id}: block actual=$actualBlockHeight '
            'plan=$plannedBlockHeight '
            'diff=${actualBlockHeight - plannedBlockHeight}',
      );

      final titleField =
          find.byKey(ValueKey<String>('statement-${question.id}'));
      expect(titleField, findsOneWidget);
      final actualTitleHeight = tester.getSize(titleField).height;
      final plannedTitleHeight =
          LayoutUnits.ptToPx(plan.titleHeightPtOf(question.id)!);
      expect(
        actualTitleHeight,
        closeTo(plannedTitleHeight, kParityTolerancePx),
        reason: '${question.id}: title actual=$actualTitleHeight '
            'plan=$plannedTitleHeight '
            'diff=${actualTitleHeight - plannedTitleHeight}',
      );

      // جسم السؤال في الخطة بالنقاط (pt)؛ يُحوَّل إلى بكسل قبل المقارنة.
      var plannedBodyWidthPx = -1.0;
      var plannedBodyHeightPx = -1.0;
      for (final page in layout.pages) {
        for (final plannedBlock in page.blocks) {
          if (plannedBlock.semanticNodeId != question.id) continue;
          for (final child in plannedBlock.children) {
            if (child.kind == LayoutBlockKind.body) {
              plannedBodyWidthPx =
                  LayoutUnits.ptToPx(child.rect.width);
              plannedBodyHeightPx =
                  LayoutUnits.ptToPx(child.rect.height);
            }
          }
        }
      }
      expect(plannedBodyHeightPx, greaterThan(0),
          reason: 'لا كتلة جسم في الخطة للسؤال ${question.id}');
      final bodyField =
          find.byKey(ValueKey<String>('body-${question.id}'));
      expect(bodyField, findsOneWidget);
      final actualBodySize = tester.getSize(bodyField);
      expect(
        actualBodySize.height,
        closeTo(plannedBodyHeightPx, kParityTolerancePx),
        reason: '${question.id}: body height '
            'actual=${actualBodySize.height} plan=$plannedBodyHeightPx '
            'diff=${actualBodySize.height - plannedBodyHeightPx}',
      );
      expect(
        actualBodySize.width,
        closeTo(plannedBodyWidthPx, kParityTolerancePx),
        reason: '${question.id}: body width '
            'actual=${actualBodySize.width} plan=$plannedBodyWidthPx '
            'diff=${actualBodySize.width - plannedBodyWidthPx}',
      );

      // زحف المواضع: نفس الصفحة ← فرق القمتين في المعاينة يساوي فرقهما
      // في الخطة، فلا يتراكم أي انحراف على الأسئلة اللاحقة.
      final actualTop = tester.getTopLeft(block).dy;
      if (previousId != null && rect.pageIndex == previousPageIndex) {
        expect(
          actualTop - previousActualTop,
          closeTo(rect.top - previousPlanTopPx, kParityTolerancePx),
          reason: '${question.id} بعد $previousId: topDelta actual='
              '${actualTop - previousActualTop} plan='
              '${rect.top - previousPlanTopPx} '
              'diff=${(actualTop - previousActualTop) - (rect.top - previousPlanTopPx)}',
        );
      }
      previousId = question.id;
      previousActualTop = actualTop;
      previousPlanTopPx = rect.top;
      previousPageIndex = rect.pageIndex;
    }
  });
}
