import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../data/typed_text.dart';

/// Connects the phone's keyboard to a terminal while [focusNode] has the focus.
/// A real keyboard goes straight to the terminal view and doesn't pass through here.
class SoftKeyboard extends StatefulWidget {
  const SoftKeyboard({
    super.key,
    required this.terminal,
    required this.focusNode,
    required this.enabled,
    required this.child,
  });
  final Terminal terminal;
  final FocusNode focusNode;
  final bool enabled;
  final Widget child;

  @override
  State<SoftKeyboard> createState() => SoftKeyboardState();
}

class SoftKeyboardState extends State<SoftKeyboard> with TextInputClient {
  TextInputConnection? _connection;
  final _typed = TypedText();
  Timer? _idle;

  bool get _wanted => widget.enabled && widget.focusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(SoftKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_sync);
      widget.focusNode.addListener(_sync);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_sync);
    _idle?.cancel();
    _connection?.close();
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    final open = _connection?.attached ?? false;
    if (_wanted && !open) {
      show();
    } else if (!_wanted && open) {
      _connection!.close();
      _connection = null;
    }
  }

  /// Opens the keyboard, also when it was put away while the terminal kept the focus.
  void show() {
    if (!_wanted) return;
    if (!(_connection?.attached ?? false)) {
      _connection = TextInput.attach(
        this,
        TextInputConfiguration(
          // No suggestions or corrections, and nothing of what is typed is learned.
          inputType: TextInputType.visiblePassword,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          inputAction: TextInputAction.go,
          keyboardAppearance: Theme.of(context).brightness,
        ),
      );
      _reset();
    }
    _connection!.show();
  }

  void _reset() {
    _typed.reset();
    _connection?.setEditingState(currentTextEditingValue);
  }

  @override
  TextEditingValue get currentTextEditingValue => TextEditingValue(
    text: _typed.text,
    selection: TextSelection.collapsed(offset: _typed.text.length),
  );

  @override
  void updateEditingValue(TextEditingValue value) {
    final change = _typed.update(value.text);
    for (var i = 0; i < change.deletes; i++) {
      widget.terminal.keyInput(TerminalKey.backspace);
    }
    if (change.inserts.isNotEmpty) widget.terminal.textInput(change.inserts);
    _idle?.cancel();
    if (_typed.worn) {
      _reset();
    } else if (_typed.used) {
      // Kept short, so old commands don't stay in the keyboard's memory.
      _idle = Timer(const Duration(seconds: 1), _reset);
    }
  }

  @override
  void performAction(TextInputAction action) => widget.terminal.keyInput(TerminalKey.enter);

  @override
  void connectionClosed() => _connection = null;

  @override
  AutofillScope? get currentAutofillScope => null;
  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}
  @override
  void showAutocorrectionPromptRect(int start, int end) {}
  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  Widget build(BuildContext context) => widget.child;
}
