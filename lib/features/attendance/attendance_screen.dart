import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/celebration.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/keep_awake.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/attendance.dart';
import '../../data/models/badges.dart';
import '../../data/models/child.dart';
import '../../data/models/event.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/badge_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/repositories/lesson_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../data/supabase/db.dart';
import '../../state/session_controller.dart';
import '../events/event_detail_screen.dart' show showChildPaymentSheet;
import '../badges/badge_earned_dialog.dart';
import '../children/child_form_screen.dart';
import '../children/child_profile_screen.dart';
import 'attendance_draft.dart';
import 'entry_booking.dart';

export 'entry_booking.dart' show EntryBooking, EntryBookingLook;
import 'attendance_header_widgets.dart';
import 'attendance_save_sheet.dart';
import 'attendance_swipe.dart';
import 'booking_event_sheet.dart';
import 'break_sheet.dart';
import '../../core/widgets/search_field.dart';

export 'attendance_header_widgets.dart';

/// Takes attendance for one class on one Saturday, or for every class at
/// once ("كل الفصول"): one list grouped by class, each class still saved to
/// its own session.
///
/// The three activities are the only thing this screen writes; the score shown
/// next to each child is recomputed by the database on save, so what is on
/// screen after a save is exactly what is stored.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    this.showAppBar = false,
    this.initialClassId,
    this.initialClassIds,
    this.initialDate,
  });

  final bool showAppBar;
  final String? initialClassId;

  /// Several classes at once (empty: «كل الفصول»), as سجل الحضور had them.
  /// Wins over [initialClassId].
  final Set<String>? initialClassIds;
  final DateTime? initialDate;

  /// True while the attendance TAB (the one without its own app bar) holds
  /// marks that are not saved yet, so the bottom bar can flag it from the
  /// other tabs, where those children still read as absent.
  static final ValueNotifier<bool> unsavedInTab = ValueNotifier(false);

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with SingleTickerProviderStateMixin {
  static const _repository = AttendanceRepository();

  late List<ClassOverview> _classes;
  AttendanceYear? _year;
  bool _isAdmin = false;
  late final SessionController _session;

  /// The classes chosen; empty is "كل الفصول".
  Set<String> _classIds = <String>{};
  DateTime? _date;

  /// One session per Saturday, for the date arrows and the picker. With all
  /// classes it holds one session of each date that any class has.
  List<AttendanceSession> _sessions = const <AttendanceSession>[];

  /// The sheet of each class shown: one, or one per class for "كل الفصول".
  List<AttendanceSheet> _sheets = const <AttendanceSheet>[];

  /// Every child on screen, class after class, and the sheet each belongs to.
  List<AttendanceEntry> _entries = <AttendanceEntry>[];
  List<AttendanceSheet> _entrySheet = <AttendanceSheet>[];
  List<AttendanceEntry> _original = <AttendanceEntry>[];

  bool _loading = true;
  bool _saving = false;
  String? _error;

  // ── live updates ──────────────────────────────────────────────────────────
  RealtimeChannel? _channel;

  /// The Saturdays the open channel listens to.
  Set<String> _watching = const <String>{};

  /// Who saved, by id, for the line that says who changed a mark.
  Map<String, String> _servantNames = const <String, String>{};

  /// Children whose line was just changed by somebody else (highlighted for a
  /// moment).
  final Set<String> _flashed = <String>{};
  Timer? _flashTimer;

  // ── finding a child ─────────────────────────────────────────────────────
  final _search = TextEditingController();
  String _query = '';

  /// «الكل / حضور / غياب / لسه»; kept across classes and Saturdays.
  AttendancePresence _presence = AttendancePresence.all;

  /// Fades the listed children in when the filter changes.
  late final AnimationController _filterFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );

  /// One line per child instead of a card (remembered on this phone).
  bool _compact = false;

  /// The tip about swiping a name: once per phone, after the third مدارس
  /// الأحد ticked by hand (taken as shown until the phone says otherwise).
  bool _swipeTipShown = true;
  int _sundayTaps = 0;

  /// Inside the sheet's own messenger, so its messages sit above the bottom
  /// bar: the app's one would lay them over it (this tab is nested in the
  /// shell's page).
  final _messageKey = GlobalKey();
  BuildContext get _messages => _messageKey.currentContext ?? context;

  /// The header's search box, opened from its icon.
  bool _searchOpen = false;

  // ── the bar that stays on top once the header scrolls away ──────────────
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  bool _sticky = false;

  /// The pinned bar's search. While it is being typed in, the bar stays even
  /// if the shorter list scrolls back above the header.
  final _stickySearchFocus = FocusNode();

  /// The pinned bar's search box, opened from its icon.
  bool _stickySearchOpen = false;

  // ── unsaved marks kept on the phone ─────────────────────────────────────
  static final _drafts = AttendanceDraft.instance;
  Timer? _draftTimer;

  /// Saturdays with no lesson (by yyyy-MM-dd): a holiday or a نشاط ترفيهي.
  Map<String, LessonBreak> _breaks = const <String, LessonBreak>{};

  LessonBreak? get _break =>
      _date == null ? null : _breaks[AppDateUtils.toIsoDate(_date!)];

  /// The day is out of the children's numbers and takes no attendance: a
  /// holiday, or a نشاط ترفيهي whose attendance is not taken.
  bool get _isBreakDay =>
      (_break?.excludesChildren ?? false) ||
      _sheets.any((s) => s.session.isBreak);

  Future<void> _loadBreaks() async {
    try {
      final b = await const LessonRepository().breaks();
      if (mounted) setState(() => _breaks = b);
    } catch (_) {
      // Without them there is just no "no lesson" warning.
    }
  }

  /// The admin: this Saturday is a holiday, a نشاط ترفيهي, or a normal day.
  Future<void> _setBreak() async {
    final date = _date;
    if (date == null) return;
    final picked = await showBreakSheet(
      context,
      date: date,
      current: _break,
      hasRecords: _entries.any((e) => e.isRecorded),
    );
    if (picked == null || !mounted) return;
    // The sheet is read again afterwards: ask before unsaved marks go.
    if (!await _confirmDiscard() || !mounted) return;
    const repo = LessonRepository();
    final ok = await Ui.runGuarded(
      _messages,
      () => picked.kind == null
          ? repo.clearBreak(date)
          : repo.setBreak(
              date,
              shift: picked.shift,
              kind: picked.kind,
              attendanceTaken: picked.attendanceTaken,
              reason: picked.reason,
              reasonDetail: picked.reasonDetail,
            ),
      successMessage: AppStrings.saved,
    );
    if (ok) {
      await _loadBreaks();
      await _load(quiet: true);
    }
  }

  // ── booking for the next نشاط ترفيهي ───────────────────────────────────
  static const _events = EventRepository();

  /// Events from today on, the nearest first, and the one being booked.
  List<Event> _upcoming = const <Event>[];
  Event? _bookingEvent;

  /// The event the servant chose from the list; until they do, the nearest
  /// one is booked.
  String? _pickedEventId;

  /// Each child's booking line for [_bookingEvent] (childId -> balance).
  Map<String, ChildEventBalance> _booking = const <String, ChildEventBalance>{};

  Future<void> _loadUpcoming() async {
    try {
      final list = await _events.upcomingEvents();
      if (!mounted) return;
      setState(() => _upcoming = list);
      if (!_syncBooking() && _bookingEvent != null) unawaited(_loadBooking());
    } catch (_) {
      // Without them there is just no booking button.
    }
  }

  /// Whether this screen is in front, and the last change it knows about.
  bool _inFront = true;
  int _seenVersion = 0;

  /// The tab stays alive while hidden, so a trip added, changed or deleted
  /// meanwhile is read when it comes back, and on the refresh button.
  void _refreshUpcoming() {
    if (!_inFront || _session.dataVersion == _seenVersion) return;
    _seenVersion = _session.dataVersion;
    unawaited(_loadUpcoming());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inFront = TickerMode.valuesOf(context).enabled;
    if (inFront == _inFront) return;
    _inFront = inFront;
    if (!inFront) return;
    _seenVersion = _session.dataVersion;
    unawaited(_loadUpcoming());
  }

  /// The upcoming events that are not already past on the Saturday on
  /// screen: a trip on 28 Nov cannot be booked from the 12 Dec list.
  List<Event> get _bookable {
    final today = AppDateUtils.dateOnly(DateTime.now());
    var from = _date == null ? today : AppDateUtils.dateOnly(_date!);
    if (from.isBefore(today)) from = today;
    return [
      for (final e in _upcoming)
        if (!AppDateUtils.dateOnly(e.eventDate).isBefore(from)) e,
    ];
  }

  /// The event being booked: the one picked while it is still [_bookable],
  /// else the nearest (none: the booking bar and buttons go away).
  /// Returns true when the event changed and its lines are being loaded.
  bool _syncBooking() {
    final list = _bookable;
    final picked = list.where((e) => e.id == _pickedEventId);
    final next =
        picked.isNotEmpty ? picked.first : (list.isEmpty ? null : list.first);
    if (next?.id == _bookingEvent?.id) {
      // The same event, perhaps renamed or moved.
      if (next != _bookingEvent) setState(() => _bookingEvent = next);
      return false;
    }
    setState(() {
      _bookingEvent = next;
      _booking = const <String, ChildEventBalance>{};
    });
    if (next == null) return false;
    unawaited(_loadBooking());
    return true;
  }

  Future<void> _loadBooking() async {
    final event = _bookingEvent;
    if (event == null) return;
    try {
      final lines = await _events.balances(event.id);
      if (!mounted || _bookingEvent?.id != event.id) return;
      setState(() => _booking = {for (final b in lines) b.childId: b});
    } catch (_) {
      // Keeps what was shown.
    }
  }

  Future<void> _pickBookingEvent() async {
    final picked = await showModalBottomSheet<Event>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                AppStrings.pickEvent,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            for (final e in _bookable)
              ListTile(
                selected: e.id == _bookingEvent?.id,
                leading: const Icon(Icons.celebration_rounded, size: 20),
                title: Text(e.title),
                subtitle: Text(AppDateUtils.formatDayDate(e.eventDate)),
                onTap: () => Navigator.pop(context, e),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _pickedEventId = picked.id;
    if (picked.id == _bookingEvent?.id) return;
    setState(() {
      _bookingEvent = picked;
      _booking = const <String, ChildEventBalance>{};
    });
    await _loadBooking();
  }

  /// Where this child stands for the event being booked; null hides the
  /// button (no upcoming event, or the line is not known).
  EntryBooking? _bookingOf(AttendanceEntry entry) {
    if (_bookingEvent == null) return null;
    if (!_session.canHandleEvents(entry.child.classId)) return null;
    final line = _booking[entry.child.id];
    if (line == null) return null;
    if (line.isPaid) {
      return line.remaining > 0 ? EntryBooking.partPaid : EntryBooking.paid;
    }
    return line.reserved ? EntryBooking.reserved : EntryBooking.none;
  }

  /// What «حجز» names: the event's type, or nothing when it asks which of
  /// several events.
  EventKind? get _bookingKind =>
      _bookable.length > 1 ? null : _bookingEvent?.kind;

  /// A second tap must not open the window twice.
  bool _bookingOpen = false;

  /// The payment window. Not booked yet: book without paying or pay some,
  /// and it closes back to the list. Booked or paid: pay more or cancel.
  /// With several events coming, it asks which one first; the event shown on
  /// the screen stays the same.
  /// It is not an attendance mark, so it ignores the lock and the unsaved
  /// marks.
  Future<void> _toggleBooking(AttendanceEntry entry) async {
    final child = entry.child;
    var event = _bookingEvent;
    var line = _booking[child.id];
    if (event == null || line == null || _bookingOpen) return;
    _bookingOpen = true;
    try {
      final events = _bookable;
      if (events.length > 1) {
        final picked = await showBookingEventSheet(
          context,
          childId: child.id,
          childName: child.fullName,
          events: events,
        );
        if (picked == null || !mounted) return;
        event = picked.event;
        line = picked.line;
      }
      await showChildPaymentSheet(
        context,
        event: event,
        balance: line,
        closeOnBook: !line.isBooked,
        messages: _messages,
        onChanged: _loadBooking,
      );
    } finally {
      _bookingOpen = false;
    }
  }

  /// "حجز رحلة • 21 ديسمبر" and how many of the children shown are booked.
  Widget _bookingBar() {
    final event = _bookingEvent!;
    // Only the children whose bookings this person sees.
    final seen = [
      for (final e in _entries)
        if (_session.canHandleEvents(e.child.classId)) e,
    ];
    final booked =
        seen.where((e) => _booking[e.child.id]?.isBooked ?? false).length;
    final canPick = _bookable.length > 1;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 10, 4),
      decoration: BoxDecoration(
        color: AppColors.sky.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.celebration_rounded, size: 18, color: AppColors.sky),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: canPick ? _pickBookingEvent : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${AppStrings.bookingFor(event.title)} • '
                        '${event.eventDate.day} '
                        '${AppDateUtils.monthName(event.eventDate.month)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (canPick)
                      const Icon(Icons.arrow_drop_down_rounded,
                          color: AppColors.muted),
                  ],
                ),
              ),
            ),
          ),
          Text(
            AppStrings.bookedOf(booked, seen.length),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.skyText,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final session = context.read<SessionController>();
    _session = session;
    _classes = session.visibleClasses;
    _year = session.currentYear;
    _isAdmin = session.isAdmin;
    // An admin opens on "كل الفصول" (empty); a servant on their own class.
    _classIds = widget.initialClassIds != null
        ? {...widget.initialClassIds!}
        : widget.initialClassId != null
            ? {widget.initialClassId!}
            : _defaultClassIds();
    _date = widget.initialDate;
    _load();
    _scroll.addListener(_onScroll);
    // The pinned bar stays while its search is focused (see _showSticky).
    _stickySearchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _drafts.compact().then((on) {
      if (mounted && on) setState(() => _compact = true);
    });
    _drafts.swipeTipShown().then((shown) => _swipeTipShown = shown);
    _loadBreaks();
    _loadUpcoming();
    _seenVersion = _session.dataVersion;
    _session.addListener(_refreshUpcoming);
    _session.addListener(_followSession);
  }

  /// An admin's «كل الفصول» (empty); a servant's own class.
  Set<String> _defaultClassIds() {
    if (_classes.isEmpty || (_isAdmin && _classes.length > 1)) {
      return <String>{};
    }
    final own = _session.myClasses.firstOrNull ?? _classes.first;
    return {own.classId};
  }

  /// The tab outlives a closed year and a new, renamed or taken away class:
  /// it follows them. Unsaved marks are kept on the phone first, and put back
  /// for the Saturdays still on screen.
  Future<void> _followSession() async {
    final year = _session.currentYear;
    // No year: signing out or not loaded. While saving: looked at after it.
    if (year == null || _saving || !mounted) return;
    final classes = _session.visibleClasses;
    String key(ClassOverview c) => '${c.classId} ${c.className}';
    if (year.id == _year?.id &&
        listEquals(classes.map(key).toList(), _classes.map(key).toList())) {
      return;
    }
    final chosen = _classIds.isNotEmpty;
    _year = year;
    _classes = classes;
    _classIds = {
      for (final c in classes)
        if (_classIds.contains(c.classId)) c.classId,
    };
    if (chosen && _classIds.isEmpty) _classIds = _defaultClassIds();
    if (_hasChanges) {
      _draftTimer?.cancel();
      await _writeDrafts();
      if (!mounted) return;
    }
    unawaited(_loadBreaks());
    await _load();
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    // Whatever was marked in the last moment is kept too.
    _session.removeListener(_refreshUpcoming);
    _session.removeListener(_followSession);
    if (_draftTimer?.isActive ?? false) unawaited(_writeDrafts());
    _draftTimer?.cancel();
    _filterFade.dispose();
    _search.dispose();
    _stickySearchFocus.dispose();
    _scroll.dispose();
    final channel = _channel;
    if (channel != null) Db.client.removeChannel(channel);
    if (_isTab) AttendanceScreen.unsavedInTab.value = false;
    super.dispose();
  }

  /// The instance in the bottom bar; the pushed ones have their own app bar.
  bool get _isTab => !widget.showAppBar;

  /// Tells the bottom bar whether this tab holds unsaved marks. Called from
  /// build, so the change is applied after the frame (listeners rebuild).
  void _publishUnsaved(bool unsaved) {
    if (!_isTab || AttendanceScreen.unsavedInTab.value == unsaved) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AttendanceScreen.unsavedInTab.value = unsaved;
    });
  }

  // ── live updates ──────────────────────────────────────────────────────────

  /// Listens to the Saturdays on screen, so a co-servant's save shows up here
  /// at once. Resubscribes only when the Saturdays on screen change.
  void _watch() {
    final ids = {for (final sheet in _sheets) sheet.session.id};
    if (setEquals(ids, _watching) && _channel != null) return;
    final old = _channel;
    if (old != null) Db.client.removeChannel(old);
    _channel = null;
    _watching = ids;
    if (ids.isEmpty) return;

    var seenFirst = false;
    _channel = Db.client
        .channel('attendance-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'attendance_records',
          filter: PostgresChangeFilter(
            type: ids.length == 1
                ? PostgresChangeFilterType.eq
                : PostgresChangeFilterType.inFilter,
            column: 'session_id',
            value: ids.length == 1 ? ids.first : ids.toList(),
          ),
          callback: _onRemote,
        )
        .subscribe((status, [error]) {
      if (status != RealtimeSubscribeStatus.subscribed) return;
      // Connected again after a drop: whatever was saved meanwhile is fetched.
      if (seenFirst) unawaited(_catchUp());
      seenFirst = true;
    });
    // The names are the same for every Saturday: read them once.
    if (_servantNames.isEmpty) unawaited(_loadServantNames());
  }

  Future<void> _loadServantNames() async {
    try {
      final people = await const ServantRepository().servants();
      if (!mounted) return;
      _servantNames = {for (final p in people) p.id: p.fullName};
    } catch (_) {
      // Without names the line just does not say who.
    }
  }

  void _onRemote(PostgresChangePayload payload) {
    if (!mounted || payload.eventType == PostgresChangeEvent.delete) return;
    final r = payload.newRecord;
    final by = r['updated_by'] as String?;
    _mergeRemote(
      sessionId: '${r['session_id']}',
      childId: '${r['child_id']}',
      sundaySchool: r['sunday_school'] == true,
      vespers: r['vespers'] == true,
      mass: r['mass'] == true,
      confession: r['confession'] == true,
      updatedAt: DateTime.tryParse('${r['updated_at']}')?.toLocal(),
      updatedByName: by == null ? null : _servantNames[by],
      mine: by != null && by == Db.userId,
    );
  }

  /// Pull to refresh. With nothing unsaved: a full reload in place (new
  /// children, bookings, the scores). With marks not saved yet: only the
  /// co-servants' saved marks are merged in, so nothing taken here is lost.
  Future<void> _refresh() async {
    HapticFeedback.selectionClick();
    if (_hasChanges) {
      await _catchUp();
    } else {
      await _load(quiet: true);
    }
  }

  /// Fetches what the Saturdays on screen hold now and merges it, after the
  /// live connection was lost for a while.
  Future<void> _catchUp() async {
    try {
      for (final sheet in List.of(_sheets)) {
        final records = await _repository.recordsForSession(sheet.session.id);
        if (!mounted) return;
        for (final r in records) {
          _mergeRemote(
            sessionId: sheet.session.id,
            childId: r.childId,
            sundaySchool: r.sundaySchool,
            vespers: r.vespers,
            mass: r.mass,
            confession: r.confession,
            updatedAt: r.updatedAt,
            updatedByName: r.updatedByName,
            mine: false,
          );
        }
      }
    } catch (_) {
      // Still offline or refused: the next reconnect tries again.
    }
  }

  void _mergeRemote({
    required String sessionId,
    required String childId,
    required bool sundaySchool,
    required bool vespers,
    required bool mass,
    required bool confession,
    required DateTime? updatedAt,
    required String? updatedByName,
    required bool mine,
  }) {
    final i = [
      for (var k = 0; k < _entries.length; k++)
        if (_entrySheet[k].session.id == sessionId &&
            _entries[k].child.id == childId)
          k,
    ];
    if (i.isEmpty || i.first >= _original.length) return;
    final at = i.first;
    final changed = _entries[at].mergeRemote(
      _original[at],
      sundaySchool: sundaySchool,
      vespers: vespers,
      mass: mass,
      confession: confession,
      updatedAt: updatedAt,
      updatedByName: updatedByName,
    );
    if (!changed) return;
    setState(() {
      if (!mine) _flashed.add(childId);
    });
    if (mine) return;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(_flashed.clear);
    });
  }

  bool get _hasChanges {
    if (_entries.length != _original.length) return false;
    for (var i = 0; i < _entries.length; i++) {
      if (!_entries[i].sameMarksAs(_original[i])) return true;
    }
    return false;
  }

  AttendanceSheet? get _sheet => _sheets.isEmpty ? null : _sheets.first;

  /// The classes on screen, in the order of the class list.
  List<String> get _shownClassIds => [
        for (final c in _classes)
          if (_classIds.isEmpty || _classIds.contains(c.classId)) c.classId,
      ];

  /// More than one class on screen ("كل الفصول" or several ticked).
  bool get _allClasses => _shownClassIds.length > 1;

  bool get _isLocked => !_allClasses && (_sheet?.session.isLocked ?? false);

  /// A class this person may only look at.
  bool _viewOnly(AttendanceSheet sheet) =>
      !_session.canTakeAttendance(sheet.session.classId);

  /// A Saturday with no lesson is shown but never taken (the database
  /// refuses it too); a locked one only by the admin.
  bool _canEditSheet(AttendanceSheet sheet) =>
      !_viewOnly(sheet) &&
      !sheet.session.isBreak &&
      (!sheet.session.isLocked || _isAdmin);
  bool get _canEdit => _sheets.any(_canEditSheet);

  /// Counts the loads, so only the latest one is shown.
  int _loadSeq = 0;

  /// [quiet] keeps the roster on screen while it reloads (after a save or a
  /// lock), so the servant stays where they were instead of being sent back
  /// to the top behind a loading placeholder.
  Future<void> _load({bool quiet = false}) async {
    // A slower, older load must not replace what a newer one shows.
    final seq = ++_loadSeq;
    final year = _year;
    final classIds = _shownClassIds;
    if (classIds.isEmpty || year == null) {
      setState(() => _loading = false);
      return;
    }

    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });

    try {
      // One query for every chosen class's Saturdays, split per class here.
      final all = await _repository.sessionsForClasses(
        classIds: classIds,
        yearId: year.id,
      );
      final perClass = [
        for (final id in classIds)
          [
            for (final s in all)
              if (s.classId == id) s,
          ],
      ];

      // One session per date for the arrows and the picker, oldest first.
      final byDate = <String, AttendanceSession>{};
      for (final list in perClass) {
        for (final s in list) {
          byDate.putIfAbsent(AppDateUtils.toIsoDate(s.sessionDate), () => s);
        }
      }
      final sessions = byDate.values.toList()
        ..sort((a, b) => a.sessionDate.compareTo(b.sessionDate));

      final target = _resolveDate(sessions);
      // That Saturday's session in each class (in the order of the classes).
      final onDate = <AttendanceSession>[
        if (target != null)
          for (final list in perClass)
            for (final s in list)
              if (AppDateUtils.isSameDay(s.sessionDate, target)) s,
      ];
      // Every class's roster and records in two queries, not two per class.
      final sheets = await _repository.sheets(sessions: onDate, year: year);

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _sessions = sessions;
        _date = target;
        _sheets = sheets;
        _entries = [for (final sh in sheets) ...sh.entries];
        _entrySheet = [
          for (final sh in sheets)
            for (final _ in sh.entries) sh,
        ];
        _original = _entries.map((entry) => entry.clone()).toList();
        _loading = false;
      });
      _watch();
      // A changed event already loads its lines; otherwise refresh them.
      if (!_syncBooking() && _bookingEvent != null) unawaited(_loadBooking());
      if (!quiet) unawaited(_restoreDrafts());
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      // A quiet reload follows a save that already succeeded: keep the
      // roster and just say the refresh failed.
      if (quiet) {
        Ui.error(_messages, e);
        return;
      }
      setState(() {
        _error = AppFailure.from(e).message;
        _loading = false;
      });
    }
  }

  /// Keeps the chosen date when it still exists, otherwise defaults to this
  /// week's Saturday, then falls back to the most recent past Saturday.
  DateTime? _resolveDate(List<AttendanceSession> sessions) {
    if (sessions.isEmpty) return null;

    final chosen = _date;
    if (chosen != null &&
        sessions.any((s) => AppDateUtils.isSameDay(s.sessionDate, chosen))) {
      return chosen;
    }

    // Prefer this week's Saturday when a session exists for it.
    final thisSaturday = AppDateUtils.lastSaturday(DateTime.now());
    if (sessions
        .any((s) => AppDateUtils.isSameDay(s.sessionDate, thisSaturday))) {
      return thisSaturday;
    }

    final today = AppDateUtils.dateOnly(DateTime.now());
    final past = sessions
        .where((s) => !s.sessionDate.isAfter(today))
        .map((s) => s.sessionDate)
        .toList();
    return past.isNotEmpty ? past.last : sessions.first.sessionDate;
  }

  /// [classIds] empty is "كل الفصول".
  Future<void> _switchClass(Set<String> classIds) async {
    if (!await _confirmDiscard() || !mounted) return;
    setState(() {
      _classIds = classIds;
      // The new classes have their own sessions; keep the date if it exists.
    });
    await _load();
  }

  Future<void> _goToDate(DateTime date) async {
    if (_date != null && AppDateUtils.isSameDay(date, _date!)) return;
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _date = date);
    await _load();
  }

  Future<void> _step(int offset) async {
    if (_date == null || _sessions.isEmpty) return;
    final index = _sessions.indexWhere(
      (s) => AppDateUtils.isSameDay(s.sessionDate, _date!),
    );
    final next = index + offset;
    if (next < 0 || next >= _sessions.length) return;
    await _goToDate(_sessions[next].sessionDate);
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final yes = await Ui.confirm(
      context,
      title: AppStrings.unsavedChanges,
      message: AppStrings.unsavedChangesBody,
      confirmLabel: AppStrings.discard,
      destructive: true,
    );
    if (yes) _clearDrafts();
    return yes;
  }

  // ── unsaved marks ──────────────────────────────────────────────────────

  /// Each session on screen with the indexes of its children.
  Map<AttendanceSheet, List<int>> _indexesBySheet() {
    final out = <AttendanceSheet, List<int>>{};
    for (var i = 0; i < _entries.length; i++) {
      (out[_entrySheet[i]] ??= []).add(i);
    }
    return out;
  }

  /// Keeps the marks a moment after the last tap (not on every tap).
  void _queueDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _writeDrafts);
  }

  Future<void> _writeDrafts() async {
    if (_entries.length != _original.length) return;
    for (final e in _indexesBySheet().entries) {
      await _drafts.write(
        e.key.session.id,
        AttendanceDraft.changes(
          [for (final i in e.value) _entries[i]],
          [for (final i in e.value) _original[i]],
        ),
      );
    }
  }

  void _clearDrafts() {
    _draftTimer?.cancel();
    for (final sheet in _sheets) {
      unawaited(_drafts.clear(sheet.session.id));
    }
  }

  /// Puts back marks taken here before the app closed, unless a co-servant
  /// changed that child since; says so, with a way to drop them.
  Future<void> _restoreDrafts() async {
    final loaded = _sheets;
    var restored = 0;
    for (final e in _indexesBySheet().entries) {
      final draft = await _drafts.read(e.key.session.id);
      if (!mounted || !identical(_sheets, loaded)) return;
      if (draft.isEmpty) continue;
      restored += AttendanceDraft.restore(
        draft,
        [for (final i in e.value) _entries[i]],
        [for (final i in e.value) _original[i]],
        canEdit: (_) => _canEditSheet(e.key),
      );
    }
    if (restored == 0 || !mounted) return;
    setState(() {});
    ScaffoldMessenger.of(_messages).showSnackBar(
      SnackBar(
        content: Text(AppStrings.draftRestored(restored)),
        duration: const Duration(seconds: 8),
        // A snack bar with an action stays until tapped by default (Flutter
        // 3.29+). It goes after 8 s; the marks stay, flagged on the tab.
        persist: false,
        action: SnackBarAction(
          label: AppStrings.ignoreDraft,
          onPressed: _dropDraft,
        ),
      ),
    );
  }

  /// "تجاهل": back to the saved marks, and the draft is gone.
  void _dropDraft() {
    if (!mounted || _waitForSave()) return;
    setState(() {
      for (var i = 0; i < _entries.length && i < _original.length; i++) {
        final from = _original[i];
        _entries[i]
          ..sundaySchool = from.sundaySchool
          ..vespers = from.vespers
          ..mass = from.mass
          ..confession = from.confession;
      }
    });
    _clearDrafts();
  }

  // ── finding a child, compact rows, the bar on top ───────────────────────

  bool _visible(int i) {
    final e = _entries[i];
    if (!_matches(i, _presence)) return false;
    return _query.trim().isEmpty || e.child.matches(_query);
  }

  /// The marks on screen or the saved ones: a line just ticked (or unticked)
  /// stays where it is until the save, so the other activities can still be
  /// marked on it.
  bool _matches(int i, AttendancePresence presence) {
    final entry = _entries[i];
    final now = entry.isPresent;
    final saved = _original[i].isPresent;
    return switch (presence) {
      AttendancePresence.all => true,
      AttendancePresence.attended => now || saved,
      AttendancePresence.absent => entry.isRecorded && (!now || !saved),
      AttendancePresence.unmarked => !entry.isRecorded,
    };
  }

  void _choosePresence(AttendancePresence presence) {
    if (presence == _presence) return;
    setState(() => _presence = presence);
    if (!reduceMotion(context)) _filterFade.forward(from: 0);
  }

  void _clearFinder() => setState(() {
        _search.clear();
        _query = '';
        _searchOpen = false;
        _stickySearchOpen = false;
        _presence = AttendancePresence.all;
      });

  void _toggleCompact() {
    setState(() => _compact = !_compact);
    unawaited(_drafts.setCompact(_compact));
  }

  void _onScroll() {
    final box = _headerKey.currentContext?.findRenderObject() as RenderBox?;
    final height = (box != null && box.hasSize) ? box.size.height : 320.0;
    final show = _scroll.hasClients && _scroll.offset > height;
    if (show != _sticky) {
      setState(() {
        _sticky = show;
        if (!show && _query.isEmpty && !_stickySearchFocus.hasFocus) {
          _stickySearchOpen = false;
        }
      });
    }
  }

  /// A save is on its way: what it writes is settled and the sheet is read
  /// again after it, so a mark made now would be lost. Says so.
  bool _waitForSave() {
    if (_saving) Ui.info(_messages, AppStrings.waitForSave);
    return _saving;
  }

  void _toggle(AttendanceEntry entry, AttendanceActivity activity) {
    final i = _entries.indexOf(entry);
    if (i < 0 || !_canEditSheet(_entrySheet[i]) || _waitForSave()) return;
    HapticFeedback.selectionClick();
    setState(() {
      switch (activity) {
        case AttendanceActivity.sundaySchool:
          entry.sundaySchool = !entry.sundaySchool;
        case AttendanceActivity.vespers:
          entry.vespers = !entry.vespers;
        case AttendanceActivity.mass:
          entry.mass = !entry.mass;
        case AttendanceActivity.confession:
          entry.confession = !entry.confession;
      }
    });
    _queueDraft();
    if (activity == AttendanceActivity.sundaySchool && entry.sundaySchool) {
      _maybeSwipeTip();
    }
  }

  /// After a few taps on مدارس الأحد: there is a faster way. Once per phone.
  void _maybeSwipeTip() {
    if (_swipeTipShown || ++_sundayTaps < 3) return;
    _swipeTipShown = true;
    unawaited(_drafts.setSwipeTipShown());
    ScaffoldMessenger.of(_messages).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.swipe_left_rounded, color: Colors.white),
            SizedBox(width: 10),
            Expanded(child: Text(AppStrings.swipeTip)),
          ],
        ),
        duration: Duration(seconds: 8),
      ),
    );
  }

  /// The swipe: came to مدارس الأحد, or that mark taken off. Kept as a draft
  /// like any tap; nothing is saved yet.
  void _setSunday(AttendanceEntry entry, bool came) {
    final i = _entries.indexOf(entry);
    if (i < 0 || !_canEditSheet(_entrySheet[i])) return;
    if (entry.sundaySchool == came || _waitForSave()) return;
    setState(() => entry.sundaySchool = came);
    _queueDraft();
  }

  /// The child's profile from a long press on their line.
  Future<void> _openProfile(AttendanceEntry entry) async {
    Haptics.tap();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChildProfileScreen(childId: entry.child.id),
      ),
    );
  }

  /// Every child shown (all of them unless a search narrows the list) present
  /// or cleared in [only] one activity, or in all four when null. A locked class stays as it is (unless the admin).
  void _markAll(bool present, {AttendanceActivity? only}) {
    if (!_canEdit || _waitForSave()) return;
    HapticFeedback.mediumImpact();
    final before = AttendanceDraft.snapshot(_entries);
    setState(() {
      markAllEntries(
        _entries,
        present: present,
        only: only,
        canEdit: (i) => _canEditSheet(_entrySheet[i]) && _visible(i),
      );
    });
    _queueDraft();
    // A slip on the big button is one tap away from being undone.
    final messenger = ScaffoldMessenger.of(_messages);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(present
            ? AppStrings.markedAllPresent
            : AppStrings.markedAllCleared),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: AppStrings.undo,
          onPressed: () {
            if (!mounted || before.length != _entries.length) return;
            if (_waitForSave()) return;
            setState(() => AttendanceDraft.restoreSnapshot(_entries, before));
            _queueDraft();
          },
        ),
      ),
    );
  }

  /// «علّم الكل حضور»: which activity, or all of them.
  Future<void> _pickMarkAll() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                AppStrings.markAllWhich,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.done_all, color: AppColors.success),
              title: const Text(AppStrings.allActivities),
              onTap: () => Navigator.of(sheet).pop(-1),
            ),
            for (final a in AttendanceActivity.values)
              ListTile(
                leading: Icon(a.icon, color: AppColors.navy),
                title: Text(a.label),
                onTap: () => Navigator.of(sheet).pop(a.index),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _markAll(
      true,
      only: picked < 0 ? null : AttendanceActivity.values[picked],
    );
  }

  // ── a child who is not on the list yet ─────────────────────────────────

  /// The sheets a new child may join: a class whose children this person
  /// adds (never the general servant), not locked, on a day that takes
  /// attendance.
  List<AttendanceSheet> get _sheetsForNewChild {
    if (_isBreakDay) return const <AttendanceSheet>[];
    return [
      for (final s in _sheets)
        if (!s.session.isLocked && _session.canEditChildren(s.session.classId))
          s,
    ];
  }

  /// «مخدوم جديد»: the short child form, then the child is on this sheet,
  /// ticked مدارس الأحد and not saved yet. The sheet is not read again, so
  /// the other unsaved marks stay.
  Future<void> _addChild() async {
    final open = _sheetsForNewChild;
    if (open.isEmpty || _waitForSave()) return;
    final classIds = {for (final s in open) s.session.classId};
    final child = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => ChildFormScreen(
          quickAdd: QuickAdd(
            classes: {
              for (final c in _classes)
                if (classIds.contains(c.classId)) c.classId: c.className,
            },
            onSheet: [
              for (var i = 0; i < _entries.length; i++)
                if (classIds.contains(_entrySheet[i].session.classId))
                  _entries[i].child,
            ],
          ),
        ),
      ),
    );
    if (child is! Child || !mounted) return;
    _showNewChild(child);
  }

  void _showNewChild(Child child) {
    final year = _year;
    var at = _entries.indexWhere((e) => e.child.id == child.id);
    if (at < 0) {
      final s = _sheets.indexWhere((sh) => sh.session.classId == child.classId);
      if (s < 0 || year == null) return;
      final sheet = _sheets[s];
      final entry =
          AttendanceEntry.from(child: child, record: null, year: year);
      // Where the alphabet puts the name within its class.
      var within = sheet.entries.indexWhere(
        (e) => ArabicSort.compare(e.child.fullName, child.fullName) > 0,
      );
      if (within < 0) within = sheet.entries.length;
      at = within +
          _sheets.take(s).fold<int>(0, (n, sh) => n + sh.entries.length);
      sheet.entries.insert(within, entry);
      _entries.insert(at, entry);
      _entrySheet.insert(at, sheet);
      _original.insert(at, entry.clone());
    }
    if (!_canEditSheet(_entrySheet[at])) return;
    setState(() {
      _entries[at].sundaySchool = true;
      // A search that hides the child would look like nothing happened.
      _search.clear();
      _query = '';
    });
    _queueDraft();
    Ui.info(_messages, AppStrings.quickAdded(child.fullName));
  }

  /// The class a session belongs to, for naming it in an error.
  String _classNameOfSession(String sessionId) {
    for (final sheet in _sheets) {
      if (sheet.session.id != sessionId) continue;
      for (final c in _classes) {
        if (c.classId == sheet.session.classId) return c.className;
      }
    }
    return '';
  }

  /// What the next save writes: only the classes where a mark changed here.
  /// One tick on «كل الفصول» must not store the other classes as absent.
  List<AttendanceSheet> get _toSave => [
        for (final sheet in sheetsToSave(_entrySheet, _entries, _original))
          if (_canEditSheet(sheet)) sheet,
      ];

  List<AttendanceEntry> _entriesOf(List<AttendanceSheet> sheets) => [
        for (var i = 0; i < _entries.length; i++)
          if (sheets.contains(_entrySheet[i])) _entries[i],
      ];

  /// The classes on screen that the save of [saving] leaves untaken.
  List<AttendanceSheet> _leftOut(List<AttendanceSheet> saving) => [
        for (final s in _sheets)
          if (!saving.contains(s) &&
              _canEditSheet(s) &&
              s.entries.any((e) => !e.isRecorded))
            s,
      ];

  /// What the save button says: before it, what it will write; after it, what
  /// is written.
  SaveLabel get _saveLabel {
    final saving = _toSave;
    if (saving.isNotEmpty) {
      final list = _entriesOf(saving);
      final came = list.where((e) => e.isPresent).length;
      final classes = saving.length == 1
          ? _className(saving.single)
          : AppStrings.classesWord(saving.length);
      return SaveLabel(
        AppStrings.saveCounts(came, list.length - came),
        detail: !_allClasses
            ? AppStrings.saveRestAbsent
            : _leftOut(saving).isEmpty
                ? classes
                : AppStrings.saveOnly(classes),
      );
    }
    final recorded = _entries.where((e) => e.isRecorded).toList();
    if (recorded.isEmpty) return const SaveLabel(AppStrings.markWhoCame);
    final came = recorded.where((e) => e.isPresent).length;
    return SaveLabel(
      AppStrings.savedShort,
      detail: AppStrings.countsLine(came, recorded.length - came),
      saved: true,
    );
  }

  String _className(AttendanceSheet sheet) =>
      _classNameOfSession(sheet.session.id);

  /// «محدش حضر السبت ده» is on offer: one class, nothing marked, and somebody
  /// with no saved row.
  bool get _canSayNobodyCame =>
      _canEdit &&
      !_allClasses &&
      !_hasChanges &&
      nobodyPresent(_entries) &&
      _entries.any((e) => !e.isRecorded);

  /// [nobodyCame]: the class on screen is saved with everybody absent.
  Future<void> _save({bool nobodyCame = false}) async {
    if (_sheets.isEmpty || !_canEdit) return;
    final saving = nobodyCame ? _sheets.where(_canEditSheet).toList() : _toSave;

    // Per class session: the marks changed here, plus an absent row for any
    // child who has none yet, so an absence is stored as a zero rather than
    // as missing data. Built so a co-servant's marks are never undone.
    final bySession =
        <String, (List<AttendanceEntry>, List<AttendanceEntry>)>{};
    for (var i = 0; i < _entries.length; i++) {
      final sheet = _entrySheet[i];
      if (!saving.contains(sheet)) continue;
      final lists = bySession[sheet.session.id] ??=
          (<AttendanceEntry>[], <AttendanceEntry>[]);
      lists.$1.add(_entries[i]);
      lists.$2.add(_original[i]);
    }
    final planned = <(String, AttendanceSavePlan)>[
      for (final e in bySession.entries)
        (
          e.key,
          AttendanceSavePlan.build(
            sessionId: e.key,
            entries: e.value.$1,
            originals: e.value.$2,
          ),
        ),
    ].where((p) => !p.$2.isEmpty).toList();
    final plans = [for (final p in planned) p.$2];
    if (plans.isEmpty) {
      Ui.info(_messages, AppStrings.saved);
      return;
    }

    // Saving writes an absence for everyone left unticked, which breaks
    // their runs (ملتزمين) and can send absence alerts: with several classes
    // on screen, say which are written; with nobody ticked at all, ask.
    final written = _entriesOf(saving);
    if (!mounted) return;
    if (_allClasses) {
      final yes = await showAttendanceSaveSheet(
        context,
        day: _date == null ? '' : AppDateUtils.formatDayDate(_date!),
        saving: [
          for (final s in saving)
            (
              name: _className(s),
              came: s.entries.where((e) => e.isPresent).length,
              absent: s.entries.where((e) => !e.isPresent).length,
            ),
        ],
        notSaved: [for (final s in _leftOut(saving)) _className(s)],
      );
      if (!yes || !mounted) return;
    }
    final nobody = nobodyPresent(written);
    if (nobody &&
        !await Ui.confirm(
          context,
          title: nobodyCame
              ? AppStrings.nobodyCameTitle
              : AppStrings.nobodyPresentTitle,
          message: nobodyCame
              ? AppStrings.nobodyCameBody(written.length, admin: _isAdmin)
              : AppStrings.nobodyPresentBody(written.length),
          confirmLabel: AppStrings.saveAsAbsent,
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;

    final isOffline = !ConnectivityService.instance.isOnline;
    setState(() => _saving = true);
    // The badges as they stand before this save, to tell after it which
    // ones it just won (online only; never in the way of the save).
    final savedSheets = [
      for (final s in _sheets)
        if (planned.any((p) => p.$1 == s.session.id)) s,
    ];
    final badgesBefore = isOffline ? null : await _classBadges(savedSheets);
    if (!mounted) return;
    final ok = await Ui.runGuarded(
      _messages,
      () async {
        // Each class is its own session: save them side by side instead of
        // one after another (with every class shown, that was 8 waits).
        // A class that fails must be named: the others are saved, and
        // saving again only writes what is still missing.
        final failed = <String>[];
        Object? firstError;
        await Future.wait([
          for (final p in planned)
            _repository.saveEntries(p.$2).catchError((Object e) {
              firstError ??= e;
              failed.add(_classNameOfSession(p.$1));
            }),
        ]);
        if (firstError != null) {
          if (planned.length == 1) throw firstError!;
          throw AppFailure(
            '${AppFailure.from(firstError!).message}\n'
            '${AppStrings.saveFailedFor(failed)}',
          );
        }
        // Whole Saturday written: now tell the servants about children whose
        // absences reached an alert level (online only; never fails the save).
        if (!isOffline) {
          await Future.wait([
            for (final sessionId in bySession.keys)
              _repository.checkAbsenceAlerts(sessionId),
          ]);
        }
      },
      successMessage: isOffline
          ? AppStrings.attendanceSavedOffline
          : AppStrings.attendanceSaved,
    );
    if (!mounted) return;
    if (ok) {
      // Saved (or queued to send): nothing left to keep on the side.
      _draftTimer?.cancel();
      for (final id in bySession.keys) {
        unawaited(_drafts.clear(id));
      }
      HapticFeedback.mediumImpact();
      if (!isOffline && !nobody) Celebration.show(context);
      if (isOffline) {
        // Scores are DB-computed; skip reload while offline.
        // Commit local state so the unsaved-changes flag clears, and the
        // children saved as absent stop reading «لسه».
        setState(() {
          for (final e in written) {
            e.isRecorded = true;
          }
          _original = _entries.map((e) => e.clone()).toList();
        });
      } else {
        // Reload so the scores come back from the database, in place.
        await _load(quiet: true);
        if (badgesBefore != null) {
          unawaited(_announceBadges(savedSheets, badgesBefore));
        }
      }
    }
    if (!mounted) return;
    // Only now: a mark made before the sheet is read back would be lost.
    setState(() => _saving = false);
    unawaited(_followSession());
  }

  /// Every child's badges in the classes of [sheets]; null when they could
  /// not be read in time (then nothing is announced).
  Future<List<ChildBadge>?> _classBadges(List<AttendanceSheet> sheets) async {
    final yearId = _year?.id;
    if (yearId == null || sheets.isEmpty) return null;
    try {
      final lists = await Future.wait([
        for (final classId in {for (final s in sheets) s.session.classId})
          const BadgeRepository().forClass(yearId: yearId, classId: classId),
      ]).timeout(const Duration(seconds: 3));
      return [for (final l in lists) ...l];
    } catch (_) {
      return null;
    }
  }

  /// «وسام جديد» for the badges this save just won.
  Future<void> _announceBadges(
    List<AttendanceSheet> sheets,
    List<ChildBadge> before,
  ) async {
    final after = await _classBadges(sheets);
    if (after == null || !mounted) return;
    final children = {for (final e in _entries) e.child.id: e.child};
    final wins = <BadgeWin>[
      for (final day in {for (final s in sheets) s.session.sessionDate})
        for (final w in newlyWon(before: before, after: after, day: day))
          if (children[w.childId] case final child?)
            (child: child, badge: w.badge),
    ];
    if (wins.isEmpty || !mounted) return;
    await showBadgesEarned(context, wins);
  }

  @override
  Widget build(BuildContext context) => KeepAwake(child: _sheetPage(context));

  Widget _sheetPage(BuildContext context) {
    final unsaved = _canEdit && _hasChanges;
    _publishUnsaved(unsaved);
    final actions = _actions;
    final canWrite = !_loading &&
        _error == null &&
        _sheet != null &&
        _entries.isNotEmpty &&
        _canEdit;
    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_hasChanges) return;
        final discard = await _confirmDiscard();
        if (!discard || !mounted) return;
        Navigator.of(this.context).pop();
      },
      child: ScaffoldMessenger(
        child: Scaffold(
          appBar: widget.showAppBar
              ? AppBar(
                  title: const Text(AppStrings.attendanceTitle),
                )
              : null,
          body: SafeArea(key: _messageKey, child: _body()),
          bottomNavigationBar: actions.isEmpty && !canWrite
              ? null
              : AttendanceDock(
                  actions: actions,
                  showSave: canWrite,
                  onSave: unsaved && !_saving ? _save : null,
                  save: _saveLabel,
                  note: _sheetNote,
                ),
        ),
      ),
    );
  }

  /// The recorded count and points, read under «خيارات».
  String? get _sheetNote {
    if (_sheet == null) return null;
    final recorded = _entries.where((e) => e.isRecorded).length;
    final maxScore = _sheets.fold<int>(0, (sum, sh) => sum + sh.maxScore);
    return '${AppStrings.recordedCount}: $recorded/${_entries.length}\n'
        '${AppStrings.totalPoints}: ${_totalScore()}/$maxScore';
  }

  /// What «خيارات» offers now: only what this person may do on this sheet.
  List<AttendanceAction> get _actions {
    if (_year == null || _classes.isEmpty || _loading || _error != null) {
      return const [];
    }
    final listed = _sheet != null && _entries.isNotEmpty;
    return [
      if (listed && _canEdit)
        AttendanceAction(
          key: const ValueKey('markAll'),
          icon: Icons.done_all,
          label: AppStrings.markAllPresent,
          onTap: _pickMarkAll,
        ),
      if (_sheetsForNewChild.isNotEmpty)
        AttendanceAction(
          key: const ValueKey('quickAddChild'),
          icon: Icons.person_add_alt_1_rounded,
          label: AppStrings.sheetNewChild,
          onTap: _addChild,
        ),
      if (listed && _canSayNobodyCame)
        AttendanceAction(
          key: const ValueKey('nobodyCame'),
          icon: Icons.person_off_outlined,
          label: AppStrings.nobodyCame,
          onTap: () => _save(nobodyCame: true),
        ),
      if (_sheet != null && _canEdit)
        AttendanceAction(
          key: const ValueKey('clearAll'),
          icon: Icons.remove_done,
          label: AppStrings.clearAll,
          enabled: _entries.any((e) => e.isPresent),
          danger: true,
          onTap: _confirmClearAll,
        ),
      if (_isAdmin && _date != null && !_isBreakDay)
        AttendanceAction(
          key: const ValueKey('noLesson'),
          icon: Icons.beach_access_outlined,
          label: AppStrings.markNoLesson,
          onTap: _setBreak,
        ),
    ];
  }

  Widget _body() {
    if (_year == null) {
      return const EmptyState(
        icon: Icons.event_busy_outlined,
        title: AppStrings.noSessionsTitle,
        body: AppStrings.noSessionsBody,
      );
    }
    if (_classes.isEmpty) {
      return const EmptyState(
        icon: Icons.class_outlined,
        title: AppStrings.noClassesAssigned,
        body: AppStrings.noClassesAssignedBody,
      );
    }
    if (_loading) return const LoadingView();
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);

    final sheet = _sheet;
    if (sheet == null) {
      return Column(
        children: [
          _header(),
          const Expanded(
            child: EmptyState(
              icon: Icons.event_busy_outlined,
              title: AppStrings.noSessionsTitle,
              body: AppStrings.noSessionsBody,
            ),
          ),
        ],
      );
    }

    // One scroll view for the header and the roster. A nested list under a
    // fixed header left only the first child on screen (the other four sat
    // in a pane that did not receive the page scroll on web).
    //
    // Built lazily: with "كل الفصول" the roster is ~200 cards, and building
    // them all up front made the screen slow to open. Rows are: the header,
    // the locked banner, then per class an optional header and its cards.
    // The search and the counters only narrow what is listed; saving still
    // covers every child.
    final shown = [
      for (var i = 0; i < _entries.length; i++)
        if (_visible(i)) i,
    ];
    final rows = <Object>[
      #header,
      if (!_allClasses && _sheet != null && _viewOnly(_sheet!)) #viewOnly,
      if (_isLocked) #locked,
      if (_entries.isEmpty) #empty else if (shown.isEmpty) #nomatch,
      for (var k = 0; k < shown.length; k++) ...[
        if (_allClasses &&
            (k == 0 || _entrySheet[shown[k]] != _entrySheet[shown[k - 1]]))
          _entrySheet[shown[k]],
        shown[k],
      ],
    ];
    final list = ListView.builder(
      controller: _scroll,
      // Pull down even when the roster is shorter than the screen.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 12),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        if (row == #header) {
          return KeyedSubtree(key: _headerKey, child: _header());
        }
        if (row == #viewOnly) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              AppStrings.viewOnly,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.warningText),
            ),
          );
        }
        if (row == #locked) return _lockedBanner();
        if (row == #empty) {
          return const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyState(
              icon: Icons.groups_outlined,
              title: AppStrings.noChildren,
              body: AppStrings.noChildrenBody,
            ),
          );
        }
        if (row == #nomatch) {
          return Padding(
            padding: const EdgeInsets.only(top: 24),
            child: EmptyState(
              icon: Icons.search_off_rounded,
              title: _query.trim().isNotEmpty
                  ? AppStrings.noSearchMatch
                  : switch (_presence) {
                      AttendancePresence.attended => AppStrings.nobodyAttended,
                      AttendancePresence.unmarked => AppStrings.everyoneMarked,
                      _ => _entries.every((e) => e.isPresent)
                          ? AppStrings.everyoneAttended
                          : AppStrings.nobodyAbsentYet,
                    },
              action: OutlinedButton.icon(
                onPressed: _clearFinder,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text(AppStrings.clearFilters),
              ),
            ),
          );
        }
        if (row is AttendanceSheet) return _classHeader(row);
        final i = row as int;
        final highlight = _flashed.contains(_entries[i].child.id);
        final enabled = _canEditSheet(_entrySheet[i]);
        void onToggle(AttendanceActivity a) => _toggle(_entries[i], a);
        final booking = _bookingOf(_entries[i]);
        final VoidCallback? onBook =
            booking == null ? null : () => _toggleBooking(_entries[i]);
        // Swipe the line: مدارس الأحد on or off; long press for the child's
        // profile.
        Widget swipe(Widget line) => AttendanceSwipe(
              id: '${_entrySheet[i].session.id}-${_entries[i].child.id}',
              enabled: enabled,
              // Not all four: few come to everything, and a slip would
              // write طايو nobody earned.
              presentLabel: AppStrings.swipeSunday,
              clearLabel: AppStrings.swipeSundayOff,
              onPresent: () => _setSunday(_entries[i], true),
              onClear: () => _setSunday(_entries[i], false),
              onLongPress: () => _openProfile(_entries[i]),
              child: line,
            );
        Widget fade(Widget line) =>
            FadeTransition(opacity: _filterFade, child: line);
        if (_compact) {
          return fade(Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: swipe(AttendanceEntryRow(
              entry: _entries[i],
              highlight: highlight,
              enabled: enabled,
              onToggle: onToggle,
              booking: booking,
              eventKind: _bookingKind,
              onBook: onBook,
            )),
          ));
        }
        return fade(Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: staggered(
            i,
            swipe(AttendanceEntryCard(
              entry: _entries[i],
              highlight: highlight,
              enabled: enabled,
              onToggle: onToggle,
              booking: booking,
              eventKind: _bookingKind,
              onBook: onBook,
            )),
          ),
        ));
      },
    );

    // The hidden pinned bar waits above the list: clipped, or it paints over
    // what sits above the tab (the offline line).
    return ClipRect(
      child: Stack(
        children: [
          RefreshIndicator(onRefresh: _refresh, child: list),
          // Once the header has scrolled away: the date and the count stay in
          // sight, and a tap goes back up to the search and the buttons.
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            child: IgnorePointer(
              ignoring: !_showSticky,
              child: AnimatedSlide(
                offset: _showSticky ? Offset.zero : const Offset(0, -1.2),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: _stickyBar(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _showSticky => _sticky || _stickySearchFocus.hasFocus;

  /// Pinned once the header has scrolled away: the date and the count over
  /// the thin bar, and the search behind its icon, so a child can be found
  /// without going back up. Tapping the date line goes back to the top.
  Widget _stickyBar() {
    final total = _entries.length;
    final present = _entries.where((e) => e.isPresent).length;
    final searching = _stickySearchOpen || _query.isNotEmpty;
    return Material(
      color: AppColors.card,
      elevation: 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: AppStrings.backToTop,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _backToTop,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Row(
                          children: [
                            const Icon(Icons.keyboard_arrow_up_rounded,
                                color: AppColors.muted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _date == null
                                    ? ''
                                    : '${_date!.day} '
                                        '${AppDateUtils.monthName(_date!.month)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '${AppStrings.presentOf} $present '
                              '${AppStrings.ofWord} $total',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (total > 0)
                  IconButton(
                    key: const ValueKey('pinnedSearchToggle'),
                    tooltip: searching
                        ? AppStrings.clearSearch
                        : AppStrings.attendanceSearchHint,
                    color: AppColors.navy,
                    icon: Icon(searching ? Icons.close : Icons.search),
                    onPressed: () => _toggleStickySearch(searching),
                  ),
              ],
            ),
          ),
          if (searching && total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: _searchField(
                fieldKey: const ValueKey('pinnedSearch'),
                focusNode: _stickySearchFocus,
                autofocus: _stickySearchOpen && _query.isEmpty,
              ),
            ),
          AttendanceBar(present: present, total: total),
        ],
      ),
    );
  }

  void _backToTop() {
    _stickySearchFocus.unfocus();
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  /// Opens the pinned search; closing it empties the search.
  void _toggleStickySearch(bool searching) {
    if (searching) _stickySearchFocus.unfocus();
    setState(() {
      _stickySearchOpen = !searching;
      if (searching) {
        _searchOpen = false;
        _search.clear();
        _query = '';
      }
    });
  }

  /// The search box; the header and the pinned bar share its text.
  Widget _searchField({
    Key? fieldKey,
    FocusNode? focusNode,
    bool autofocus = false,
  }) {
    return SearchField(
      key: fieldKey,
      autofocus: autofocus,
      controller: _search,
      focusNode: focusNode,
      hint: AppStrings.attendanceSearchHint,
      onChanged: (v) => setState(() => _query = v),
    );
  }

  /// «الكل / حضور / غياب / لسه», with the short view and the search beside it.
  /// The numbers are of the marks on screen, whatever is searched.
  Widget _finder(bool searching) {
    return Row(
      children: [
        Expanded(
          child: AttendancePresenceBar(
            value: _presence,
            counts: AttendancePresence.countsOf(_entries),
            onChanged: _choosePresence,
          ),
        ),
        IconButton(
          key: const ValueKey('compactToggle'),
          visualDensity: VisualDensity.compact,
          tooltip: _compact ? AppStrings.fullView : AppStrings.compactView,
          color: AppColors.navy,
          icon: Icon(_compact
              ? Icons.view_agenda_outlined
              : Icons.view_headline_rounded),
          onPressed: _toggleCompact,
        ),
        _searchToggle(searching),
      ],
    );
  }

  /// "5 بنات — حضر 8 من 12" above each class when all classes are shown.
  Widget _classHeader(AttendanceSheet sheet) {
    final name = _classes
        .firstWhere((c) => c.classId == sheet.session.classId,
            orElse: () => _classes.first)
        .className;
    final present = sheet.entries.where((e) => e.isPresent).length;
    // The same header as every other list grouped by class, with this
    // class's lock and present count on the end.
    return ClassGroupHeader(
      name: name,
      count: sheet.entries.length,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_viewOnly(sheet)) ...[
            const Text(
              AppStrings.viewOnly,
              style: TextStyle(fontSize: 12, color: AppColors.warningText),
            ),
            const SizedBox(width: 6),
          ],
          if (sheet.session.isLocked) ...[
            const Icon(Icons.lock_outline, size: 16, color: AppColors.warning),
            const SizedBox(width: 6),
          ],
          Text(
            '${AppStrings.presentOf} $present ${AppStrings.ofWord} '
            '${sheet.entries.length}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  /// The class and the Saturday, then the counters with the short view and the
  /// search. A day with no lesson and a trip being booked add
  /// one slim line each.
  Widget _header() {
    final sheet = _sheet;
    final searching = _searchOpen || _query.isNotEmpty;
    final listed = sheet != null && _entries.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _classAndDate(),
          if (listed) ...[
            const SizedBox(height: 8),
            _finder(searching),
          ],
          if (_isBreakDay || _break != null) ...[
            const SizedBox(height: 8),
            _breakLine(),
          ],
          if (_bookingEvent != null &&
              _shownClassIds.any(_session.canHandleEvents)) ...[
            const SizedBox(height: 8),
            _bookingBar(),
          ],
          if (listed) ...[
            AnimatedSize(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: searching
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: _searchField(
                        fieldKey: const ValueKey('headerSearch'),
                        autofocus: _query.isEmpty,
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ],
      ),
    );
  }

  /// Opens the search box; closing it empties the search.
  Widget _searchToggle(bool searching) => IconButton(
        key: const ValueKey('searchToggle'),
        visualDensity: VisualDensity.compact,
        tooltip: searching
            ? AppStrings.clearSearch
            : AppStrings.attendanceSearchHint,
        color: AppColors.navy,
        icon: Icon(searching ? Icons.close : Icons.search),
        onPressed: () => setState(() {
          _searchOpen = !searching;
          if (searching) {
            _stickySearchOpen = false;
            _search.clear();
            _query = '';
          }
        }),
      );

  /// The height both boxes share (more with large text).
  static const double _pickerHeight = 44;

  /// The class picker and the Saturday as two matching boxes side by side;
  /// stacked when narrow.
  Widget _classAndDate() {
    final Widget classes = KeyedSubtree(
      key: const ValueKey('classBox'),
      child: _classes.length > 1
          ? ClassFilterChips(
              classes: _classes
                  .map((c) =>
                      ClassFilterOption(id: c.classId, name: c.className))
                  .toList(),
              selectedIds: _classIds,
              onChanged: _switchClass,
              minHeight: _pickerHeight,
              showIcon: false,
            )
          // One class: nothing to pick, the same box with its name.
          : Container(
              constraints: const BoxConstraints(minHeight: _pickerHeight),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.navy.withValues(alpha: 0.15),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _classes.first.className,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Side by side on a normal phone; on a very narrow one the date
        // would be squeezed, so it goes under the class.
        if (box.maxWidth < 240) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [classes, const SizedBox(height: 8), _dateNavigator()],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 4, child: classes),
              const SizedBox(width: 8),
              Expanded(flex: 6, child: _dateNavigator()),
            ],
          ),
        );
      },
    );
  }

  /// «إجازة» or «نشاط ترفيهي» on this Saturday, with «تغيير» for the admin.
  /// A نشاط ترفيهي whose attendance is taken says the day counts.
  Widget _breakLine() {
    final counted = !_isBreakDay;
    final tone = counted ? AppColors.success : AppColors.warning;
    final title = _break?.title ?? LessonBreakKind.holiday.label;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 2, 2),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            _break?.kind == LessonBreakKind.activity
                ? Icons.celebration_rounded
                : Icons.beach_access_rounded,
            size: 18,
            color: tone,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                counted
                    ? AppStrings.activityCountedBanner(title)
                    : AppStrings.breakDayBanner(title),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: counted ? AppColors.success : AppColors.warningText,
                ),
              ),
            ),
          ),
          if (_isAdmin)
            TextButton(
              onPressed: _setBreak,
              child: const Text(AppStrings.change),
            ),
        ],
      ),
    );
  }

  /// Previous / next Saturday around the chosen date. The arrows grey out at
  /// the ends of the year, and the line under the date says how long ago it
  /// was (or that it is still to come). Every session is a Saturday, so the
  /// pill shows the day and month only; the full date is in the pinned bar.
  Widget _dateNavigator() {
    final index = _date == null
        ? -1
        : _sessions
            .indexWhere((s) => AppDateUtils.isSameDay(s.sessionDate, _date!));
    final canBack = index > 0;
    final canForward = index >= 0 && index < _sessions.length - 1;
    final today = AppDateUtils.dateOnly(DateTime.now());
    final upcoming = _date != null && _date!.isAfter(today);

    Widget arrow(IconData icon, bool enabled, int step) => IconButton(
          tooltip: AppStrings.attendanceDate,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 42),
          color: AppColors.navy,
          onPressed: enabled ? () => _step(step) : null,
          icon: Icon(icon),
        );

    return Material(
      key: const ValueKey('dateBox'),
      color: AppColors.navy.withValues(alpha: 0.05),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.navy.withValues(alpha: 0.15)),
      ),
      // Grows with the phone's text size rather than clipping it.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _pickerHeight),
        child: Row(
          children: [
            arrow(AppIcons.back, canBack, -1),
            Expanded(
              child: InkWell(
                onTap: _pickSession,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.event_rounded,
                                size: 16, color: AppColors.navy),
                            const SizedBox(width: 4),
                            Text(
                              _date == null
                                  ? AppStrings.selectSaturday
                                  : '${_date!.day} '
                                      '${AppDateUtils.monthName(_date!.month)}',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (upcoming)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            AppStrings.upcomingSaturday,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            arrow(AppIcons.forward, canForward, 1),
          ],
        ),
      ),
    );
  }

  /// Clearing wipes every mark on screen in one tap, so ask first.
  Future<void> _confirmClearAll() async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.clearAllConfirm,
      message: AppStrings.clearAllConfirmBody,
      confirmLabel: AppStrings.clearAll,
      destructive: true,
    );
    if (yes && mounted) _markAll(false);
  }

  int _totalScore() => _entries.fold(0, (sum, entry) => sum + entry.score);

  Widget _lockedBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 18, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isAdmin
                  ? AppStrings.sessionLocked
                  : AppStrings.sessionLockedBody,
              style:
                  const TextStyle(fontSize: 12, color: AppColors.warningText),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickSession() async {
    if (_sessions.isEmpty) return;

    final today = AppDateUtils.dateOnly(DateTime.now());
    // Oldest first, opened on the selected Saturday (or the one nearest today).
    final ordered = [..._sessions]
      ..sort((a, b) => a.sessionDate.compareTo(b.sessionDate));
    var focus = ordered.indexWhere(
      (s) => _date != null && AppDateUtils.isSameDay(s.sessionDate, _date!),
    );
    if (focus < 0) {
      focus = ordered.indexWhere((s) => !s.sessionDate.isBefore(today));
    }
    if (focus < 0) focus = ordered.length - 1;
    const tileHeight = 56.0;
    final controller = ScrollController(
      initialScrollOffset:
          (focus * tileHeight - tileHeight * 2).clamp(0.0, double.infinity),
    );

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          controller: controller,
          shrinkWrap: true,
          itemExtent: tileHeight,
          itemCount: ordered.length,
          itemBuilder: (context, index) {
            final session = ordered[index];
            final selected = _date != null &&
                AppDateUtils.isSameDay(session.sessionDate, _date!);
            final future = session.sessionDate.isAfter(today);

            return ListTile(
              selected: selected,
              leading: Icon(
                session.isLocked
                    ? Icons.lock_outline
                    : (future
                        ? Icons.schedule
                        : Icons.event_available_outlined),
                size: 20,
                color: future ? AppColors.muted : AppColors.navy,
              ),
              title: Text(AppDateUtils.formatDayDate(session.sessionDate)),
              trailing: selected
                  ? const Icon(Icons.check, color: AppColors.olive)
                  : null,
              onTap: () => Navigator.of(context).pop(session.sessionDate),
            );
          },
        ),
      ),
    );

    controller.dispose();
    if (picked != null) await _goToDate(picked);
  }
}

enum AttendanceActivity {
  sundaySchool(AppStrings.sundaySchoolShort, AppIcons.sundaySchool),
  vespers(AppStrings.vespersShort, AppIcons.vespers),
  mass(AppStrings.massShort, AppIcons.mass),
  confession(AppStrings.confessionShort, AppIcons.confession);

  const AttendanceActivity(this.label, this.icon);

  final String label;
  final IconData icon;

  bool on(AttendanceEntry e) => switch (this) {
        AttendanceActivity.sundaySchool => e.sundaySchool,
        AttendanceActivity.vespers => e.vespers,
        AttendanceActivity.mass => e.mass,
        AttendanceActivity.confession => e.confession,
      };
}

/// The sheets holding a mark that differs from what was opened, in the order
/// they are shown. [sheetOf], [entries] and [originals] run side by side.
@visibleForTesting
List<AttendanceSheet> sheetsToSave(
  List<AttendanceSheet> sheetOf,
  List<AttendanceEntry> entries,
  List<AttendanceEntry> originals,
) {
  if (entries.length != originals.length) return const <AttendanceSheet>[];
  return {
    for (var i = 0; i < entries.length; i++)
      if (!entries[i].sameMarksAs(originals[i])) sheetOf[i],
  }.toList();
}

/// Nobody among [entries] has any activity ticked (and there is someone).
@visibleForTesting
bool nobodyPresent(List<AttendanceEntry> entries) =>
    entries.isNotEmpty && entries.every((e) => !e.isPresent);

/// Sets [only] (or all four activities when null) to [present] for every
/// entry [canEdit] allows.
@visibleForTesting
void markAllEntries(
  List<AttendanceEntry> entries, {
  required bool present,
  AttendanceActivity? only,
  required bool Function(int index) canEdit,
}) {
  for (var i = 0; i < entries.length; i++) {
    if (!canEdit(i)) continue;
    final e = entries[i];
    if (only == null || only == AttendanceActivity.sundaySchool) {
      e.sundaySchool = present;
    }
    if (only == null || only == AttendanceActivity.vespers) e.vespers = present;
    if (only == null || only == AttendanceActivity.mass) e.mass = present;
    if (only == null || only == AttendanceActivity.confession) {
      e.confession = present;
    }
  }
}

/// One child on one line: the name, then the four activities as round
/// buttons. About twice as many children fit on a screen as with the cards.
@visibleForTesting
class AttendanceEntryRow extends StatelessWidget {
  const AttendanceEntryRow({
    super.key,
    required this.entry,
    required this.enabled,
    required this.onToggle,
    this.highlight = false,
    this.booking,
    this.eventKind,
    this.onBook,
  });

  final AttendanceEntry entry;
  final bool enabled;
  final bool highlight;
  final ValueChanged<AttendanceActivity> onToggle;

  /// The booking mark shows only when an upcoming event is being booked.
  final EntryBooking? booking;
  final EventKind? eventKind;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlight ? AppColors.skyTint : AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 6, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                entry.child.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final a in AttendanceActivity.values)
              _RoundMark(
                activity: a,
                selected: a.on(entry),
                enabled: enabled,
                onTap: () => onToggle(a),
              ),
            if (booking != null)
              BookMark(state: booking!, kind: eventKind, onTap: onBook),
          ],
        ),
      ),
    );
  }
}

class _RoundMark extends StatelessWidget {
  const _RoundMark({
    required this.activity,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final AttendanceActivity activity;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = AppColors.readable(AppColors.success)
        .withValues(alpha: enabled ? 1 : 0.55);
    final off = AppColors.muted.withValues(alpha: enabled ? 1 : 0.4);
    return Semantics(
      button: true,
      toggled: selected,
      enabled: enabled,
      label: activity.label,
      excludeSemantics: true,
      child: Tooltip(
        message: activity.label,
        child: InkResponse(
          onTap: enabled ? onTap : null,
          radius: 22,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? on : Colors.transparent,
                  border: Border.all(
                    color:
                        selected ? on : AppColors.muted.withValues(alpha: 0.3),
                    width: 1.4,
                  ),
                ),
                child: PopOnIncrease(
                  value: selected ? 1 : 0,
                  child: Icon(
                    activity.icon,
                    size: 17,
                    color: selected ? Colors.white : off,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One child's card: the name with the طايو earned, then one column for each
/// activity and one for the booking, at the same place on every card.
@visibleForTesting
class AttendanceEntryCard extends StatelessWidget {
  const AttendanceEntryCard({
    super.key,
    required this.entry,
    required this.enabled,
    required this.onToggle,
    this.highlight = false,
    this.booking,
    this.eventKind,
    this.onBook,
  });

  /// The booking column shows only when an upcoming event is being booked.
  final EntryBooking? booking;
  final EventKind? eventKind;
  final VoidCallback? onBook;

  final AttendanceEntry entry;
  final bool enabled;

  /// Somebody else just changed this line.
  final bool highlight;
  final ValueChanged<AttendanceActivity> onToggle;

  /// «5 طايو» for who came, «غياب» for who was saved without a mark, and
  /// nothing while the child is not marked yet.
  Widget? _status() {
    if (!entry.isPresent && !entry.isRecorded) return null;
    final came = entry.isPresent;
    final status = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: came
            ? AppColors.successTint
            : AppColors.navy.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        came ? AppStrings.logPoints(entry.score) : AppStrings.notAttendedChip,
        style: TextStyle(
          fontSize: 12,
          height: 1.4,
          fontWeight: FontWeight.w800,
          color: came ? AppColors.readable(AppColors.success) : AppColors.muted,
        ),
      ),
    );
    final editor = entry.updatedByName;
    if (editor == null) return status;
    final at = entry.updatedAt;
    // Who changed the line last is a tap away.
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: '${AppStrings.lastModifiedBy}: $editor'
          '${at == null ? '' : ' • ${AppDateUtils.formatDateTime(at)}'}',
      child: status,
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status();
    final booking = this.booking;
    final line = AppColors.navy.withValues(alpha: 0.08);
    return Material(
      color: highlight ? AppColors.skyTint : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.child.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (status != null) ...[const SizedBox(width: 8), status],
                ],
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                for (final a in AttendanceActivity.values)
                  Expanded(
                    // The longest name gets the widest column.
                    flex: a == AttendanceActivity.sundaySchool ? 12 : 10,
                    child: _MarkCell(
                      icon: a.icon,
                      label: a.label,
                      on: a.on(entry),
                      color: AppColors.readable(AppColors.success),
                      idle: AppColors.muted,
                      onTap: enabled ? () => onToggle(a) : null,
                    ),
                  ),
                if (booking != null) ...[
                  Container(width: 1, height: 36, color: line),
                  Expanded(
                    flex: 12,
                    child: _MarkCell(
                      icon: booking.icon,
                      label: booking.label(eventKind),
                      on: booking.on,
                      color: booking.color,
                      idle: booking.color,
                      onTap: onBook,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One column of a card: an icon over its name. Given, the icon sits in a
/// solid pill of [color]; [idle] is its colour until then.
class _MarkCell extends StatelessWidget {
  const _MarkCell({
    required this.icon,
    required this.label,
    required this.on,
    required this.color,
    required this.idle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final Color color;
  final Color idle;

  /// Null when it cannot be pressed (a locked Saturday).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final alpha = onTap == null ? 0.5 : 1.0;
    final ink = (on ? color : idle).withValues(alpha: alpha);
    return Semantics(
      button: true,
      enabled: onTap != null,
      toggled: on,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              PopOnIncrease(
                value: on ? 1 : 0,
                peak: 1.1,
                child: AnimatedContainer(
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  width: 40,
                  height: 28,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: on ? alpha : 0),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 20, color: on ? Colors.white : ink),
                ),
              ),
              const SizedBox(height: 1),
              // Never cut: it shrinks a little on very narrow screens.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
