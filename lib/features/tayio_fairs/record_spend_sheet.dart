import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/offline_http_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';
import '../children/child_profile_screen.dart';
import 'fair_screen.dart';

/// Records at [fair] in a sheet over the page: the child (skipped with [child]
/// or [childId]), the amount, done. Returns when it is closed.
///
/// [fromProfile]: opened on the child's own page, so «افتح صفحة …» is left out.
Future<void> showRecordSpend(
  BuildContext context,
  TayioFair fair, {
  FairChild? child,
  String? childId,
  bool fromProfile = false,
}) async {
  final openChild = await showModalBottomSheet<String>(
    context: context,
    // Over the bottom bar too, so nothing covers the confirm button.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => RecordSpendSheet(
      fair: fair,
      child: child,
      childId: childId,
      fromProfile: fromProfile,
    ),
  );
  if (openChild == null || !context.mounted) return;
  await Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => ChildProfileScreen(childId: openChild),
  ));
}

/// The amount can't pass what the child has («معاه»); the server checks too.
class RecordSpendSheet extends StatefulWidget {
  const RecordSpendSheet({
    super.key,
    required this.fair,
    this.child,
    this.childId,
    this.fromProfile = false,
  });

  final TayioFair fair;

  /// Known already (a row on the معرض's page): opens with nothing to load.
  final FairChild? child;

  /// Looked up in the معرض's list first.
  final String? childId;
  final bool fromProfile;

  @override
  State<RecordSpendSheet> createState() => _RecordSpendSheetState();
}

class _RecordSpendSheetState extends State<RecordSpendSheet> {
  static const _repo = TayioFairRepository();

  final _amount = TextEditingController();
  late FairChild? _child = widget.child;
  late String? _childId = widget.childId;
  String _query = '';
  bool _saving = false;
  String? _error;

  /// This recording's id, the same on every try until it is saved.
  String _spendId = OfflineHttpClient.newId();

  /// What was saved (0 for «حضر بس»); null until it is.
  int? _saved;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => int.tryParse(_amount.text) ?? 0;

  Future<List<FairChild>> _load() => _repo.fairChildren(widget.fair.id,
      classId: fairClassScope(context.read<SessionController>()));

  void _set(int n) => _amount.text = n == 0 ? '' : '$n';

  /// The error stays in the sheet: a message at the bottom of the page would
  /// be behind it.
  Future<void> _save(int amount, Future<void> Function() write) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await write();
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      context.read<SessionController>().markChanged();
      setState(() => _saved = amount);
    } catch (e) {
      if (mounted) setState(() => _error = AppFailure.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _choose(FairChild c) => setState(() {
        _child = c;
        _spendId = OfflineHttpClient.newId();
        _amount.clear();
        _error = null;
      });

  void _another() {
    _amount.clear();
    setState(() {
      _child = null;
      _childId = null;
      _saved = null;
      _query = '';
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final child = _child;
    final saved = _saved;
    final Widget body;
    if (child == null) {
      body = SizedBox(
        key: const ValueKey('pick'),
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: AsyncSection<List<FairChild>>(
          load: _load,
          enableRefresh: false,
          builder: (context, kids, _) {
            if (_childId == null) return _pick(kids);
            for (final k in kids) {
              if (k.childId == _childId) {
                return SingleChildScrollView(child: _amountStep(k));
              }
            }
            return _notHere();
          },
        ),
      );
    } else {
      body = SingleChildScrollView(
        key: ValueKey(saved == null ? 'amount' : 'done'),
        child: saved == null ? _amountStep(child) : _done(child, saved),
      );
    }
    return Padding(
      // Above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: body,
      ),
    );
  }

  // ------------------------------------------------------------------- pick

  Widget _pick(List<FairChild> kids) {
    final session = context.read<SessionController>();
    final q = _query.trim();
    final shown = [
      for (final k in kids)
        if (session.canRecordFair(k.classId) &&
            (q.isEmpty || k.childName.contains(q)))
          k,
    ];
    return Column(
      children: [
        const Text(AppStrings.fairPickChild,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: AppStrings.fairSearch,
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? const Center(
                  child: Text(AppStrings.noResults,
                      style: TextStyle(color: AppColors.muted)))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final k = shown[i];
                    return ListTile(
                      leading: _Initial(name: k.childName, size: 40),
                      title: Text(k.childName,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(k.className),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(AppStrings.fairAvailable(k.available),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.goldText)),
                          if (k.came)
                            const Text(AppStrings.fairAlreadyCame,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.success,
                                    fontWeight: FontWeight.w700)),
                        ],
                      ),
                      onTap: () => _choose(k),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Never another child's amount when the one asked for isn't on the list
  /// (stopped, or not this servant's).
  Widget _notHere() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined,
                  size: 48, color: AppColors.muted),
              const SizedBox(height: 12),
              const Text(AppStrings.fairChildNotHere,
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => setState(() => _childId = null),
                child: const Text(AppStrings.fairPickChild),
              ),
            ],
          ),
        ),
      );

  // ----------------------------------------------------------------- amount

  Widget _amountStep(FairChild c) {
    final value = _value;
    final left = c.available - value;
    final over = left < 0;
    final canConfirm = value > 0 && !over && !_saving;
    final accent = over ? AppColors.danger : AppColors.goldText;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Initial(name: c.childName, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.childName,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('${c.className} · ${widget.fair.name}',
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: over ? AppColors.dangerTint : AppColors.goldTint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(AppStrings.fairAmountLabel,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: over ? AppColors.danger : AppColors.navy)),
                const SizedBox(height: 8),
                TextField(
                  controller: _amount,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  textAlign: TextAlign.center,
                  textAlignVertical: TextAlignVertical.center,
                  style: TextStyle(
                      fontSize: 32,
                      height: 1.3,
                      fontWeight: FontWeight.w900,
                      color: over ? AppColors.danger : AppColors.navy),
                  decoration: InputDecoration(
                    hintText: AppStrings.fairAmountHint,
                    hintStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    // The same room on both sides keeps the number centred.
                    prefixIcon: Icon(Icons.edit_rounded, color: accent),
                    suffixIcon: const SizedBox(width: 48),
                    enabledBorder: _box(accent, 1.5),
                    disabledBorder: _box(accent, 1.5),
                    focusedBorder:
                        _box(over ? AppColors.danger : AppColors.navy, 2.5),
                  ),
                ),
                const SizedBox(height: 4),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                        end: c.available == 0
                            ? 0
                            : (left / c.available).clamp(0, 1).toDouble()),
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v,
                      minHeight: 8,
                      color: AppColors.gold,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(AppStrings.fairAvailable(c.available),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    // Nothing typed yet: it would only repeat «معاه».
                    if (value > 0)
                      Text(
                        over
                            ? AppStrings.fairOnlyHas(c.available)
                            : AppStrings.fairLeft(left),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: accent),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final n in const [5, 10, 20, 50]) ...[
                if (n != 5) const SizedBox(width: 8),
                _quick('+$n', () => _set(_value + n)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _quick(AppStrings.fairAll, () => _set(c.available)),
              const SizedBox(width: 8),
              _quick(AppStrings.fairClear, _amount.clear, quiet: true),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 20, color: AppColors.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.danger)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canConfirm
                ? () {
                    _child = c;
                    _save(
                        value,
                        () => _repo.recordSpend(
                            widget.fair.id, c.childId, value,
                            id: _spendId));
                  }
                : null,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(value == 0
                    ? AppStrings.fairConfirmEmpty
                    : AppStrings.fairConfirm(value)),
          ),
          if (!c.came) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _saving
                  ? null
                  : () {
                      _child = c;
                      _save(
                          0, () => _repo.markVisit(widget.fair.id, c.childId));
                    },
              icon: const Icon(Icons.how_to_reg_rounded, size: 20),
              label: const Text(AppStrings.fairJustCame),
            ),
          ],
        ],
      ),
    );
  }

  OutlineInputBorder _box(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _quick(String label, VoidCallback onTap, {bool quiet = false}) =>
      Expanded(
        child: Material(
          color: quiet ? AppColors.surface : AppColors.navyTint,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _saving
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap();
                  },
            child: Container(
              height: 46,
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: quiet ? AppColors.muted : AppColors.navy,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  // ------------------------------------------------------------------- done

  Widget _done(FairChild c, int spent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                    color: AppColors.successTint, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded,
                    size: 52, color: AppColors.success),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            spent > 0
                ? AppStrings.fairDoneSpent(c.childName, spent)
                : AppStrings.fairDoneCame(c.childName),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(AppStrings.fairDoneLeft(c.available - spent),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: AppColors.goldText)),
          const SizedBox(height: 4),
          const Text(AppStrings.fairRankKept,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 20),
          if (widget.fromProfile)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(AppStrings.fairDoneClose),
            )
          else ...[
            FilledButton.icon(
              onPressed: _another,
              icon: const Icon(Icons.person_search_rounded),
              label: const Text(AppStrings.fairAnotherChild),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(c.childId),
              child: Text(AppStrings.fairOpenChild(c.childName)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(AppStrings.fairDoneClose),
            ),
          ],
        ],
      ),
    );
  }
}

/// The child's first letter in a gold circle.
class _Initial extends StatelessWidget {
  const _Initial({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.goldTint,
          border: Border.all(color: AppColors.gold, width: 1.5),
        ),
        child: Text(
          letter.isEmpty ? '' : letter.characters.first,
          style: TextStyle(
            fontSize: size * 0.42,
            height: 1.2,
            fontWeight: FontWeight.w900,
            color: AppColors.goldText,
          ),
        ),
      ),
    );
  }
}
