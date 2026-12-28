import 'package:flutter/material.dart';

import '../../models/branch_item.dart';
import '../../models/branch_model.dart';
import '../../models/exam_document.dart';
import '../../providers/exam_wizard_controller.dart';
import '../widgets/rich_content_field.dart';

/// خانات السؤال: طريقة الكتابة الثانية بجانب الكتابة المباشرة على الورقة.
///
/// تُفتح من الشريط السياقي السفلي في المعاينة عند تحديد سؤال، فتعرض خانات
/// بسيطة لهذا السؤال وحده بفروعه — منطوق السؤال، نصّه (للسؤال بلا فروع
/// فقط؛ فالفروع تحمل نصوصها الخاصة)، درجته، نقاطه، ولكل فرع: منطوقه
/// ونصّه ودرجته ونقاطه. كل خانة تُكتب مباشرة داخلها (بلا نوافذ متداخلة)
/// وكل تعديل مربوط حياً بالنموذج، فيُحفظ السؤال وفروعه في مكانه على
/// الورقة فور كتابته، ويكفي «تم» للإغلاق والعودة للورقة.
class QuestionFieldsSheet extends StatelessWidget {
  const QuestionFieldsSheet({
    super.key,
    required this.controller,
    required this.questionIndex,
  });

  final ExamWizardController controller;
  final int questionIndex;

  static double? _parseMarks(String value) {
    final normalized = value.trim().replaceAll('،', '.').replaceAll(',', '.');
    if (normalized.isEmpty) {
      return 0;
    }
    final marks = double.tryParse(normalized);
    return marks != null && marks.isFinite && marks >= 0 ? marks : null;
  }

  static String _formatMarks(double marks) {
    if (marks == 0) {
      return '';
    }
    return marks == marks.truncateToDouble()
        ? marks.toInt().toString()
        : marks.toString();
  }

  String _label(String arabic, String english) =>
      controller.layout.isLtr ? english : arabic;

  /// حلّ مرجع الفرع بمعرّفه المستقر عند كل استخدام: الفهارس قد تتغيّر
  /// بحذف فرع سابق أثناء فتح الورقة، فلا يُعتمد على فهرس مُلتقَط قديماً.
  BranchRef? _resolveBranch(String branchId) {
    final branches = controller.questions[questionIndex].branches;
    final index = branches.indexWhere((branch) => branch.id == branchId);
    return index < 0
        ? null
        : BranchRef(questionIndex: questionIndex, branchIndex: index);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (questionIndex < 0 ||
        questionIndex >= controller.questions.length) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('لم يعد هذا السؤال موجوداً.'),
      );
    }
    final document = controller.document;
    final question = controller.questions[questionIndex];

    Widget sectionTitle(String text) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _label('خانات السؤال', 'Question fields'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                IconButton(
                  tooltip: 'تم',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'املأ الخانات فيُحفظ السؤال وفروعه في مكانه على الورقة فوراً. '
              'اكتب مباشرة داخل كل خانة؛ وزر المعادلة الصغير يظهر عند '
              'التركيز فيفتح لوحة الرموز في مكانها. وللكتابة المباشرة على '
              'الورقة نفسها أغلق هذه الورقة واكتب في حقولها.',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            RichContentField(
              key: const ValueKey<String>('sheet-question-statement'),
              label: _label('منطوق السؤال', 'Question statement'),
              hint: _label(
                'اكتب منطوق السؤال هنا (مثال: اختر الإجابة الصحيحة لما يأتي)',
                'e.g. Choose the correct answer',
              ),
              title: 'تحرير منطوق السؤال',
              value: question.statement,
              minHeight: 56,
              onChanged: (value) =>
                  controller.updateQuestionStatement(questionIndex, value),
            ),
            // نص السؤال للسؤال بلا فروع فقط: بوجود فروع تحمل كلٌّ منها
            // نصها ومنطوقها، فلا حاجة لنص عام فوقها.
            if (question.branches.isEmpty) ...<Widget>[
              const SizedBox(height: 12),
              RichContentField(
                key: const ValueKey<String>('sheet-question-body'),
                label: _label('نص السؤال (اختياري)', 'Question text (optional)'),
                hint: 'يُحذف من الورقة تلقائياً إذا تُرك فارغاً',
                title: 'تحرير نص السؤال',
                value: question.body,
                minHeight: 56,
                onChanged: (value) =>
                    controller.updateQuestionBody(questionIndex, value),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextFormField(
                    key: const ValueKey<String>('sheet-question-marks'),
                    initialValue:
                        _formatMarks(question.marksOverride ?? 0),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _label('درجة السؤال', 'Question marks'),
                      hintText:
                          _label('اكتب الرقم فقط، مثال: 20 (فارغ = تلقائي)',
                              'Number only, e.g. 20 (empty = automatic)'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      if (value.trim().isEmpty) {
                        controller.updateQuestionMarksOverride(
                            questionIndex, null);
                        return;
                      }
                      final marks = _parseMarks(value);
                      if (marks != null) {
                        controller.updateQuestionMarksOverride(
                            questionIndex, marks);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Chip(
                  label: Text(
                    question.hasAutoMarks
                        ? _label('تلقائي', 'Auto')
                        : _label('يدوي', 'Manual'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            sectionTitle(_label('نقاط السؤال', 'Question points')),
            _pointsList(
              items: question.items,
              resolveOwner: () => PointsOwner.question(questionIndex),
              keyPrefix: 'sheet-question',
            ),
            sectionTitle(_label('فروع السؤال', 'Branches')),
            for (var i = 0; i < question.branches.length; i++)
              _branchCard(
                context,
                question.branches[i],
                document.autoBranchLabel(i),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey<String>('sheet-add-branch'),
              onPressed: () => controller.addBranch(questionIndex),
              icon: const Icon(Icons.add),
              label: Text(_label('فرع جديد', 'New branch')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey<String>('sheet-done'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(_label('تم — حفظ في مكان السؤال على الورقة', 'Done')),
            ),
          ],
        ),
      ),
    );
  }

  /// بطاقة فرع واحد داخل ورقة الخانات: المنطوق ← النص ← الدرجة ← النقاط،
  /// بنفس بنية بطاقة السؤال.
  Widget _branchCard(
    BuildContext context,
    BranchModel branch,
    String autoLabel,
  ) {
    return Container(
      key: ValueKey<String>('sheet-branch-${branch.id}'),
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
            children: <Widget>[
              Expanded(
                child: Text(
                  _label('الفرع $autoLabel', 'Branch $autoLabel'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              IconButton(
                key: ValueKey<String>('sheet-delete-branch-${branch.id}'),
                tooltip: 'حذف الفرع',
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  final ref = _resolveBranch(branch.id);
                  if (ref != null) controller.removeBranch(ref);
                },
              ),
            ],
          ),
          RichContentField(
            key: ValueKey<String>('sheet-branch-statement-${branch.id}'),
            label: _label('منطوق الفرع', 'Branch statement'),
            hint: 'اكتب منطوق الفرع هنا...',
            title: 'تحرير منطوق الفرع',
            value: branch.content.statement,
            minHeight: 52,
            onChanged: (value) {
              final ref = _resolveBranch(branch.id);
              if (ref != null) controller.updateBranchStatement(ref, value);
            },
          ),
          const SizedBox(height: 12),
          RichContentField(
            key: ValueKey<String>('sheet-branch-body-${branch.id}'),
            label: _label('محتوى الفرع (اختياري)', 'Branch text (optional)'),
            hint: 'يُحذف من الورقة تلقائياً إذا تُرك فارغاً',
            title: 'تحرير محتوى الفرع',
            value: branch.content.body,
            minHeight: 52,
            onChanged: (value) {
              final ref = _resolveBranch(branch.id);
              if (ref != null) controller.updateBranchBody(ref, value);
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: ValueKey<String>('sheet-branch-marks-${branch.id}'),
            initialValue: _formatMarks(branch.marks),
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _label('درجة الفرع', 'Branch marks'),
              hintText: 'اكتب الرقم فقط، مثال: 5',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) {
              final ref = _resolveBranch(branch.id);
              final marks = _parseMarks(value);
              if (ref != null && marks != null) {
                controller.updateBranchMarks(ref, marks);
              }
            },
          ),
          const SizedBox(height: 8),
          _pointsList(
            items: branch.content.items,
            resolveOwner: () {
              final ref = _resolveBranch(branch.id);
              return ref == null ? null : PointsOwner.branch(ref);
            },
            keyPrefix: 'sheet-branch-${branch.id}',
          ),
        ],
      ),
    );
  }

  /// قائمة نقاط مضغوطة (نص + حذف + إضافة) لمالك واحد: سؤال أو فرع.
  /// [resolveOwner] يُحلّ عند كل استخدام كي لا تعتمد على فهرس قديم.
  Widget _pointsList({
    required List<BranchItem> items,
    required PointsOwner? Function() resolveOwner,
    required String keyPrefix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  // نص النقطة حقل مباشر كسائر الخانات: يُكتب في مكانه
                  // وله زر المعادلة الصغير نفسه عند التركيز.
                  child: RichContentField(
                    key: ValueKey<String>('$keyPrefix-point-${item.id}'),
                    hint: _label('نص النقطة...', 'Point text...'),
                    value: item.text,
                    minHeight: 40,
                    onChanged: (value) {
                      final owner = resolveOwner();
                      if (owner != null) {
                        controller.updatePointText(owner, item.id, value);
                      }
                    },
                  ),
                ),
                IconButton(
                  key: ValueKey<String>('$keyPrefix-delete-point-${item.id}'),
                  tooltip: 'حذف النقطة',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    final owner = resolveOwner();
                    if (owner != null) {
                      controller.removePoint(owner, item.id);
                    }
                  },
                ),
              ],
            ),
          ),
        TextButton.icon(
          key: ValueKey<String>('$keyPrefix-add-point'),
          onPressed: () {
            final owner = resolveOwner();
            if (owner != null) controller.addPoint(owner);
          },
          icon: const Icon(Icons.add, size: 18),
          label: Text(_label('نقطة جديدة', 'New point')),
        ),
      ],
    );
  }
}
