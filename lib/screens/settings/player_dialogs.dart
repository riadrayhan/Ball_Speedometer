import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../state/settings_controller.dart';
import 'players_strings.dart';

/// Asks for a player name. Resolves to the normalized name, or null when
/// cancelled. Rejects empty names and names already used by another player
/// (case-insensitive); [initial] is the current name when renaming.
Future<String?> showPlayerNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? initial,
}) {
  final SettingsController settings = context.read<SettingsController>();
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) => _PlayerNameDialog(
      title: title,
      confirmLabel: confirmLabel,
      initial: initial,
      settings: settings,
    ),
  );
}

/// A circular avatar with the player's initial, tinted per name.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.name, this.size = 40});

  final String name;
  final double size;

  static const List<Color> _palette = <Color>[
    AppColors.accent,
    AppColors.accentCyan,
    AppColors.warning,
    AppColors.football,
    AppColors.cricket,
    Color(0xFFB28CFF),
  ];

  /// Stable colour for [name] (independent of list order).
  static Color colorFor(String name) {
    int hash = 0;
    for (final int unit in name.toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _palette[hash % _palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final Color color = colorFor(name);
    final String initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.16),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(
          initial,
          style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: color, height: 1.1),
        ),
      ),
    );
  }
}

class _PlayerNameDialog extends StatefulWidget {
  const _PlayerNameDialog({required this.title, required this.confirmLabel, required this.initial, required this.settings});

  final String title;
  final String confirmLabel;
  final String? initial;
  final SettingsController settings;

  @override
  State<_PlayerNameDialog> createState() => _PlayerNameDialogState();
}

class _PlayerNameDialogState extends State<_PlayerNameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial ?? '');
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Error text for [raw], or null when it can be saved.
  String? _validate(String raw, L10n l10n) {
    final String? name = SettingsController.normalizePlayerName(raw);
    if (name == null) return l10n.playersNameEmpty;
    final String? initial = widget.initial;
    final bool unchanged = initial != null && name.toLowerCase() == initial.toLowerCase();
    if (!unchanged && widget.settings.hasPlayer(name)) return l10n.playersNameTaken;
    return null;
  }

  void _submit() {
    final L10n l10n = L10n.of(context);
    final String? error = _validate(_controller.text, l10n);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(SettingsController.normalizePlayerName(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: SettingsController.maxPlayerNameLength,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        style: AppText.bodyLarge,
        decoration: InputDecoration(
          labelText: l10n.playersNameLabel,
          hintText: l10n.playersNameHint,
          errorText: _error,
          prefixIcon: const Icon(Icons.person_outline_rounded),
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
