import 'package:flutter/material.dart';

import '../../core/widgets/date_picker.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/announcement.dart';

enum _Kind { none, rsvp, custom }

/// «إضافة سؤال» while writing an announcement. Reports the question, or null
/// when there is none.
class PollEditor extends StatefulWidget {
  const PollEditor({super.key, required this.onChanged});

  final ValueChanged<PollDraft?> onChanged;

  @override
  State<PollEditor> createState() => _PollEditorState();
}

class _PollEditorState extends State<PollEditor> {
  var _kind = _Kind.none;
  final _choices = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  bool _multi = false;
  DateTime? _closesAt;

  @override
  void dispose() {
    for (final c in _choices) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged(switch (_kind) {
      _Kind.none => null,
      _Kind.rsvp => PollDraft(
          options: AppStrings.rsvpChoices,
          multi: _multi,
          closesAt: _closesAt,
        ),
      _Kind.custom => PollDraft(
          options: [for (final c in _choices) c.text],
          multi: _multi,
          closesAt: _closesAt,
        ),
    });
  }

  Future<void> _pickClosing() async {
    final now = DateTime.now();
    final date = await pickDate(
      context: context,
      initialDate: _closesAt ?? now.add(const Duration(days: 2)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _closesAt == null
          ? const TimeOfDay(hour: 21, minute: 0)
          : TimeOfDay.fromDateTime(_closesAt!),
    );
    if (time == null || !mounted) return;
    _change(() => _closesAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: AppStrings.pollSection,
      icon: Icons.how_to_vote_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.pollAboutAnything,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (kind, label) in const [
                (_Kind.none, AppStrings.pollNone),
                (_Kind.rsvp, AppStrings.pollRsvp),
                (_Kind.custom, AppStrings.pollCustom),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _kind == kind,
                  onSelected: (_) => _change(() => _kind = kind),
                ),
            ],
          ),
          if (_kind == _Kind.rsvp) ...[
            const SizedBox(height: 8),
            Text(
              AppStrings.rsvpChoices.join(' • '),
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
          if (_kind == _Kind.custom) ..._choiceFields(),
          if (_kind != _Kind.none) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(AppStrings.pollMulti),
              subtitle: const Text(AppStrings.pollMultiHint),
              value: _multi,
              onChanged: (v) => _change(() => _multi = v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(AppStrings.pollCloses),
              subtitle: Text(
                _closesAt == null
                    ? AppStrings.pollNeverCloses
                    : AppDateUtils.formatDateTime(_closesAt!),
              ),
              onTap: _pickClosing,
              trailing: _closesAt == null
                  ? const Icon(Icons.event_rounded)
                  : IconButton(
                      tooltip: AppStrings.pollNeverCloses,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _change(() => _closesAt = null),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _choiceFields() => [
        for (var i = 0; i < _choices.length; i++)
          Padding(
            key: ObjectKey(_choices[i]),
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _choices[i],
              maxLength: 40,
              onChanged: (_) => _change(() {}),
              decoration: InputDecoration(
                labelText: AppStrings.pollChoice(i + 1),
                counterText: '',
                suffixIcon: _choices.length <= PollDraft.minOptions
                    ? null
                    : IconButton(
                        tooltip: AppStrings.pollRemoveChoice,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          final gone = _choices[i];
                          _change(() => _choices.removeAt(i));
                          // After the field that used it has gone.
                          WidgetsBinding.instance
                              .addPostFrameCallback((_) => gone.dispose());
                        },
                      ),
              ),
            ),
          ),
        if (_choices.length < PollDraft.maxOptions)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () =>
                  _change(() => _choices.add(TextEditingController())),
              icon: const Icon(Icons.add_rounded),
              label: const Text(AppStrings.pollAddChoice),
            ),
          ),
      ];
}
