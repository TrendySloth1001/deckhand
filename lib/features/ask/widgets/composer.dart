import 'package:flutter/material.dart';

import '../../../ui/ui.dart';
import 'look.dart';

/// Where the person types, with what Ask may do in view.
class Composer extends StatelessWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.hint,
    required this.acts,
    required this.running,
    required this.onSend,
    required this.onStop,
    required this.onControls,
    this.onPoint,
    this.about,
    this.onForget,
    this.canType = true,
    this.waiting = false,
  });
  final TextEditingController controller;
  final String hint;

  /// Whether it may do more than read.
  final bool acts;
  final bool running, canType;

  /// An action waits for the person's OK.
  final bool waiting;
  final VoidCallback onSend, onStop, onControls;

  /// Chooses an app to ask about.
  final VoidCallback? onPoint, onForget;
  final String? about;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t, round = context.look.round(Gap.radiusSheet);
    final stop = running && !canType;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.controlBorder),
        borderRadius: round,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (about != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 6, top: 2),
                child: AppTag(about!, tone: Tone.accent, onRemove: onForget),
              ),
            ),
          TextField(
            controller: controller,
            enabled: !stop,
            minLines: 1,
            maxLines: 5,
            maxLength: 4000,
            buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
            textCapitalization: TextCapitalization.sentences,
            style: t.body.copyWith(fontSize: 15),
            decoration: InputDecoration(
              hintText: stop ? (waiting ? 'Waiting for your OK' : 'Claude is working') : hint,
              hintStyle: TextStyle(color: c.fgFaint),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            ),
          ),
          Row(
            children: [
              if (onPoint != null)
                AppIconButton(LucideIcons.atSign, label: 'Choose what to ask about', onPressed: onPoint),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      borderRadius: round,
                      onTap: onControls,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: Gap.touch),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                acts ? LucideIcons.fingerprint : LucideIcons.eye,
                                size: 14,
                                color: acts ? Tone.warning.of(c) : c.fgFaint,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  acts ? 'Acts with your OK' : 'Only reads',
                                  overflow: TextOverflow.ellipsis,
                                  style: t.caption,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // While Claude waits for an answer, both are of use.
              if (running) _Round(LucideIcons.square, 'Stop', onStop, strong: stop),
              if (!stop) ...[
                const SizedBox(width: 6),
                ValueListenableBuilder(
                  valueListenable: controller,
                  builder: (_, v, _) => _Round(LucideIcons.arrowUp, 'Send', v.text.trim().isEmpty ? null : onSend),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.icon, this.label, this.onTap, {this.strong = true});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.c, on = strong && onTap != null;
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      constraints: const BoxConstraints(minWidth: Gap.touch, minHeight: Gap.touch),
      style: IconButton.styleFrom(
        backgroundColor: on ? c.accent : c.control,
        foregroundColor: on ? c.onAccent : c.fgDim,
        disabledBackgroundColor: c.control,
        disabledForegroundColor: c.fgFaint,
        shape: RoundedRectangleBorder(borderRadius: context.look.round(Gap.radiusCard + 2)),
      ),
    );
  }
}

/// A question to begin with.
class StarterCard extends StatelessWidget {
  const StarterCard(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c, round = context.look.round(Gap.radiusCard);
    return Semantics(
      button: true,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: round,
          side: BorderSide(color: c.cardBorder),
        ),
        child: InkWell(
          borderRadius: round,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                TintIcon(questionIcon(text)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(text, style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
                ),
                Icon(Icons.chevron_right, size: 18, color: c.fgFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
