import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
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
    final look = LookScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => LookScope(
        look: look,
        child: _NextPlayerDialog(player: widget.save.players.length + 1),
      ),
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
    return _DarkDialog(
      title: l10n.replayCountsTitle,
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
        QuietButton(
          strong: true,
          label: l10n.nextPlayer,
          onPressed: () => unawaited(_nextPlayer()),
        ),
        QuietButton(
          label: l10n.close,
          onPressed: () => Navigator.of(context).pop(false),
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
    return _DarkDialog(
      title: l10n.startPlayerTitle(player),
      content: Text(l10n.startPlayerDetails(player - 1)),
      actions: [
        QuietButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        QuietButton(
          strong: true,
          label: l10n.startPlayer(player),
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

class _DarkDialog extends StatelessWidget {
  const _DarkDialog({
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    onPopInvokedWithResult: (_, result) {
      // Closed by Android back or a tap beside it. The buttons give a result,
      // and have their own sound.
      if (result == null) MenuSounds.of(context)(MenuSound.back);
    },
    child: AlertDialog(
      scrollable: true,
      // Not see-through: text of the screen behind would show between its
      // lines.
      backgroundColor: LookScope.of(context).fill,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: BeveledRectangleBorder(
        side: BorderSide(color: LookScope.of(context).quietLine, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(14)),
      ),
      title: Text(title, style: boldText(context, 26)),
      contentTextStyle: quietText(context),
      content: content,
      actions: actions,
      actionsOverflowButtonSpacing: 12,
    ),
  );
}
