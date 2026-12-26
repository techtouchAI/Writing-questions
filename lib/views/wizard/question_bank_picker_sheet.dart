import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/question_bank.dart';
import '../../models/question_model.dart';
import '../../providers/exam_wizard_controller.dart';

/// منتقي بنك الأسئلة: اختيار الصف والمادة (ثم نوع الورقة) فتظهر الأوراق
/// المفرّعة من المصادر، فيُدرَج السؤال منفرداً أو الورقة كاملة بترتيب
/// المصدر في الموضع الحالي على الورقة — ثم تبقى قابلة للتحرير الكامل
/// (مباشرة على الورقة أو في خانات السؤال) كأي سؤال مكتوب يدوياً.
///
/// عند المرور بـ[replaceIndex] (سؤال محدد في المعاينة) يظهر بجانب كل
/// سؤال زر «استبدال» يستبدل السؤال المحدد بسؤال البنك في موضعه نفسه،
/// وزر «إدراج» يُدخل السؤال بعده مباشرة.
///
/// يُغلق بنفسه عند أول إدراج ناجح ويعيد معرّف أول سؤال مُدرَج عبر
/// `Navigator.pop` حتى يحدّد المعاينة موضعه الجديد.
class QuestionBankPickerSheet extends StatefulWidget {
  const QuestionBankPickerSheet({
    super.key,
    required this.controller,
    this.bank,
    this.replaceIndex,
  });

  final ExamWizardController controller;

  /// بنك جاهز (للاختبارات)؛ غيابه يعني التحميل من الأصول المدمجة.
  final QuestionBank? bank;

  /// فهرس السؤال المحدد في المعاينة وقت فتح المنتقي، إن وُجد.
  final int? replaceIndex;

  @override
  State<QuestionBankPickerSheet> createState() =>
      _QuestionBankPickerSheetState();
}

class _QuestionBankPickerSheetState extends State<QuestionBankPickerSheet> {
  QuestionBank? _bank;
  bool _loading = false;
  String? _error;

  String? _grade;
  String? _subject;
  BankExamType? _examType;
  final Set<String> _expandedPaperIds = <String>{};

  ExamWizardController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    final provided = widget.bank;
    if (provided != null) {
      _bank = provided;
      _initFilters();
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loaded = await QuestionBankRepository.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _bank = loaded;
        _loading = false;
        _initFilters();
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  /// يهيّئ المرشحات من ترويسة الورقة الحالية: الصف والمادة يُقرآن منها
  /// إن عُرفا في البنك، وإلا أول صف متاح وكل المواد.
  void _initFilters() {
    final bank = _bank;
    if (bank == null || bank.availableGrades.isEmpty) {
      return;
    }
    final headerGrade =
        BankGrades.keyFromArabicLabel(controller.document.header.grade);
    _grade = headerGrade != null && bank.availableGrades.contains(headerGrade)
        ? headerGrade
        : bank.availableGrades.first;
    final headerSubject = controller.document.header.subject.trim();
    final subjects = bank.subjectsForGrade(_grade!);
    _subject = headerSubject.isNotEmpty && subjects.contains(headerSubject)
        ? headerSubject
        : null;
    _examType = null;
    _expandedPaperIds.clear();
    final papers = _filteredPapers(bank);
    if (papers.isNotEmpty) {
      _expandedPaperIds.add(papers.first.id);
    }
  }

  List<BankPaper> _filteredPapers(QuestionBank bank) {
    return bank.papersFor(
      grade: _grade,
      subject: _subject,
      examType: _examType,
    );
  }

  /// موضع «إدراج»: بعد السؤال المحدد إن وُجد، وإلا نهاية الورقة
  /// (ويتكفل المتحكم باستبدال السؤال الفارغ الوحيد في الورقة الجديدة).
  int? get _insertAtIndex {
    final replaceIndex = widget.replaceIndex;
    return replaceIndex == null ? null : replaceIndex + 1;
  }

  void _popInserted(int firstIndex) {
    if (firstIndex < 0 || firstIndex >= controller.questions.length) {
      return;
    }
    Navigator.of(context).pop(controller.questions[firstIndex].id);
  }

  void _insertQuestions(List<BankQuestion> questions) {
    if (questions.isEmpty) {
      return;
    }
    final models = <QuestionModel>[
      for (var i = 0; i < questions.length; i++)
        questions[i].toQuestionModel(questionNumber: i + 1),
    ];
    final firstIndex = controller.insertQuestionsFromBank(
      models,
      atIndex: _insertAtIndex,
    );
    _popInserted(firstIndex);
  }

  void _replaceQuestion(BankQuestion question) {
    final replaceIndex = widget.replaceIndex;
    if (replaceIndex == null) {
      return;
    }
    final firstIndex = controller.replaceQuestionFromBank(
      replaceIndex,
      question.toQuestionModel(questionNumber: replaceIndex + 1),
    );
    _popInserted(firstIndex);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('جارٍ تحميل بنك الأسئلة...'),
          ],
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: 12),
            const Text(
              'تعذر تحميل بنك الأسئلة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey<String>('bank-retry'),
              onPressed: () {
                unawaited(_load());
              },
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }
    final bank = _bank ?? QuestionBank.empty;
    if (bank.papers.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('بنك الأسئلة فارغ حالياً.'),
      );
    }

    final papers = _filteredPapers(bank);
    final grades = bank.availableGrades;
    final subjects = _grade == null
        ? const <String>[]
        : bank.subjectsForGrade(_grade!);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'بنك الأسئلة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Text(
            'اختر الصف والمادة، ثم أدرج الورقة كاملة أو سؤالاً منفرداً '
            'بترتيب المصدر. بعد الإدراج عدّل المنطوق والمحتوى بحرية '
            'مباشرة على الورقة أو من «خانات».',
            style: TextStyle(fontSize: 12.5, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          _chipRow(
            label: 'الصف',
            children: <Widget>[
              for (final grade in grades)
                ChoiceChip(
                  key: ValueKey<String>('bank-grade-$grade'),
                  label: Text(BankGrades.labelFor(grade)),
                  selected: _grade == grade,
                  onSelected: (selected) {
                    if (!selected) {
                      return;
                    }
                    setState(() {
                      _grade = grade;
                      final available = bank.subjectsForGrade(grade);
                      if (_subject != null &&
                          !available.contains(_subject)) {
                        _subject = null;
                      }
                      _expandedPaperIds.clear();
                      final filtered = _filteredPapers(bank);
                      if (filtered.isNotEmpty) {
                        _expandedPaperIds.add(filtered.first.id);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          _chipRow(
            label: 'المادة',
            children: <Widget>[
              ChoiceChip(
                key: const ValueKey<String>('bank-subject-all'),
                label: const Text('كل المواد'),
                selected: _subject == null,
                onSelected: (selected) {
                  if (selected) {
                    setState(() => _subject = null);
                  }
                },
              ),
              for (final subject in subjects)
                ChoiceChip(
                  key: ValueKey<String>('bank-subject-$subject'),
                  label: Text(subject),
                  selected: _subject == subject,
                  onSelected: (selected) {
                    setState(() => _subject = selected ? subject : null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          _chipRow(
            label: 'نوع الورقة',
            children: <Widget>[
              ChoiceChip(
                key: const ValueKey<String>('bank-type-all'),
                label: const Text('الكل'),
                selected: _examType == null,
                onSelected: (selected) {
                  if (selected) {
                    setState(() => _examType = null);
                  }
                },
              ),
              for (final type in BankExamType.values)
                ChoiceChip(
                  key: ValueKey<String>('bank-type-${type.key}'),
                  label: Text(type.arabicLabel),
                  selected: _examType == type,
                  onSelected: (selected) {
                    setState(() => _examType = selected ? type : null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: papers.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'لا توجد أوراق لهذا الصف والمادة حالياً.',
                      key: ValueKey<String>('bank-empty'),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final paper in papers)
                        _paperCard(context, bank, paper),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chipRow({
    required String label,
    required List<Widget> children,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: children),
          ),
        ),
      ],
    );
  }

  Widget _paperCard(BuildContext context, QuestionBank bank, BankPaper paper) {
    final questions = bank.questionsForPaper(paper.id);
    final expanded = _expandedPaperIds.contains(paper.id);
    return Container(
      key: ValueKey<String>('bank-paper-${paper.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      paper.title.isNotEmpty ? paper.title : paper.subject,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${paper.gradeLabel} • ${paper.subject} • '
                      '${paper.examType.arabicLabel} • ${paper.year} • '
                      '${questions.length} أسئلة',
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (paper.source.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        paper.source,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                    if (paper.instruction.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        paper.instruction,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                key: ValueKey<String>('bank-expand-${paper.id}'),
                tooltip: expanded ? 'طيّ الأسئلة' : 'عرض الأسئلة',
                icon: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                ),
                onPressed: () {
                  setState(() {
                    if (expanded) {
                      _expandedPaperIds.remove(paper.id);
                    } else {
                      _expandedPaperIds.add(paper.id);
                    }
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: ValueKey<String>('bank-insert-paper-${paper.id}'),
            onPressed: questions.isEmpty
                ? null
                : () => _insertQuestions(questions),
            icon: const Icon(Icons.playlist_add),
            label: Text('إدراج الورقة كاملة (${questions.length} أسئلة)'),
          ),
          if (expanded) ...<Widget>[
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (final question in questions) _questionRow(question),
          ],
        ],
      ),
    );
  }

  Widget _questionRow(BankQuestion question) {
    final meta = <String>[
      if (question.branches.isNotEmpty)
        '${question.branches.length} فروع',
      if (question.points.isNotEmpty) '${question.points.length} نقاط',
      if (question.marks != null)
        'الدرجة ${question.marks == question.marks!.truncateToDouble() ? question.marks!.toInt() : question.marks}',
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'س${question.order}: ${question.previewText}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ],
            ),
          ),
          TextButton.icon(
            key: ValueKey<String>('bank-insert-question-${question.id}'),
            onPressed: () => _insertQuestions(<BankQuestion>[question]),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('إدراج'),
          ),
          if (widget.replaceIndex != null)
            TextButton.icon(
              key: ValueKey<String>('bank-replace-question-${question.id}'),
              onPressed: () => _replaceQuestion(question),
              icon: const Icon(Icons.swap_horiz, size: 18),
              label: const Text('استبدال'),
            ),
        ],
      ),
    );
  }
}
