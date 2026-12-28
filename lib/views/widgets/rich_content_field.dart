import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/equation_model.dart';
import '../../models/math_symbols.dart';
import '../../models/tex_content.dart';
import 'tex_text.dart';

/// حقل كتابة مباشر: النص والمعادلات يُكتبان **داخل الخانة نفسها**.
///
/// لا يفتح هذا الحقل أي حوار أو ورقة أو محرر متداخل. عند اللمس يتحول
/// العرض النهائي إلى حقل نصي حي في الموضع نفسه، ويظهر زر صغير
/// للمعادلات؛ والضغط عليه يُظهر لوحة رموز مضمّنة تحت الحقل، مرتبة
/// بترتيب لوحة المفاتيح العادية (أرقام، عمليات، حروف، رموز يونانية)،
/// وتُدرج الرموز والبنى (كسر، جذر، أس...) عند المؤشر مباشرة، فيبقى
/// نص الجملة ومعادلته في خانة واحدة كما في Word.
///
/// التخزين لم يتغير: يبقى المصدر بصيغة `نص $معادلة$ نص` نفسها، فلا
/// تتأثر أي ملفات قديمة ولا التصدير. الفرق في سطح التحرير فقط: أثناء
/// التركيز تُعرض المعادلة بصيغتها الخطية المقروءة (مثل `(1)/(2)` أو
/// `x²`) بدل أكواد التخزين، وعند فقدان التركيز يعود العرض النهائي
/// المرسوم وحده.
class RichContentField extends StatefulWidget {
  const RichContentField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint = 'اكتب هنا...',
    this.enabled = true,
    this.title = 'تحرير المحتوى',
    this.minHeight = 48,
  });

  /// المصدر المخزَّن (نص، وقد يحوي `$معادلة$`).
  final String value;

  final ValueChanged<String> onChanged;

  /// وصف الحقل (يظهر أعلى الإطار).
  final String? label;

  /// نص التلميح حين يكون الحقل فارغاً.
  final String hint;

  final bool enabled;

  /// كان عنواناً لنافذة التحرير القديمة؛ لم تعد هناك نافذة، فيُحفَظ
  /// الحقل توافقاً مع المستدعين فقط ولا يظهر في الواجهة.
  final String title;

  final double minHeight;

  @override
  State<RichContentField> createState() => _RichContentFieldState();
}

class _RichContentFieldState extends State<RichContentField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late final FocusNode _mathButtonFocusNode;
  late List<_InlineSegment> _segments;

  _InlineSegment? _activeSegment;
  bool _focused = false;
  bool _symbolKeyboardOpen = false;
  bool _syncing = false;
  int _lastCaret = 0;

  @override
  void initState() {
    super.initState();
    _segments = _segmentsFromSource(widget.value);
    _controller = TextEditingController(text: _displayText);
    _focusNode = FocusNode(debugLabel: 'rich-content-field');
    _mathButtonFocusNode = FocusNode(
      canRequestFocus: false,
      debugLabel: 'rich-content-math-button',
    );
    _focusNode.addListener(_onFocusChanged);
    _controller.addListener(_onControllerChanged);
    _activeSegment = _segments.isEmpty ? null : _segments.last;
    _lastCaret = _controller.text.length;
  }

  @override
  void didUpdateWidget(covariant RichContentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _symbolKeyboardOpen = false;
    }
    if (widget.value == oldWidget.value) {
      return;
    }
    // صدى تعديلاتنا نحن: القيمة الواصلة هي نفس ما بنيناه من مقاطعنا،
    // فلا نمس المتحكم ولا المؤشر — وإلا قفز المؤشر مع كل ضربة مفتاح.
    if (widget.value == _buildSource()) {
      return;
    }
    // تغيير خارجي حقيقي (بنك أسئلة، تراجع، استبدال): أعد بناء المقاطع
    // من المصدر الجديد مع إبقاء المؤشر قريباً من موضعه قدر الإمكان.
    _segments = _segmentsFromSource(widget.value);
    _activeSegment = null;
    final text = _displayText;
    final caret = _caret.clamp(0, text.length).toInt();
    _syncing = true;
    try {
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(offset: caret);
    } finally {
      _syncing = false;
    }
    _lastCaret = caret;
    _activateSegmentAt(caret);
    if (!_focusNode.hasFocus) {
      _symbolKeyboardOpen = false;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    _focusNode.dispose();
    _mathButtonFocusNode.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------- المشتقات

  String get _displayText =>
      _segments.map((segment) => segment.display).join();

  String _buildSource() =>
      _segments.map((segment) => segment.storedSource).join();

  int get _caret {
    final selection = _controller.selection;
    if (!selection.isValid) {
      return _controller.text.length;
    }
    return selection.extentOffset.clamp(0, _controller.text.length).toInt();
  }

  TextSelection _validSelection() {
    final selection = _controller.selection;
    final length = _controller.text.length;
    if (!selection.isValid ||
        selection.start < 0 ||
        selection.end > length ||
        selection.baseOffset < 0 ||
        selection.extentOffset > length) {
      return TextSelection.collapsed(offset: length);
    }
    final start = selection.start.clamp(0, length).toInt();
    final end = selection.end.clamp(start, length).toInt();
    return TextSelection(baseOffset: start, extentOffset: end);
  }

  // ---------------------------------------------------------- التركيز

  void _onFocusChanged() {
    if (!mounted) {
      return;
    }
    final focused = _focusNode.hasFocus;
    if (focused == _focused) {
      return;
    }
    setState(() {
      _focused = focused;
      if (!focused) {
        _symbolKeyboardOpen = false;
        _removeEmptyMathSegments();
        _activateSegmentAt(_caret);
      }
    });
  }

  void _activateFromDisplay() {
    if (!widget.enabled) {
      return;
    }
    setState(() => _focused = true);
    final caret = _validSelection().extentOffset;
    _activateSegmentAt(caret);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.enabled) {
        _focusNode.requestFocus();
      }
    });
  }

  // ---------------------------------------------------------- تحرير النص

  void _onControllerChanged() {
    if (_syncing || !mounted) {
      return;
    }
    final newText = _controller.text;
    final oldText = _displayText;
    final caret = _validSelection().extentOffset;
    if (newText == oldText) {
      // تحريك مؤشر فقط: حدّث المقطع النشط (يوجّه الكتابة التالية) دون
      // أي إصدار لقيمة جديدة.
      _activateSegmentAt(caret);
      return;
    }
    _applyTextEdit(oldText, newText);
    _lastCaret = caret;
    _emitIfChanged();
  }

  void _emitIfChanged() {
    final stored = _buildSource();
    if (stored != widget.value) {
      widget.onChanged(stored);
    }
  }

  /// يطبق فرقاً نصياً واحداً (كتابة/حذف/لصق) على المقاطع: الفرق داخل
  /// مقطع واحد يبقى فيه بنوعه، والإدراج عند حدٍّ يتبع المقطع النشط،
  /// والامتداد عبر مقاطع يُبنى بمقاطع جديدة حول موضع التحرير.
  void _applyTextEdit(String oldText, String newText) {
    final edit = _diff(oldText, newText);
    final replacement = newText.substring(edit.start, edit.newEnd);
    if (edit.oldEnd == edit.start) {
      final ranges = _ranges();
      final index = _insertionSegmentIndex(edit.start, ranges);
      if (index < 0) {
        _segments = [_InlineSegment.plain(replacement)];
        _activeSegment = _segments.single;
        return;
      }
      final range = ranges[index];
      final segment = range.segment;
      final local = edit.start - range.start;
      segment.display = segment.display.replaceRange(local, local, replacement);
      segment.refreshStored();
      _activeSegment = segment;
      return;
    }
    final ranges = _ranges();
    final affected = <int>[
      for (final range in ranges)
        if (_rangeOverlapsEdit(range, edit)) range.index,
    ];
    if (affected.isEmpty) {
      _segments = [_InlineSegment.plain(newText)];
      _activeSegment = _segments.single;
      return;
    }
    if (affected.length == 1) {
      final range = ranges[affected.single];
      final segment = range.segment;
      segment.display = segment.display.replaceRange(
        edit.start - range.start,
        edit.oldEnd - range.start,
        replacement,
      );
      segment.refreshStored();
      _activeSegment = segment;
      return;
    }
    _replaceDisplayRange(
      edit.start,
      edit.oldEnd,
      replacement,
      targetMath: _replacementIsMath(affected),
      caretInToken: replacement.length,
      emit: false,
    );
  }

  bool _replacementIsMath(List<int> affected) {
    final active = _activeSegment;
    if (active != null) {
      final activeIndex = _segments.indexOf(active);
      if (activeIndex >= 0 && affected.contains(activeIndex)) {
        return active.isMath;
      }
    }
    return _segments[affected.first].isMath;
  }

  /// يستبدل نطاقاً من النص المعروض بمحتوى جديد، في مقطع رياضي عند
  /// `targetMath` (إدراج رمز/بنية من لوحة الرموز) أو في نوع المقطع
  /// الأصلي عند الحذف والكتابة العادية.
  void _replaceDisplayRange(
    int start,
    int end,
    String replacement, {
    bool targetMath = false,
    int caretInToken = 0,
    bool emit = true,
  }) {
    final total = _displayText.length;
    final safeStart = start.clamp(0, total).toInt();
    final safeEnd = end.clamp(safeStart, total).toInt();

    if (safeStart == safeEnd) {
      final ranges = _ranges();
      var index = _insertionSegmentIndex(safeStart, ranges);
      if (index < 0) {
        final segment = targetMath
            ? _InlineSegment.math(replacement, _latexFromMathDisplay(replacement))
            : _InlineSegment.plain(replacement);
        _segments = [segment];
        _activeSegment = segment;
        _commitSegments(caret: caretInToken, emit: emit);
        return;
      }
      var range = ranges[index];
      var segment = range.segment;
      if (targetMath && !segment.isMath) {
        final adjacent = _adjacentMathSegment(safeStart, ranges);
        if (adjacent != null) {
          segment = adjacent;
          index = _segments.indexOf(segment);
          range = ranges[index];
        }
      }
      if (segment.isMath || !targetMath) {
        final local = safeStart - range.start;
        segment.display =
            segment.display.replaceRange(local, local, replacement);
        segment.refreshStored();
        _activeSegment = segment;
        _commitSegments(caret: safeStart + caretInToken, emit: emit);
        return;
      }
      // إدراج رياضي جديد داخل مقطع نصي: يُقسم المقطع حول المؤشر.
      final local = safeStart - range.start;
      final prefix = segment.display.substring(0, local);
      final suffix = segment.display.substring(local);
      final mathSegment =
          _InlineSegment.math(replacement, _latexFromMathDisplay(replacement));
      _segments = <_InlineSegment>[
        ..._segments.sublist(0, index),
        if (prefix.isNotEmpty) _InlineSegment.plain(prefix),
        mathSegment,
        if (suffix.isNotEmpty) _InlineSegment.plain(suffix),
        ..._segments.sublist(index + 1),
      ];
      _activeSegment = mathSegment;
      _commitSegments(
        caret: range.start + prefix.length + caretInToken,
        emit: emit,
      );
      return;
    }

    final ranges = _ranges();
    for (final range in ranges) {
      if (safeStart >= range.start && safeEnd <= range.end) {
        final segment = range.segment;
        final localStart = safeStart - range.start;
        final localEnd = safeEnd - range.start;
        if (segment.isMath || !targetMath) {
          segment.display = segment.display
              .replaceRange(localStart, localEnd, replacement);
          segment.refreshStored();
          _activeSegment = segment;
          _commitSegments(caret: safeStart + caretInToken, emit: emit);
          return;
        }
        final prefix = segment.display.substring(0, localStart);
        final suffix = segment.display.substring(localEnd);
        final mathSegment = _InlineSegment.math(
          replacement,
          _latexFromMathDisplay(replacement),
        );
        _segments = <_InlineSegment>[
          ..._segments.sublist(0, range.index),
          if (prefix.isNotEmpty) _InlineSegment.plain(prefix),
          mathSegment,
          if (suffix.isNotEmpty) _InlineSegment.plain(suffix),
          ..._segments.sublist(range.index + 1),
        ];
        _activeSegment = mathSegment;
        _commitSegments(
          caret: range.start + prefix.length + caretInToken,
          emit: emit,
        );
        return;
      }
    }

    // الاستبدال يمتد عبر مقاطع: محتوى ما قبل النطاق وما بعده يبقى
    // بنوعه الأصلي، والمحتوى الجديد يأخذ النوع المطلوب بينهما.
    final affected = <int>[
      for (final range in ranges)
        if ((range.start < safeEnd && safeStart < range.end) ||
            (range.start == range.end &&
                safeStart >= range.start &&
                safeStart < safeEnd))
          range.index,
    ];
    if (affected.isEmpty) {
      _replaceDisplayRange(
        safeStart,
        safeStart,
        replacement,
        targetMath: targetMath,
        caretInToken: caretInToken,
        emit: emit,
      );
      return;
    }
    final first = affected.first;
    final last = affected.last;
    final firstRange = ranges[first];
    final lastRange = ranges[last];
    final prefixDisplay =
        firstRange.segment.display.substring(0, safeStart - firstRange.start);
    final suffixDisplay =
        lastRange.segment.display.substring(safeEnd - lastRange.start);
    final newSegments = <_InlineSegment>[..._segments.sublist(0, first)];
    _InlineSegment? prefixSegment;
    if (prefixDisplay.isNotEmpty) {
      prefixSegment = _segmentWithDisplay(firstRange.segment, prefixDisplay);
      newSegments.add(prefixSegment);
    }
    _InlineSegment? tokenSegment;
    if (replacement.isNotEmpty) {
      tokenSegment = targetMath
          ? _InlineSegment.math(
              replacement,
              _latexFromMathDisplay(replacement),
              isBlock: _blockForReplacement(affected),
            )
          : _InlineSegment.plain(replacement);
      newSegments.add(tokenSegment);
    }
    _InlineSegment? suffixSegment;
    if (suffixDisplay.isNotEmpty) {
      suffixSegment = _segmentWithDisplay(lastRange.segment, suffixDisplay);
      newSegments.add(suffixSegment);
    }
    newSegments.addAll(_segments.sublist(last + 1));
    if (newSegments.isEmpty) {
      newSegments.add(_InlineSegment.plain(''));
    }
    _segments = newSegments;
    _activeSegment = tokenSegment ?? prefixSegment ?? suffixSegment ?? _segments.first;
    _commitSegments(caret: safeStart + caretInToken, emit: emit);
  }

  bool _blockForReplacement(List<int> affected) {
    final active = _activeSegment;
    if (active != null) {
      final activeIndex = _segments.indexOf(active);
      if (activeIndex >= 0 && affected.contains(activeIndex)) {
        return active.isBlock;
      }
    }
    for (final index in affected) {
      if (_segments[index].isMath) {
        return _segments[index].isBlock;
      }
    }
    return false;
  }

  _InlineSegment _segmentWithDisplay(_InlineSegment old, String display) {
    if (old.isMath) {
      return _InlineSegment.math(
        display,
        _latexFromMathDisplay(display),
        isBlock: old.isBlock,
      );
    }
    return _InlineSegment.plain(display);
  }

  void _commitSegments({required int caret, bool emit = true}) {
    final text = _displayText;
    final safeCaret = caret.clamp(0, text.length).toInt();
    _syncing = true;
    try {
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(offset: safeCaret);
    } finally {
      _syncing = false;
    }
    _lastCaret = safeCaret;
    if (emit) {
      _emitIfChanged();
    }
  }

  // ---------------------------------------------------------- المقاطع

  List<_InlineSegment> _segmentsFromSource(String source) {
    final segments = <_InlineSegment>[];
    for (final segment in TexContent.split(source)) {
      if (segment.isMath) {
        segments.add(
          _InlineSegment.math(
            _mathDisplay(segment.text),
            segment.text,
            isBlock: segment.isBlock,
          ),
        );
      } else {
        segments.add(_InlineSegment.plain(segment.text));
      }
    }
    if (segments.isEmpty) {
      segments.add(_InlineSegment.plain(''));
    }
    return segments;
  }

  List<_SegmentRange> _ranges() {
    final ranges = <_SegmentRange>[];
    var offset = 0;
    for (var index = 0; index < _segments.length; index++) {
      final segment = _segments[index];
      final start = offset;
      offset += segment.display.length;
      ranges.add(
        _SegmentRange(
          index: index,
          start: start,
          end: offset,
          segment: segment,
        ),
      );
    }
    return ranges;
  }

  int _insertionSegmentIndex(int offset, [List<_SegmentRange>? ranges]) {
    final allRanges = ranges ?? _ranges();
    if (allRanges.isEmpty) {
      return -1;
    }
    final active = _activeSegment;
    if (active != null) {
      final activeIndex = _segments.indexOf(active);
      if (activeIndex >= 0 && activeIndex < allRanges.length) {
        final range = allRanges[activeIndex];
        if (offset >= range.start && offset <= range.end) {
          return activeIndex;
        }
      }
    }
    for (final range in allRanges) {
      if (offset > range.start && offset < range.end) {
        return range.index;
      }
    }
    if (offset <= 0) {
      return allRanges.first.index;
    }
    if (offset >= allRanges.last.end) {
      return allRanges.last.index;
    }
    for (var i = 1; i < allRanges.length; i++) {
      if (offset == allRanges[i].start) {
        if (_symbolKeyboardOpen && allRanges[i].segment.isMath) {
          return allRanges[i].index;
        }
        if (_symbolKeyboardOpen && allRanges[i - 1].segment.isMath) {
          return allRanges[i - 1].index;
        }
        return offset < _lastCaret
            ? allRanges[i - 1].index
            : allRanges[i].index;
      }
    }
    return allRanges.last.index;
  }

  void _activateSegmentAt(int offset) {
    final ranges = _ranges();
    if (ranges.isEmpty) {
      _activeSegment = null;
      _lastCaret = offset;
      return;
    }
    for (final range in ranges) {
      if (offset > range.start && offset < range.end) {
        _activeSegment = range.segment;
        _lastCaret = offset;
        return;
      }
    }
    if (offset <= 0) {
      _activeSegment = ranges.first.segment;
      _lastCaret = offset;
      return;
    }
    if (offset >= ranges.last.end) {
      _activeSegment = ranges.last.segment;
      _lastCaret = offset;
      return;
    }
    for (var i = 1; i < ranges.length; i++) {
      if (offset == ranges[i].start) {
        final previous = ranges[i - 1].segment;
        final next = ranges[i].segment;
        final active = _activeSegment;
        final activeIsAdjacent =
            identical(active, previous) || identical(active, next);
        if (!activeIsAdjacent) {
          _activeSegment = offset < _lastCaret ? previous : next;
        } else if (offset < _lastCaret) {
          _activeSegment = previous;
        } else if (offset > _lastCaret) {
          _activeSegment = next;
        }
        _lastCaret = offset;
        return;
      }
    }
    _lastCaret = offset;
  }

  _InlineSegment? _adjacentMathSegment(
    int offset, [
    List<_SegmentRange>? ranges,
  ]) {
    for (final range in ranges ?? _ranges()) {
      if (range.segment.isMath &&
          offset >= range.start &&
          offset <= range.end) {
        return range.segment;
      }
    }
    return null;
  }

  void _removeEmptyMathSegments() {
    final active = _activeSegment;
    final activeWasRemoved =
        active != null && active.isMath && active.display.isEmpty;
    _segments = _segments
        .where((segment) => !(segment.isMath && segment.display.isEmpty))
        .toList();
    if (_segments.isEmpty) {
      _segments = [_InlineSegment.plain('')];
    }
    if (activeWasRemoved) {
      _activeSegment = null;
    }
  }

  // ---------------------------------------------------------- لوحة الرموز

  void _toggleSymbolKeyboard() {
    if (!widget.enabled) {
      return;
    }
    if (_symbolKeyboardOpen) {
      setState(() {
        _symbolKeyboardOpen = false;
        _removeEmptyMathSegments();
        _activateSegmentAt(_validSelection().extentOffset);
      });
    } else {
      _ensureMathSegmentOpen();
      setState(() => _symbolKeyboardOpen = true);
    }
    _focusNode.requestFocus();
  }

  /// يجهّز مقطعاً رياضياً نشطاً عند المؤشر: الموجود إن كان المؤشر
  /// داخله، وإلا مقطعاً فارغاً جديداً يُكتب فيه فوراً بالكيبورد العادي
  /// أو بلوحة الرموز — بلا أي نقل إلى نافذة أخرى.
  void _ensureMathSegmentOpen() {
    final selection = _validSelection();
    if (!selection.isCollapsed) {
      final index = _insertionSegmentIndex(selection.start);
      if (index >= 0) {
        _activeSegment = _segments[index];
      }
      return;
    }
    final adjacent = _adjacentMathSegment(selection.start);
    if (adjacent != null) {
      _activeSegment = adjacent;
      return;
    }
    final ranges = _ranges();
    final index = _insertionSegmentIndex(selection.start, ranges);
    if (index < 0) {
      final empty = _InlineSegment.math('', '');
      _segments = [_InlineSegment.plain(''), empty];
      _activeSegment = empty;
      return;
    }
    final segment = _segments[index];
    if (segment.isMath) {
      _activeSegment = segment;
      return;
    }
    final range = ranges[index];
    final local = selection.start - range.start;
    final prefix = segment.display.substring(0, local);
    final suffix = segment.display.substring(local);
    final empty = _InlineSegment.math('', '');
    _segments = <_InlineSegment>[
      ..._segments.sublist(0, index),
      if (prefix.isNotEmpty) _InlineSegment.plain(prefix),
      empty,
      if (suffix.isNotEmpty) _InlineSegment.plain(suffix),
      ..._segments.sublist(index + 1),
    ];
    _activeSegment = empty;
  }

  void _insertSymbol(String token) {
    final selection = _validSelection();
    _replaceDisplayRange(
      selection.start,
      selection.end,
      token,
      targetMath: true,
      caretInToken: token.length,
    );
    _focusNode.requestFocus();
  }

  void _insertSpace() {
    final selection = _validSelection();
    _replaceDisplayRange(
      selection.start,
      selection.end,
      ' ',
      targetMath: _activeSegment?.isMath ?? false,
      caretInToken: 1,
    );
    _focusNode.requestFocus();
  }

  void _deleteBeforeCaret() {
    final selection = _validSelection();
    if (selection.isCollapsed) {
      if (selection.start <= 0) {
        return;
      }
      _replaceDisplayRange(selection.start - 1, selection.start, '');
    } else {
      _replaceDisplayRange(selection.start, selection.end, '');
    }
    _focusNode.requestFocus();
  }

  void _insertFraction() {
    final selection = _validSelection();
    if (!selection.isCollapsed) {
      final selected =
          _controller.text.substring(selection.start, selection.end);
      _replaceDisplayRange(
        selection.start,
        selection.end,
        '($selected)/()',
        targetMath: true,
        caretInToken: selected.length + 4,
      );
    } else {
      _replaceDisplayRange(
        selection.start,
        selection.end,
        '()/()',
        targetMath: true,
        caretInToken: 1,
      );
    }
    _focusNode.requestFocus();
  }

  void _insertSqrt() {
    final selection = _validSelection();
    if (!selection.isCollapsed) {
      final selected =
          _controller.text.substring(selection.start, selection.end);
      final token = '√($selected)';
      _replaceDisplayRange(
        selection.start,
        selection.end,
        token,
        targetMath: true,
        caretInToken: token.length,
      );
    } else {
      _replaceDisplayRange(
        selection.start,
        selection.end,
        '√()',
        targetMath: true,
        caretInToken: 2,
      );
    }
    _focusNode.requestFocus();
  }

  void _insertFence(String open, String close) {
    final selection = _validSelection();
    if (!selection.isCollapsed) {
      final selected =
          _controller.text.substring(selection.start, selection.end);
      final token = '$open$selected$close';
      _replaceDisplayRange(
        selection.start,
        selection.end,
        token,
        targetMath: true,
        caretInToken: token.length,
      );
    } else {
      _replaceDisplayRange(
        selection.start,
        selection.end,
        '$open$close',
        targetMath: true,
        caretInToken: open.length,
      );
    }
    _focusNode.requestFocus();
  }

  void _insertScript({required bool superscript}) {
    final token = superscript ? '^()' : '_()';
    final selection = _validSelection();
    if (!selection.isCollapsed) {
      if (!_selectionWithinMath(selection)) {
        // التحديد نص عادي: يُغلَّف رياضياً أولاً فيصير أساس الدليل/الأس،
        // ثم يُدرج موضع الدليل/الأس بعده مباشرة.
        final selected =
            _controller.text.substring(selection.start, selection.end);
        _replaceDisplayRange(
          selection.start,
          selection.end,
          selected,
          targetMath: true,
          caretInToken: selected.length,
        );
        final caret = _validSelection().extentOffset;
        _replaceDisplayRange(
          caret,
          caret,
          token,
          targetMath: true,
          caretInToken: 2,
        );
        _focusNode.requestFocus();
        return;
      }
      final end = selection.end;
      _replaceDisplayRange(
        end,
        end,
        token,
        targetMath: true,
        caretInToken: 2,
      );
    } else {
      _replaceDisplayRange(
        selection.start,
        selection.end,
        token,
        targetMath: true,
        caretInToken: 2,
      );
    }
    _focusNode.requestFocus();
  }

  bool _selectionWithinMath(TextSelection selection) {
    for (final range in _ranges()) {
      if (range.segment.isMath &&
          selection.start >= range.start &&
          selection.end <= range.end) {
        return true;
      }
    }
    return false;
  }

  // ---------------------------------------------------------- البناء

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor = (_focused || _symbolKeyboardOpen)
        ? colorScheme.primary
        : colorScheme.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (widget.label != null) ...<Widget>[
          Text(
            widget.label!,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
        ],
        Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.enabled
                  ? borderColor
                  : borderColor.withOpacity(0.4),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_focused && widget.enabled)
                _buildEditingField(context)
              else
                _buildFinalDisplay(context),
              if (_symbolKeyboardOpen && widget.enabled)
                _buildSymbolKeyboard(context),
            ],
          ),
        ),
      ],
    );
  }

  /// العرض النهائي قبل اللمس: النص نفسه بصيغته المرسومة (كالورقة).
  Widget _buildFinalDisplay(BuildContext context) {
    final hasContent = widget.value.trim().isNotEmpty;
    return InkWell(
      onTap: widget.enabled ? _activateFromDisplay : null,
      canRequestFocus: false,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: hasContent
              ? TexText(
                  widget.value,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                )
              : Text(
                  widget.hint,
                  style: TextStyle(
                    color: Theme.of(context).disabledColor,
                    fontSize: 13,
                  ),
                ),
        ),
      ),
    );
  }

  /// حقل التحرير المباشر في مكانه نفسه، مع زر المعادلات الصغير الذي
  /// يظهر عند التركيز داخل الخانة.
  Widget _buildEditingField(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      // بداية الكتابة من جهة اتجاه الواجهة: في العربية (RTL) يبدأ
      // المؤشر والإدخال من اليمين، فتُكتب المعادلة من اليمين داخل الجملة.
      textDirection: Directionality.of(context).textDirection,
      enabled: widget.enabled,
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      style: const TextStyle(fontSize: 14, height: 1.6),
      decoration: InputDecoration(
        hintText: widget.hint,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        suffixIcon: widget.enabled
            ? IconButton(
                key: const ValueKey<String>('rich-content-math-toggle'),
                focusNode: _mathButtonFocusNode,
                tooltip: _symbolKeyboardOpen
                    ? 'إغلاق لوحة الرموز'
                    : 'إضافة معادلة',
                icon: const Icon(Icons.functions, size: 18),
                color: colorScheme.primary,
                style: IconButton.styleFrom(
                  backgroundColor: _symbolKeyboardOpen
                      ? colorScheme.primaryContainer
                      : Colors.transparent,
                  minimumSize: const Size(40, 40),
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                onPressed: _toggleSymbolKeyboard,
              )
            : null,
        suffixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
    );
  }

  // ---------------------------------------------------------- لوحة الرموز

  static const List<String> _numberKeys = <String>[
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
  ];
  static const List<String> _operatorKeys = <String>[
    '+', '−', '×', '÷', '=', '<', '>', '≤', '≥', '≠',
  ];
  static const List<String> _topLetterKeys = <String>[
    'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p',
  ];
  static const List<String> _middleLetterKeys = <String>[
    'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l',
  ];
  static const List<String> _bottomLetterKeys = <String>[
    'z', 'x', 'c', 'v', 'b', 'n', 'm',
  ];
  static const List<String> _greekKeys = <String>[
    'α', 'β', 'γ', 'δ', 'ε', 'θ', 'λ', 'μ', 'π', 'σ', 'φ', '∞',
  ];

  Widget _buildSymbolKeyboard(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // اللوحة تتبع اتجاه الواجهة المحيط: في العربية (RTL) يبدأ كل صف
    // من اليمين — أول مفتاح أقصى اليمين — كما تبدأ الكتابة اليدوية
    // والكيبورد العربي، فتبدأ المعادلة من اليمين لا من اليسار.
    return Container(
      key: const Key('rich-content-symbol-keyboard'),
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withOpacity(0.55),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _structureRow(),
          const SizedBox(height: 6),
          _keyRow(_numberKeys),
          _keyRow(_operatorKeys),
          _keyRow(_topLetterKeys),
          _keyRow(_middleLetterKeys, leadingFlex: 1, trailingFlex: 1),
          _keyRow(_bottomLetterKeys, leadingFlex: 2, trailingFlex: 2),
          _keyRow(_greekKeys),
          _utilityRow(),
        ],
      ),
    );
  }

  Widget _structureRow() {
    final children = <Widget>[
      _keyButton('كسر', onTap: _insertFraction, flex: 2, fontSize: 13),
      const SizedBox(width: 4),
      _keyButton('√', onTap: _insertSqrt),
      const SizedBox(width: 4),
      _keyButton('x²', onTap: () => _insertScript(superscript: true)),
      const SizedBox(width: 4),
      _keyButton('x₁', onTap: () => _insertScript(superscript: false)),
      const SizedBox(width: 4),
      _keyButton('( )', onTap: () => _insertFence('(', ')'), fontSize: 14),
      const SizedBox(width: 4),
      _keyButton('[ ]', onTap: () => _insertFence('[', ']'), fontSize: 14),
      const SizedBox(width: 4),
      _keyButton('{ }', onTap: () => _insertFence('{', '}'), fontSize: 14),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: children),
    );
  }

  Widget _utilityRow() {
    return Row(
      children: <Widget>[
        _keyButton('مسافة', onTap: _insertSpace, flex: 4, fontSize: 12),
        const SizedBox(width: 4),
        _keyButton('⌫', onTap: _deleteBeforeCaret, flex: 2),
        const SizedBox(width: 4),
        _keyButton('تم', onTap: _toggleSymbolKeyboard, flex: 2, fontSize: 13),
      ],
    );
  }

  Widget _keyRow(
    List<String> keys, {
    int leadingFlex = 0,
    int trailingFlex = 0,
  }) {
    final children = <Widget>[];
    if (leadingFlex > 0) {
      children.add(Expanded(flex: leadingFlex, child: const SizedBox.shrink()));
    }
    for (var index = 0; index < keys.length; index++) {
      if (index > 0 || leadingFlex > 0) {
        children.add(const SizedBox(width: 4));
      }
      final key = keys[index];
      children.add(_keyButton(key, onTap: () => _insertSymbol(key)));
    }
    if (trailingFlex > 0) {
      children.add(const SizedBox(width: 4));
      children.add(Expanded(flex: trailingFlex, child: const SizedBox.shrink()));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: children),
    );
  }

  Widget _keyButton(
    String label, {
    required VoidCallback onTap,
    int flex = 1,
    double fontSize = 16,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      flex: flex,
      child: Material(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// مقطع واحد من محتوى الحقل: نص عادي أو معادلة.
///
/// [display] هو ما يراه المدرس في حقل التحرير (نص عادي كما هو، ومعادلة
/// بصيغتها الخطية المقروءة)، و[latex] هو جسم المعادلة المخزَّن للمقاطع
/// الرياضية. المقاطع التي لم يلمسها التحرير تحتفظ بـ[latex] الأصلي
/// حرفياً، فلا تتغير صيغة قائمة لمجرد الكتابة في موضع آخر من الجملة.
class _InlineSegment {
  _InlineSegment.plain(this.display)
      : isMath = false,
        isBlock = false,
        latex = '';

  _InlineSegment.math(
    this.display,
    this.latex, {
    this.isBlock = false,
  }) : isMath = true;

  final bool isMath;
  final bool isBlock;

  String display;
  String latex;

  String get storedSource {
    if (!isMath) {
      return TexContent.escapeLiteral(display);
    }
    final trimmed = latex.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final marker = isBlock ? r'$$' : r'$';
    return '$marker$trimmed$marker';
  }

  void refreshStored() {
    if (isMath) {
      latex = _latexFromMathDisplay(display);
    }
  }
}

class _SegmentRange {
  const _SegmentRange({
    required this.index,
    required this.start,
    required this.end,
    required this.segment,
  });

  final int index;
  final int start;
  final int end;
  final _InlineSegment segment;
}

class _TextDiff {
  const _TextDiff(this.start, this.oldEnd, this.newEnd);

  final int start;
  final int oldEnd;
  final int newEnd;
}

_TextDiff _diff(String oldText, String newText) {
  final shortest = math.min(oldText.length, newText.length);
  var start = 0;
  while (start < shortest &&
      oldText.codeUnitAt(start) == newText.codeUnitAt(start)) {
    start++;
  }
  var oldEnd = oldText.length;
  var newEnd = newText.length;
  while (oldEnd > start &&
      newEnd > start &&
      oldText.codeUnitAt(oldEnd - 1) == newText.codeUnitAt(newEnd - 1)) {
    oldEnd--;
    newEnd--;
  }
  return _TextDiff(start, oldEnd, newEnd);
}

bool _rangeOverlapsEdit(_SegmentRange range, _TextDiff edit) {
  if (edit.oldEnd > edit.start) {
    return (range.start < edit.oldEnd && edit.start < range.end) ||
        (range.start == range.end &&
            edit.start >= range.start &&
            edit.start < edit.oldEnd);
  }
  return edit.start >= range.start && edit.start <= range.end;
}

// ---------------------------------------------------------- العرض الخطي

/// الصيغة الخطية المقروءة لمعادلة مخزَّنة: كسر `(a)/(b)`، جذر `√(x)`،
/// أسس بعلامات يونيكود حيثما أمكن وإلا `^(...)`، وبقية الرموز محارفها
/// المرئية (`α`، `×`...) — بلا أي كود تخزين.
String _mathDisplay(String latex) {
  if (latex.trim().isEmpty) {
    return '';
  }
  return _nodesDisplay(EquationModel.parse(latex).nodes);
}

String _nodesDisplay(List<EqNode> nodes) {
  final buffer = StringBuffer();
  for (final node in nodes) {
    _writeMathNode(buffer, node);
  }
  return buffer.toString();
}

void _writeMathNode(StringBuffer buffer, EqNode node) {
  if (node is EqText) {
    buffer.write(_displayRaw(node.text));
    return;
  }
  if (node is EqGroup) {
    for (final child in node.children) {
      _writeMathNode(buffer, child);
    }
    return;
  }
  if (node is EqFraction) {
    buffer.write('(');
    for (final child in node.numerator) {
      _writeMathNode(buffer, child);
    }
    buffer.write(')/(');
    for (final child in node.denominator) {
      _writeMathNode(buffer, child);
    }
    buffer.write(')');
    return;
  }
  if (node is EqSqrt) {
    if (node.root.isNotEmpty) {
      final root = _nodesDisplay(node.root);
      buffer.write(
        MathSymbols.hasSuperscriptForm(root)
            ? MathSymbols.toSuperscript(root)
            : '($root)',
      );
    }
    buffer.write('√(');
    for (final child in node.body) {
      _writeMathNode(buffer, child);
    }
    buffer.write(')');
    return;
  }
  if (node is EqSup) {
    _writeScriptBase(buffer, node.base);
    final exponent = _nodesDisplay(node.exponent);
    buffer.write(
      MathSymbols.hasSuperscriptForm(exponent)
          ? MathSymbols.toSuperscript(exponent)
          : '^($exponent)',
    );
    return;
  }
  if (node is EqSub) {
    _writeScriptBase(buffer, node.base);
    final subscript = _nodesDisplay(node.subscript);
    buffer.write(
      MathSymbols.hasSubscriptForm(subscript)
          ? MathSymbols.toSubscript(subscript)
          : '_($subscript)',
    );
    return;
  }
  if (node is EqFence) {
    buffer.write(_fenceDisplay(node.left));
    for (final child in node.body) {
      _writeMathNode(buffer, child);
    }
    buffer.write(_fenceDisplay(node.right));
    return;
  }
  if (node is EqAccent) {
    final bodyDisplay = _nodesDisplay(node.body);
    final grouped = _needsLinearGroup(node.body);
    if (grouped) {
      buffer.write('{');
    }
    buffer.write(bodyDisplay);
    if (grouped) {
      buffer.write('}');
    }
    buffer.write(_accentCombining(node.kind));
    return;
  }
}

/// قاعدة الأسس/الأدلة في الصيغة الخطية: تُكتب كما هي إن كانت ذرة واحدة،
/// وتُجمَّع بين `{...}` إن تعددت ذراتها (مثل `{x+1}^{2}`) كي لا يرتبط
/// الدليل بآخر محرف فقط عند التحويل العكسي.
void _writeScriptBase(StringBuffer buffer, List<EqNode> base) {
  final baseDisplay = _nodesDisplay(base);
  if (!_needsLinearGroup(base)) {
    buffer.write(baseDisplay);
    return;
  }
  buffer
    ..write('{')
    ..write(baseDisplay)
    ..write('}');
}

/// هل تحتاج عقدٌ متعددة الذرات تجميعاً صريحاً في الصيغة الخطية حتى
/// تبقى دلالتها عند قراءتها عكسياً؟ (قاعدة أسس/أدلة، جسم علامة فوقية).
bool _needsLinearGroup(List<EqNode> nodes) {
  if (nodes.isEmpty) {
    return false;
  }
  if (nodes.length > 1) {
    return true;
  }
  final node = nodes.single;
  if (node is EqGroup) {
    return _nodesDisplay(node.children).runes.length != 1;
  }
  if (node is EqText) {
    return node.text.runes.length > 1;
  }
  return false;
}

String _accentCombining(EqAccentKind kind) {
  return switch (kind) {
    EqAccentKind.vector => '\u20D7',
    EqAccentKind.hat => '\u0302',
    EqAccentKind.bar => '\u0304',
  };
}

String _fenceDisplay(String delimiter) {
  final value = delimiter
      .trim()
      .replaceAll(r'\left', '')
      .replaceAll(r'\right', '')
      .trim();
  if (value == '.') {
    return '';
  }
  if (value == r'\{') {
    return '{';
  }
  if (value == r'\}') {
    return '}';
  }
  return _displayRaw(value);
}

/// عرض مقطع نص حرفي من شجرة المعادلة: أوامر معروفة ← محارفها، بنى
/// كسر/جذر واردة خاماً ← صورتها الخطية، وما عداها محتوى مقروء.
/// (مرآة مبسطة لسلوك `EquationModel.readableText` مع الاحتفاظ بصيغة
/// الأسس التي يستطيع محوّل العرض العكسي قراءتها.)
String _displayRaw(String raw) {
  final buffer = StringBuffer();
  var index = 0;

  String readArgument() {
    while (index < raw.length && raw[index] == ' ') {
      index++;
    }
    if (index >= raw.length) {
      return '';
    }
    if (raw[index] != '{') {
      final char = raw[index];
      index++;
      return _displayRaw(char);
    }
    final start = index;
    var depth = 0;
    while (index < raw.length) {
      final char = raw[index];
      if (char == '{') {
        depth++;
      } else if (char == '}') {
        depth--;
        if (depth == 0) {
          index++;
          break;
        }
      }
      index++;
    }
    final inner =
        depth == 0 ? raw.substring(start + 1, index - 1) : raw.substring(start + 1);
    return _displayRaw(inner);
  }

  while (index < raw.length) {
    final match = MathSymbols.commandPattern.matchAsPrefix(raw, index);
    if (match != null) {
      final command = match.group(0)!;
      index = match.end;
      final escaped = MathSymbols.escapedCharacters[command];
      if (escaped != null) {
        buffer.write(escaped);
        continue;
      }
      final name = command.substring(1);
      if (name == 'left' || name == 'right') {
        if (index < raw.length && raw[index] == '.') {
          index++;
        }
        continue;
      }
      if (name == 'frac' || name == 'dfrac' || name == 'tfrac') {
        buffer.write('(${readArgument()})/(${readArgument()})');
        continue;
      }
      if (name == 'sqrt') {
        while (index < raw.length && raw[index] == ' ') {
          index++;
        }
        if (index < raw.length && raw[index] == '[') {
          final close = raw.indexOf(']', index);
          final rootText = close == -1
              ? _displayRaw(raw.substring(index + 1))
              : _displayRaw(raw.substring(index + 1, close));
          index = close == -1 ? raw.length : close + 1;
          buffer.write(
            MathSymbols.hasSuperscriptForm(rootText)
                ? MathSymbols.toSuperscript(rootText)
                : '($rootText)',
          );
        }
        buffer.write('√(${readArgument()})');
        continue;
      }
      final spacing = MathSymbols.spaceCommands[name];
      if (spacing != null) {
        if (spacing > 0) {
          buffer.write(' ');
        }
        continue;
      }
      if (MathSymbols.textCommands.contains(name)) {
        continue;
      }
      final glyph = MathSymbols.glyphFor(command);
      if (glyph != null) {
        buffer.write(glyph);
        continue;
      }
      buffer.write(RegExp(r'^[A-Za-z]+$').hasMatch(name) ? name : ' ');
      continue;
    }
    final char = raw[index];
    index++;
    if (char == '{' || char == '}' || char == r'$' || char == r'\') {
      continue;
    }
    if (char == '^' || char == '_') {
      if (index < raw.length) {
        final next = raw[index];
        final mapped = char == '^'
            ? MathSymbols.superscriptOf(next)
            : MathSymbols.subscriptOf(next);
        if (mapped != null) {
          buffer.write(mapped);
          index++;
        }
      }
      continue;
    }
    buffer.write(char);
  }
  return buffer.toString();
}

// ---------------------------------------------------------- التحويل العكسي

const Map<String, String> _superscriptChars = <String, String>{
  '⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4',
  '⁵': '5', '⁶': '6', '⁷': '7', '⁸': '8', '⁹': '9',
  '⁺': '+', '⁻': '-', '⁼': '=', '⁽': '(', '⁾': ')',
  'ⁿ': 'n', 'ⁱ': 'i',
};

const Map<String, String> _subscriptChars = <String, String>{
  '₀': '0', '₁': '1', '₂': '2', '₃': '3', '₄': '4',
  '₅': '5', '₆': '6', '₇': '7', '₈': '8', '₉': '9',
  '₊': '+', '₋': '-', '₌': '=', '₍': '(', '₎': ')',
  'ₐ': 'a', 'ₑ': 'e', 'ₒ': 'o', 'ₓ': 'x', 'ₕ': 'h',
  'ₖ': 'k', 'ₗ': 'l', 'ₘ': 'm', 'ₙ': 'n', 'ₚ': 'p',
  'ₛ': 's', 'ₜ': 't',
};

const Set<String> _combiningAccents = <String>{'\u20D7', '\u0302', '\u0304'};

bool _isMathDisplaySpecial(String char) =>
    char == '√' ||
    char == '(' ||
    char == '^' ||
    char == '_' ||
    char == '{' ||
    char == '}' ||
    _superscriptChars.containsKey(char) ||
    _subscriptChars.containsKey(char) ||
    _combiningAccents.contains(char);

/// يحوّل الصيغة الخطية المرئية إلى جسم LaTeX مخزَّن: أنماط الكسر
/// `(a)/(b)` والجذر `√(x)` (ودليله قبلها) والأسس `^(...)` والعلامات
/// المدمجة تُقرأ بنيوياً، وبقية المحارف تمر عبر
/// [MathSymbols.toLatex] (رموز مرئية ← أوامر قياسية آمنة).
String _latexFromMathDisplay(String display) {
  if (display.isEmpty) {
    return '';
  }
  final buffer = StringBuffer();
  var index = 0;
  while (index < display.length) {
    final char = display[index];

    if (_superscriptChars.containsKey(char) ||
        _subscriptChars.containsKey(char)) {
      final table = _superscriptChars.containsKey(char)
          ? _superscriptChars
          : _subscriptChars;
      final decoded = StringBuffer();
      while (index < display.length && table.containsKey(display[index])) {
        decoded.write(table[display[index]]);
        index++;
      }
      final decodedText = decoded.toString();
      if (identical(table, _superscriptChars) &&
          index < display.length &&
          display[index] == '√') {
        index++;
        final argument = _readDisplayArgument(display, index);
        buffer
          ..write(r'\sqrt[')
          ..write(_latexFromMathDisplay(decodedText))
          ..write(']{')
          ..write(_latexFromMathDisplay(argument.text))
          ..write('}');
        index = argument.next;
        continue;
      }
      buffer
        ..write(identical(table, _superscriptChars) ? '^{' : '_{')
        ..write(_latexFromMathDisplay(decodedText))
        ..write('}');
      continue;
    }

    if (char == '√') {
      index++;
      final argument = _readDisplayArgument(display, index);
      buffer
        ..write(r'\sqrt{')
        ..write(_latexFromMathDisplay(argument.text))
        ..write('}');
      index = argument.next;
      continue;
    }

    if (char == '(') {
      final group = _readBalanced(display, index, '(', ')');
      final next = group.next;
      if (next < display.length &&
          display[next] == '/' &&
          next + 1 < display.length &&
          display[next + 1] == '(') {
        final denominator = _readBalanced(display, next + 1, '(', ')');
        buffer
          ..write(r'\frac{')
          ..write(_latexFromMathDisplay(group.text))
          ..write('}{')
          ..write(_latexFromMathDisplay(denominator.text))
          ..write('}');
        index = denominator.next;
        continue;
      }
      if (next < display.length && display[next] == '√') {
        final argument = _readDisplayArgument(display, next + 1);
        buffer
          ..write(r'\sqrt[')
          ..write(_latexFromMathDisplay(group.text))
          ..write(']{')
          ..write(_latexFromMathDisplay(argument.text))
          ..write('}');
        index = argument.next;
        continue;
      }
      buffer
        ..write('(')
        ..write(_latexFromMathDisplay(group.text))
        ..write(')');
      index = next;
      continue;
    }

    if (char == '^' || char == '_') {
      index++;
      if (index < display.length && display[index] == '(') {
        final group = _readBalanced(display, index, '(', ')');
        buffer
          ..write(char)
          ..write('{')
          ..write(_latexFromMathDisplay(group.text))
          ..write('}');
        index = group.next;
        continue;
      }
      if (index < display.length) {
        final argument = _readDisplayArgument(display, index);
        buffer
          ..write(char)
          ..write('{')
          ..write(_latexFromMathDisplay(argument.text))
          ..write('}');
        index = argument.next;
        continue;
      }
      buffer.write('$char{}');
      continue;
    }

    if (char == '{') {
      final group = _readBalanced(display, index, '{', '}');
      final next = group.next;
      // تجميع خطي مولَّد لقاعدة أسس/أدلة أو لجسم علامة فوقية (`{AB}⃗`،
      // `{x+1}²`): يُقرأ تجميعاً حقيقياً لا قوسين حرفيين، وإلا ربط
      // الدليل/العلامة بآخر محرف فقط وتغيّر المعنى.
      if (next < display.length &&
          _combiningAccents.contains(display[next])) {
        final accent = display[next];
        final command = accent == '\u20D7'
            ? r'\vec'
            : accent == '\u0302'
                ? r'\hat'
                : r'\bar';
        buffer
          ..write(command)
          ..write('{')
          ..write(_latexFromMathDisplay(group.text))
          ..write('}');
        index = next + 1;
        continue;
      }
      if (next < display.length &&
          (display[next] == '^' ||
              display[next] == '_' ||
              _superscriptChars.containsKey(display[next]) ||
              _subscriptChars.containsKey(display[next]))) {
        buffer
          ..write('{')
          ..write(_latexFromMathDisplay(group.text))
          ..write('}');
        index = next;
        continue;
      }
      buffer
        ..write(r'\{')
        ..write(_latexFromMathDisplay(group.text))
        ..write(r'\}');
      index = next;
      continue;
    }
    if (char == '}') {
      buffer.write(r'\}');
      index++;
      continue;
    }

    if (_combiningAccents.contains(char)) {
      index++;
      _wrapLastAtom(buffer, char);
      continue;
    }

    final start = index;
    while (index < display.length && !_isMathDisplaySpecial(display[index])) {
      index++;
    }
    buffer.write(MathSymbols.toLatex(display.substring(start, index)));
  }
  return buffer.toString();
}

({String text, int next}) _readBalanced(
  String display,
  int start,
  String open,
  String close,
) {
  if (start >= display.length || display[start] != open) {
    return (text: '', next: start);
  }
  var depth = 0;
  var index = start;
  while (index < display.length) {
    final char = display[index];
    if (char == open) {
      depth++;
    } else if (char == close) {
      depth--;
      if (depth == 0) {
        return (
          text: display.substring(start + 1, index),
          next: index + 1,
        );
      }
    }
    index++;
  }
  return (text: display.substring(start + 1), next: display.length);
}

({String text, int next}) _readDisplayArgument(String display, int start) {
  if (start >= display.length) {
    return (text: '', next: start);
  }
  if (display[start] == '(') {
    return _readBalanced(display, start, '(', ')');
  }
  if (display[start] == '√') {
    final inner = _readDisplayArgument(display, start + 1);
    return (text: display.substring(start, inner.next), next: inner.next);
  }
  var end = start + 1;
  final unit = display.codeUnitAt(start);
  if (unit >= 0xD800 && unit <= 0xDBFF && end < display.length) {
    end = start + 2;
  }
  return (text: display.substring(start, end), next: end);
}

bool _isLatinLetter(String char) {
  if (char.length != 1) {
    return false;
  }
  final unit = char.codeUnitAt(0);
  return (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
}

/// يغلّف آخر ذرة في [buffer] (حرف، أو أمر، أو مجموعة بين قوسين/معقوفين)
/// بأمر علامة فوقية مقابل للعلامة المدمجة `combining`.
void _wrapLastAtom(StringBuffer buffer, String combining) {
  final text = buffer.toString();
  if (text.trim().isEmpty) {
    return;
  }
  final command = combining == '\u20D7'
      ? r'\vec'
      : combining == '\u0302'
          ? r'\hat'
          : r'\bar';
  int? atomStart;
  if (text.endsWith('}') || text.endsWith(')')) {
    final closeSymbol = text[text.length - 1];
    final openSymbol = closeSymbol == '}' ? '{' : '(';
    var depth = 0;
    for (var index = text.length - 1; index >= 0; index--) {
      final char = text[index];
      if (char == closeSymbol) {
        depth++;
      } else if (char == openSymbol) {
        depth--;
        if (depth == 0) {
          atomStart = index;
          break;
        }
      }
    }
    if (atomStart != null && closeSymbol == '}') {
      var cursor = atomStart - 1;
      while (cursor >= 0 && _isLatinLetter(text[cursor])) {
        cursor--;
      }
      if (cursor >= 0 && text[cursor] == r'\') {
        atomStart = cursor;
      }
    }
  }
  if (atomStart == null) {
    var cursor = text.length - 1;
    while (cursor >= 0 && _isLatinLetter(text[cursor])) {
      cursor--;
    }
    atomStart =
        (cursor >= 0 && text[cursor] == r'\') ? cursor : text.length - 1;
  }
  final atom = text.substring(atomStart);
  if (atom.isEmpty) {
    return;
  }
  buffer
    ..clear()
    ..write(text.substring(0, atomStart))
    ..write(command)
    ..write('{')
    ..write(atom)
    ..write('}');
}
