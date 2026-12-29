// الحقل الغني المباشر: الكتابة داخل الخانة نفسها بلا أي حوار متداخل،
// وزر معادلة صغير يظهر عند التركيز فيفتح لوحة رموز مضمّنة مرتبة
// كترتيب لوحة المفاتيح تدرج الرموز والبنى عند المؤشر، والكتابة
// العادية داخل مقطع المعادلة تذهب إليه مباشرة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:writing_questions_app/models/exam_document.dart';
import 'package:writing_questions_app/models/exam_header_model.dart';
import 'package:writing_questions_app/models/question_model.dart';
import 'package:writing_questions_app/providers/exam_wizard_controller.dart';
import 'package:writing_questions_app/views/widgets/rich_content_field.dart';
import 'package:writing_questions_app/views/wizard/question_step_screen.dart';

class _Host extends StatefulWidget {
  const _Host({this.initial = ''});

  final String initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String value = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            RichContentField(
              label: 'منطوق السؤال',
              hint: 'اكتب هنا',
              value: value,
              onChanged: (updated) => setState(() => value = updated),
            ),
            const SizedBox(height: 12),
            Text('saved=$value'),
          ],
        ),
      ),
    );
  }
}

Finder get _editingField => find.descendant(
      of: find.byType(RichContentField),
      matching: find.byType(TextField),
    );

Future<void> _pumpHost(WidgetTester tester, String initial) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: _Host(initial: initial))),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapField(WidgetTester tester) async {
  await tester.tap(find.byType(RichContentField));
  await tester.pump();
  await tester.pump();
}

Future<void> _tapMathToggle(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.functions));
  await tester.pump();
  await tester.pump();
}

void main() {
  group('RichContentField المباشر', () {
    testWidgets('الكتابة داخل الخانة نفسها بلا حوار وبلا زر حفظ', (tester) async {
      await _pumpHost(tester, '');

      // قبل اللمس: عرض نهائي فقط، لا حقل تحرير ولا زر معادلة.
      expect(_editingField, findsNothing);
      expect(find.byIcon(Icons.functions), findsNothing);

      await _tapField(tester);

      // بعد اللمس: حقل حي في مكانه + زر المعادلة الصغير، ولا نافذة.
      expect(_editingField, findsOneWidget);
      expect(find.byIcon(Icons.functions), findsOneWidget);
      expect(find.byTooltip('إضافة معادلة'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.textContaining('حفظ المحتوى'), findsNothing);

      await tester.enterText(_editingField, 'احسب قيمة ك');
      await tester.pump();

      expect(find.text('saved=احسب قيمة ك'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('زر المعادلة يفتح لوحة رموز مضمّنة مرتبة تدرج عند المؤشر', (tester) async {
      await _pumpHost(tester, 'احسب ');

      await _tapField(tester);
      await _tapMathToggle(tester);

      expect(find.byKey(const Key('rich-content-symbol-keyboard')), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.textContaining('حفظ المحتوى'), findsNothing);

      // الترتيب كلوحة المفاتيح: أرقام، ثم عمليات، ثم حروف (QWERTY)،
      // ثم يونانية — كل صف تحت سابقه. والمضيف عربي (RTL): تبدأ
      // المعادلة واللوحة من اليمين، فالمفتاح الأول أقصى اليمين ويليه
      // إلى اليسار.
      final top = tester.getTopLeft(find.text('1'));
      final second = tester.getTopLeft(find.text('2'));
      expect(second.dx, lessThan(top.dx));
      expect(
        tester.getTopLeft(find.text('كسر')).dx,
        greaterThan(tester.getTopLeft(find.text('√')).dx),
      );
      expect(tester.getTopLeft(find.text('×')).dy, greaterThan(top.dy));
      expect(tester.getTopLeft(find.text('q')).dy,
          greaterThan(tester.getTopLeft(find.text('×')).dy));
      expect(tester.getTopLeft(find.text('a')).dy,
          greaterThan(tester.getTopLeft(find.text('q')).dy));
      expect(tester.getTopLeft(find.text('z')).dy,
          greaterThan(tester.getTopLeft(find.text('a')).dy));
      expect(tester.getTopLeft(find.text('α')).dy,
          greaterThan(tester.getTopLeft(find.text('z')).dy));

      // الرموز تدرج عند المؤشر في الخانة نفسها: نص ثم معادلة سطرية.
      await tester.tap(find.text('×'));
      await tester.pump();
      expect(find.text(r'saved=احسب $\times$'), findsOneWidget);

      await tester.tap(find.text('2'));
      await tester.pump();
      expect(find.text(r'saved=احسب $\times2$'), findsOneWidget);

      await tester.tap(find.text('x'));
      await tester.pump();
      expect(find.text(r'saved=احسب $\times2x$'), findsOneWidget);

      // بنية الأس: تكتب طبيعياً داخل المعادلة نفسها ثم الرقم بعده.
      await tester.tap(find.text('x²'));
      await tester.pump();
      await tester.tap(find.text('3'));
      await tester.pump();
      expect(find.text(r'saved=احسب $\times2x^{3}$'), findsOneWidget);

      // بنية الجذر ثم الكسر: كلها إدراجات سطرية في المقطع نفسه.
      await tester.tap(find.text('√'));
      await tester.pump();
      await tester.tap(find.text('5'));
      await tester.pump();
      expect(find.textContaining(r'\sqrt{5}'), findsOneWidget);

      await tester.tap(find.text('كسر'));
      await tester.pump();
      await tester.tap(find.text('1'));
      await tester.pump();
      expect(find.textContaining(r'\frac{1}{}'), findsOneWidget);

      // إغلاق اللوحة بنفس الزر يعيد الحقل وحده، والمحتوى محفوظ.
      await _tapMathToggle(tester);
      expect(find.byKey(const Key('rich-content-symbol-keyboard')), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الكتابة العادية بعد فتح لوحة الرموز تذهب داخل المعادلة', (tester) async {
      await _pumpHost(tester, '');

      await _tapField(tester);
      await _tapMathToggle(tester);

      await tester.enterText(_editingField, 'x');
      await tester.pump();
      expect(find.text(r'saved=$x$'), findsOneWidget);

      await tester.enterText(_editingField, 'x^(2)');
      await tester.pump();
      expect(find.text(r'saved=$x^{2}$'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('معادلة مخزّنة تُفتح للتحرير بصيغة خطية مقروءة بلا أكواد', (tester) async {
      await _pumpHost(tester, r'احسب $\frac{1}{2}$ + $x^2$');

      // قبل اللمس: لا حقل نصي مكشوف، ولا أكواد ظاهرة.
      expect(_editingField, findsNothing);
      expect(find.text(r'$\frac{1}{2}$'), findsNothing);

      await _tapField(tester);

      final field = tester.widget<TextField>(_editingField);
      expect(field.controller!.text, 'احسب (1)/(2) + x²');
      expect(field.controller!.text.contains(r'$'), isFalse);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('متجه متعدد الحروف وقاعدة أسس مجمّعة تحفظان معناهما عند التحرير', (tester) async {
      await _pumpHost(tester, r'احسب $\vec{AB}$ و ${x+1}^{2}$');

      await _tapField(tester);

      // في الصيغة الخطية يُجمَّع المتجه والقاعدة حتى لا يرتبط السهم
      // أو الأس بآخر محرف فقط.
      final field = tester.widget<TextField>(_editingField);
      expect(field.controller!.text, 'احسب {AB}\u20D7 و {x+1}²');

      // تعديل حرف داخل مقطع المتجه يعيد حفظه متجهاً على الحرفين معاً.
      await tester.enterText(_editingField, 'احسب {AC}\u20D7 و {x+1}²');
      await tester.pump();
      expect(
        find.text(r'saved=احسب $\vec{AC}$ و ${x+1}^{2}$'),
        findsOneWidget,
      );

      // وتعديل رقم داخل قاعدة الأسس المجمّعة يحفظ التجميع كما هو.
      await tester.enterText(_editingField, 'احسب {AC}\u20D7 و {x+2}²');
      await tester.pump();
      expect(
        find.text(r'saved=احسب $\vec{AC}$ و ${x+2}^{2}$'),
        findsOneWidget,
      );
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('نص السؤال في خطوة الإعداد يظهر بلا فروع ويختفي مع الفروع', (tester) async {
      tester.view.physicalSize = const Size(1400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = ExamWizardController(
        document: ExamDocument(
          name: 'مباشر',
          header: ExamHeaderModel.initial(subject: 'اللغة العربية'),
          questions: <QuestionModel>[
            QuestionModel(id: 'q1', questionNumber: 1),
          ],
        ),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: MaterialApp(
            home: ChangeNotifierProvider<ExamWizardController>.value(
              value: controller,
              child: QuestionStepScreen(onFinish: () {}, onBack: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // سؤال بلا فروع: خانة نص السؤال ظاهرة.
      expect(find.text('نص السؤال (اختياري)'), findsOneWidget);

      // إنشاء أول فرع يخفي خانة نص السؤال العام فوراً، لأن للفرع
      // منطقه ونصه الخاصين.
      await tester.tap(find.textContaining('إضافة فرع جديد'));
      await tester.pumpAndSettle();
      expect(controller.questions.single.branches, hasLength(1));
      expect(find.text('نص السؤال (اختياري)'), findsNothing);
      expect(find.text('منطوق الفرع'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
