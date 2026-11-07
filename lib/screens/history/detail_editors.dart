import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../state/settings_controller.dart';
import 'history_strings.dart';

/// Longest note the detail page stores.
const int historyMaxNoteLength = 280;

/// Dialog that edits a result's note. Pops the new text (possibly empty, which
/// clears the note) or null when cancelled.
class NoteEditorDialog extends StatefulWidget {
  const NoteEditorDialog({super.key, required this.initial});

  final String initial;

  @override
  State<NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<NoteEditorDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AlertDialog(
      title: Text(widget.initial.trim().isEmpty ? l10n.historyAddNote : l10n.historyEditNote),
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          maxLength: historyMaxNoteLength,
          textCapitalization: TextCapitalization.sentences,
          style: AppText.bodyLarge,
          decoration: InputDecoration(hintText: l10n.historyNoteHint),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}

/// Result of [PlayerPickerSheet]: the chosen player (null = no player).
@immutable
class PlayerPick {
  const PlayerPick(this.name);

  final String? name;
}

/// Bottom sheet to choose who a result belongs to: no player, one of the
/// known players, or a newly typed name.
class PlayerPickerSheet extends StatefulWidget {
  const PlayerPickerSheet({super.key, required this.players, required this.current});

  /// Known player names (roster first, then names only found in history).
  final List<String> players;
  final String? current;

  @override
  State<PlayerPickerSheet> createState() => _PlayerPickerSheetState();
}

class _PlayerPickerSheetState extends State<PlayerPickerSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submitNew() {
    final String? name = SettingsController.normalizePlayerName(_controller.text);
    if (name == null) return;
    // Reuse the existing spelling when the name is already known.
    final String match = widget.players.firstWhere(
      (String p) => p.toLowerCase() == name.toLowerCase(),
      orElse: () => name,
    );
    Navigator.of(context).pop(PlayerPick(match));
  }

  Widget _option(BuildContext context, {required String? value, required String label, IconData? icon}) {
    final bool selected = value == widget.current;
    return ListTile(
      selected: selected,
      leading: Icon(
        icon ?? (selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        color: selected ? AppColors.accent : AppColors.textMuted,
      ),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: selected ? const Icon(Icons.check, color: AppColors.accent) : null,
      onTap: () => Navigator.of(context).pop(PlayerPick(value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final MediaQueryData mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: mq.size.height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                child: Semantics(header: true, child: Text(l10n.historyChoosePlayer, style: AppText.title)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  children: <Widget>[
                    _option(context, value: null, label: l10n.noPlayer),
                    for (final String p in widget.players) _option(context, value: p, label: p),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.sm, AppSpacing.md),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: SettingsController.maxPlayerNameLength,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submitNew(),
                        decoration: InputDecoration(
                          labelText: l10n.historyNewPlayer,
                          hintText: l10n.historyNewPlayerHint,
                          counterText: '',
                          prefixIcon: const Icon(Icons.person_add_alt),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (BuildContext context, TextEditingValue value, Widget? _) => IconButton.filled(
                        tooltip: l10n.add,
                        onPressed: value.text.trim().isEmpty ? null : _submitNew,
                        icon: const Icon(Icons.check),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
