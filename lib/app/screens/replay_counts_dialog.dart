import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// For the owner during the fun test: replays per player, newest first.
///
/// Its route returns true when the owner taps Next player.
class ReplayCountsDialog extends StatelessWidget {
  const ReplayCountsDialog({required this.save, super.key});

  final SaveStore save;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final replays = save.replaysByPlayer;

    return AlertDialog(
      scrollable: true,
      title: Text(l10n.replayCountsTitle),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (save.countsLost) Text(l10n.countsLost),
          if (save.notSaved) Text(l10n.countNotSaved),
          for (var player = replays.length; player > 0; player--)
            Text(l10n.playerReplays(player, replays[player - 1])),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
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
