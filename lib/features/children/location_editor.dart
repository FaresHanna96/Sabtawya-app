import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/location_service.dart';
import '../../core/services/map_link_resolver.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/map_location.dart';
import '../../core/utils/ui.dart';

/// Sets a child's home on the map. Two light tiles side by side do the common
/// things: use where the phone is now (asked first: "are you at the home?",
/// since tapping it at church would file the church), or paste a Google Maps
/// link from the clipboard (shortened links are opened for you; «إزاي؟» says
/// how to copy one). Typing a link or coordinates is there too, read once the
/// typing pauses. It shows what was understood, warns when the place looks
/// wrong, and lets the place be looked at on the map, changed or cleared.
class LocationEditor extends StatefulWidget {
  const LocationEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.fetchCurrent,
    this.resolveLink,
    this.readClipboard,
    this.typingPause = const Duration(milliseconds: 700),
  });

  final MapLocation? value;
  final ValueChanged<MapLocation?> onChanged;

  /// Where the phone is. Defaults to the real one; tests give their own.
  final Future<PhoneFix> Function()? fetchCurrent;

  /// Opens a shortened link. Defaults to the server function.
  final Future<ResolvedLink> Function(String text)? resolveLink;

  /// What is on the clipboard. Defaults to the real one.
  final Future<String?> Function()? readClipboard;

  /// How long typing must pause before it is read.
  final Duration typingPause;

  @override
  State<LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<LocationEditor> {
  final _typed = TextEditingController();
  Timer? _pause;
  String? _problem;
  String? _warning;
  bool _busy = false;
  bool _reading = false;
  bool _typing = false;

  @override
  void dispose() {
    _pause?.cancel();
    _typed.dispose();
    super.dispose();
  }

  /// Takes [place] as the answer, with a warning when it looks off.
  void _accept(
    MapLocation place, {
    double? accuracy,
    bool approximate = false,
  }) {
    String? warning;
    if (approximate) {
      warning = AppStrings.locationFromPlacePage;
    } else if (accuracy != null && accuracy > 150) {
      warning = AppStrings.locationWeakFix(accuracy.round());
    } else if (!place.isInEgypt) {
      warning = AppStrings.locationOutsideEgypt;
    }
    setState(() {
      _problem = null;
      _warning = warning;
    });
    widget.onChanged(place);
  }

  /// Reads [text]: a link or coordinates, or a shortened link opened first.
  Future<void> _read(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      setState(() => _problem = null);
      return;
    }
    final place = MapLocation.parse(trimmed);
    if (place != null) {
      _accept(place);
      return;
    }
    if (MapLocation.isShortLink(trimmed)) {
      setState(() {
        _reading = true;
        _problem = null;
      });
      final opened =
          await (widget.resolveLink ?? MapLinkResolver.resolve)(trimmed);
      if (!mounted) return;
      setState(() => _reading = false);
      if (opened.place != null) {
        _accept(opened.place!, approximate: opened.approximate);
      } else {
        setState(() => _problem = opened.opened
            ? AppStrings.locationNamedPlace
            : AppStrings.locationShortLink);
      }
      return;
    }
    setState(() => _problem = AppStrings.locationNotRecognised);
  }

  void _onTyped(String text) {
    _pause?.cancel();
    setState(() => _problem = null);
    // Wait for the typing to pause: "30.0" on the way to "30.0561" is not a
    // place yet.
    _pause = Timer(widget.typingPause, () => _read(text));
  }

  Future<void> _fromClipboard() async {
    String? text;
    try {
      text = widget.readClipboard != null
          ? await widget.readClipboard!()
          : (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {}
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() => _problem = AppStrings.locationClipboardEmpty);
      return;
    }
    _pause?.cancel();
    _typed.text = text.trim();
    await _read(text);
  }

  /// Makes sure the person is at the child's home before the phone's own
  /// place is taken as the home: tapping it at church files the church.
  Future<void> _confirmThenUseCurrent() async {
    final atHome = await Ui.confirm(
      context,
      title: AppStrings.locationAtHomeTitle,
      message: AppStrings.locationAtHomeBody,
      confirmLabel: AppStrings.locationAtHomeConfirm,
    );
    if (atHome && mounted) await _useCurrent();
  }

  void _showHelp() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                AppStrings.locationHelpTitle,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text(
                AppStrings.locationHowTo,
                style: TextStyle(fontSize: 14, height: 1.6),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  _fromClipboard();
                },
                icon: const Icon(Icons.content_paste_rounded),
                label: const Text(AppStrings.locationPasteButton),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startTyping() => setState(() => _typing = true);

  Future<void> _useCurrent() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final fix = await (widget.fetchCurrent ?? LocationService.current)();
      if (!mounted) return;
      _typed.clear();
      _accept(fix.place, accuracy: fix.accuracy);
    } on LocationFailure catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } catch (_) {
      if (mounted) setState(() => _problem = AppStrings.locationFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clear() {
    _pause?.cancel();
    _typed.clear();
    setState(() {
      _problem = null;
      _warning = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.value;
    final working = _busy || _reading;
    final showTyping = _typing || _typed.text.isNotEmpty;
    const compactButton = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.pin_drop_outlined,
                color: AppColors.coral, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                AppStrings.locationTitle,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
            if (place != null)
              TextButton.icon(
                onPressed: _clear,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text(AppStrings.locationClear),
                style: compactButton.merge(
                  TextButton.styleFrom(foregroundColor: AppColors.danger),
                ),
              )
            else
              TextButton.icon(
                onPressed: _showHelp,
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                label: const Text(AppStrings.locationHelp),
                style: compactButton,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (place != null) ...[
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: AppColors.success, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        place.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.readable(AppColors.success),
                        ),
                      ),
                    ),
                  ),
                ),
                // An icon, so the coordinates keep one line on a phone.
                IconButton(
                  tooltip: AppStrings.locationOpen,
                  onPressed: () => launchUrl(place.viewUri,
                      mode: LaunchMode.externalApplication),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.map_outlined,
                      color: AppColors.readable(AppColors.navy)),
                ),
                working
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    : PopupMenuButton<_Change>(
                        tooltip: AppStrings.locationChange,
                        onSelected: (choice) {
                          switch (choice) {
                            case _Change.current:
                              _confirmThenUseCurrent();
                            case _Change.paste:
                              _fromClipboard();
                            case _Change.type:
                              _startTyping();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: _Change.current,
                            child: ListTile(
                              leading: Icon(Icons.my_location_rounded),
                              title: Text(AppStrings.locationUseCurrent),
                            ),
                          ),
                          PopupMenuItem(
                            value: _Change.paste,
                            child: ListTile(
                              leading: Icon(Icons.content_paste_rounded),
                              title: Text(AppStrings.locationPasteButton),
                            ),
                          ),
                          PopupMenuItem(
                            value: _Change.type,
                            child: ListTile(
                              leading: Icon(Icons.keyboard_alt_outlined),
                              title: Text(AppStrings.locationPasteLabel),
                            ),
                          ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                AppStrings.locationChange,
                                style: TextStyle(
                                  color: AppColors.readable(AppColors.navy),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Icon(Icons.arrow_drop_down_rounded,
                                  color: AppColors.readable(AppColors.navy)),
                            ],
                          ),
                        ),
                      ),
              ],
            ),
          ),
          if (_warning != null) _Note(_warning!, AppColors.warning),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Choice(
                  icon: Icons.my_location_rounded,
                  title: _busy
                      ? AppStrings.locationLocating
                      : AppStrings.locationUseCurrent,
                  busy: _busy,
                  onTap: working ? null : _confirmThenUseCurrent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Choice(
                  icon: Icons.content_paste_rounded,
                  title: _reading
                      ? AppStrings.locationReadingLink
                      : AppStrings.locationPasteButton,
                  busy: _reading,
                  onTap: working ? null : _fromClipboard,
                ),
              ),
            ],
          ),
        if (_problem != null) _Note(_problem!, AppColors.danger),
        if (!showTyping && place == null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _startTyping,
              icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
              label: const Text(AppStrings.locationTypeInstead),
            ),
          )
        else if (showTyping)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              controller: _typed,
              onChanged: _onTyped,
              onSubmitted: _read,
              autofocus: _typing && _typed.text.isEmpty,
              keyboardType: TextInputType.text,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: AppStrings.locationPasteLabel,
                hintText: 'https://maps.app.goo.gl/…  /  30.0561, 31.3416',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
          ),
      ],
    );
  }
}

enum _Change { current, paste, type }

class _Note extends StatelessWidget {
  const _Note(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          text,
          style: TextStyle(fontSize: 12.5, color: AppColors.readable(color), height: 1.4),
        ),
      );
}

/// One of the two ways to set the place: a light tinted tile, icon over a
/// short label, so it never competes with the page's own Save button.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(AppColors.navy);
    return Material(
      color: AppColors.navy.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                busy
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Icon(icon, size: 26, color: fg),
                const SizedBox(height: 6),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
