import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// For the owner during the fun test: the counts per player, newest first.
///
/// Its route returns true when the next player has been started and saved.
class ReplayCountsDialog extends StatefulWidget {
  const ReplayCountsDialog({required this.save, super.key});

  final SaveStore save;

  @override
  State<ReplayCountsDialog> createState() => _ReplayCountsDialogState();
}

class _ReplayCountsDialogState extends State<ReplayCountsDialog> {
  Future<void> _nextPlayer() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _NextPlayerDialog(player: widget.save.players.length + 1),
    );
    if (!mounted || confirmed != true) return;
    if (widget.save.startNextPlayer()) {
      Navigator.of(context).pop(true);
    } else {
      // Stay open and show the warning.
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final save = widget.save;
    final players = [
      for (final (index, player) in save.players.indexed)
        Text(
          l10n.playerCounts(
            index + 1,
            player.replays,
            player.reopened,
            player.broken,
          ),
        ),
    ];
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.replayCountsTitle),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // First, so a small screen shows it without scrolling.
          players.last,
          if (save.countsLost) Text(l10n.countsLost),
          if (save.unreadable) Text(l10n.saveUnreadable),
          if (save.notSaved) Text(l10n.countNotSaved),
          ...players.reversed.skip(1),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => unawaited(_nextPlayer()),
          child: Text(l10n.nextPlayer),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

class _NextPlayerDialog extends StatelessWidget {
  const _NextPlayerDialog({required this.player});

  final int player;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.startPlayerTitle(player)),
      content: Text(l10n.startPlayerDetails(player - 1)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.startPlayer(player)),
        ),
      ],
    );
  }
}
