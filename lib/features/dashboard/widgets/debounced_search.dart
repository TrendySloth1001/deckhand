import 'dart:async';

import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// A search box that waits for a pause in typing, because every change is a request.
class DebouncedSearch extends StatefulWidget {
  const DebouncedSearch({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<DebouncedSearch> createState() => _DebouncedSearchState();
}

class _DebouncedSearchState extends State<DebouncedSearch> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SearchField(
    hint: widget.hint,
    onChanged: (v) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 350), () => widget.onChanged(v.trim()));
    },
  );
}
