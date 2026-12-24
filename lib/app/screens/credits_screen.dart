import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/glass_page.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// What the game is made with. The licences are those that Flutter collects
/// when it builds the app.
class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  List<MapEntry<String, List<LicenseEntry>>> _packages = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final found = <String, List<LicenseEntry>>{};
    // An error costs only the licences that could not be read.
    final licences = LicenseRegistry.licenses.handleError(
      (Object error, StackTrace stack) => FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell credits',
        ),
      ),
    );
    await for (final licence in licences) {
      for (final package in licence.packages) {
        (found[package] ??= []).add(licence);
      }
    }
    if (!mounted) return;
    setState(
      () => _packages = found.entries.toList()
        ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassPage(
      title: l10n.credits,
      onBack: () => Navigator.of(context).maybePop(),
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: _packages.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return GlassPanel(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(l10n.creditsText, style: quietText(context)),
              ),
            );
          }
          final MapEntry(key: name, value: licences) = _packages[index - 1];
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GlassRows(
              children: [
                GlassRow(
                  label: name,
                  onTap: () => openPage(
                    context,
                    _LicencePage(name: name, licences: licences),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LicencePage extends StatefulWidget {
  const _LicencePage({required this.name, required this.licences});

  final String name;
  final List<LicenseEntry> licences;

  @override
  State<_LicencePage> createState() => _LicencePageState();
}

class _LicencePageState extends State<_LicencePage> {
  /// In pieces, because some are very long and only what is seen is laid out.
  late final List<LicenseParagraph> _paragraphs = [
    for (final licence in widget.licences) ...licence.paragraphs,
  ];

  @override
  Widget build(BuildContext context) => GlassPage(
    title: widget.name,
    onBack: () => Navigator.of(context).maybePop(),
    child: GlassPanel(
      child: ListView.builder(
        padding: const EdgeInsets.all(18),
        itemCount: _paragraphs.length,
        itemBuilder: (context, index) {
          final paragraph = _paragraphs[index];
          final centred = paragraph.indent == LicenseParagraph.centeredIndent;
          return Padding(
            padding: EdgeInsets.only(
              bottom: 12,
              left: centred ? 0 : 12.0 * paragraph.indent,
            ),
            child: Text(
              paragraph.text,
              textAlign: centred ? TextAlign.center : TextAlign.start,
              style: quietText(context),
            ),
          );
        },
      ),
    ),
  );
}
