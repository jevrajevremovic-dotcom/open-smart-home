part of 'kiosk_columns.dart';

/// No room chosen: the day at a glance.
class _HomeOverview extends ConsumerWidget {
  const _HomeOverview({this.withQuickControls = false});

  /// No right column (portrait): the quick controls come last here.
  final bool withQuickControls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Refreshed every half minute: the greeting turns with the day.
    final now = ref.watch(kioskNowProvider);
    final dayGreeting = switch (now.hour) {
      >= 5 && < 12 => l10n.greetingMorning,
      >= 12 && < 18 => l10n.greetingAfternoon,
      >= 18 && < 23 => l10n.greetingEvening,
      _ => l10n.greetingNight,
    };
    final user = ref.watch(kioskUserProvider);
    final userName = user == null
        ? null
        : ref.watch(deviceProvider(user).select((d) => d?.name));
    final greeting = userName == null
        ? dayGreeting
        : l10n.kioskGreetingName(dayGreeting, firstName(userName));
    final hasLists = ref.watch(todoListsProvider).isNotEmpty;
    final cards = ref.watch(kioskSettingsProvider.select((s) => s.homeCards));
    return Stack(
      children: [
        // The sky outside, faintly, behind the greeting; December's snow
        // (a birthday's confetti) falls in that sky only, behind the text
        // and never over a control.
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 220,
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [WeatherSky(), CelebrationLayer()],
            ),
          ),
        ),
        ListView(
          key: const Key('kioskColumnsOverview'),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 800),
                    // In line with the text under it, not centred.
                    layoutBuilder: (current, previous) => Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [...previous, ?current],
                    ),
                    child: Text(
                      greeting,
                      key: ValueKey(greeting),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('kioskHomeCardsEdit'),
                  tooltip: l10n.kioskHomeCards,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _HomeCardsDialog(),
                  ),
                  icon: const Icon(Icons.tune),
                ),
              ],
            ),
            // A birthday and the week's story are said here, under the
            // greeting, not in banners of their own.
            const _BirthdayLine(),
            const SizedBox(height: 8),
            // The air advice is part of the sentence, as on the phone.
            HomeSentence(
              padding: EdgeInsets.zero,
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w400,
              ),
            ),
            const _WeekLine(),
            const OnNowStrip(padding: EdgeInsets.only(top: 12)),
            const SizedBox(height: 4),
            // The household's choice and order of cards (Edit, top right).
            for (final card in cards)
              if (switch (card) {
                HomeCard.cameras =>
                  ref.watch(
                        kioskSettingsProvider.select((s) => s.showCameras),
                      ) &&
                      ref.watch(cameraIdsProvider).isNotEmpty,
                HomeCard.lists => hasLists,
                HomeCard.floorPlan => ref.watch(hasFloorPlanProvider),
                _ => true,
              }) ...[
                const SizedBox(height: 16),
                switch (card) {
                  HomeCard.cameras => const _OverviewCameras(),
                  HomeCard.weather => const WeatherSection(
                    allowDeviceLocation: false,
                  ),
                  HomeCard.media => const NowPlayingCard(),
                  HomeCard.calendar => const _OverviewCalendar(),
                  HomeCard.lists => const TodoListsCard(),
                  HomeCard.floorPlan => const FloorPlanCard(),
                },
              ],
            if (withQuickControls) ...[
              const SizedBox(height: 24),
              const KioskQuickControls(),
            ],
          ],
        ),
      ],
    );
  }
}

/// "Happy birthday, Ana!" on the day (birthdays are set per member), as a
/// line under the greeting.
class _BirthdayLine extends ConsumerWidget {
  const _BirthdayLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(birthdaysTodayProvider);
    if (ids.isEmpty) return const SizedBox.shrink();
    final names = [for (final id in ids) ?ref.watch(deviceProvider(id))?.name]
        .map(firstName)
        .join(', ');
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Padding(
      key: const Key('kioskBirthday'),
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(Icons.cake_outlined, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.birthdayGreeting(names),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sunday evening until Monday noon: the week's story, one tap away, as a
/// link under the home sentence.
class _WeekLine extends ConsumerWidget {
  const _WeekLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(kioskNowProvider);
    final show =
        (now.weekday == DateTime.sunday && now.hour >= 17) ||
        (now.weekday == DateTime.monday && now.hour < 12);
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const Key('kioskWeek'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          ),
          onPressed: () => showWeekWrapped(context),
          icon: const Icon(Icons.auto_awesome_outlined),
          label: Text(context.l10n.kioskWeekBanner),
        ),
      ),
    );
  }
}

/// What is coming: today and the next two days as a list. The month is a
/// tap away ("Whole month"), not a grid that fills the overview.
class _OverviewCalendar extends ConsumerWidget {
  const _OverviewCalendar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final palette = CalendarPalette.of(theme);
    final today = DateUtils.dateOnly(ref.watch(kioskNowProvider));
    final calendars = ref.watch(calendarsProvider);
    // The month's events reach three weeks into the next one.
    final events = ref.watch(
      calendarMonthEventsProvider(DateTime(today.year, today.month)),
    );
    final muted = theme.textTheme.bodyLarge?.copyWith(color: palette.muted);
    final Widget body;
    if (calendars.hasValue && calendars.value!.isEmpty) {
      body = Text(
        l10n.calendarNone,
        key: const Key('calendarNone'),
        style: muted,
      );
    } else if ((calendars.hasError && !calendars.hasValue) ||
        (events.hasError && !events.hasValue)) {
      body = Text(l10n.calendarUnavailable, style: muted);
    } else if (!events.hasValue) {
      body = LinearProgressIndicator(color: palette.accent, minHeight: 2);
    } else {
      body = CalendarAgenda(
        key: const Key('calendarAgenda'),
        events: events.value!,
        from: today,
        palette: palette,
        days: 3,
        shrinkWrap: true,
      );
    }
    return Card(
      key: const Key('kioskColumnsCalendar'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.calendarTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  key: const Key('kioskCalendarMonth'),
                  onPressed: () => _showMonth(context),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(l10n.kioskCalendarMonth),
                ),
              ],
            ),
            body,
          ],
        ),
      ),
    );
  }

  /// The whole month (and its agenda) over the panel; closes like any
  /// dialog.
  static Future<void> _showMonth(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      final l10n = context.l10n;
      final size = MediaQuery.sizeOf(context);
      // Two halves need their full size: on an upright tablet the grid
      // would shrink below a finger.
      final wide = size.width >= 900;
      final header = Row(
        children: [
          Expanded(
            child: Text(l10n.calendarTitle, style: theme.textTheme.titleLarge),
          ),
          IconButton(
            key: const Key('kioskCalendarClose'),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      );
      final browser = CalendarBrowser(
        key: const Key('kioskCalendarDialog'),
        palette: CalendarPalette.of(theme),
        wide: wide,
        evenSplit: true,
        fitGrid: wide,
        gridScale: wide ? 1.2 : 1,
        header: wide ? header : null,
      );
      return Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 920,
          height: math.min(600, size.height - 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
            child: wide ? browser : ListView(children: [header, browser]),
          ),
        ),
      );
    },
  );
}

/// Which cards the home overview shows, and in what order (drag).
class _HomeCardsDialog extends ConsumerStatefulWidget {
  const _HomeCardsDialog();

  @override
  ConsumerState<_HomeCardsDialog> createState() => _HomeCardsDialogState();
}

class _HomeCardsDialogState extends ConsumerState<_HomeCardsDialog> {
  late final List<HomeCard> _order = [
    ...ref.read(kioskSettingsProvider).homeCards,
    for (final c in HomeCard.values)
      if (!ref.read(kioskSettingsProvider).homeCards.contains(c)) c,
  ];
  late final Set<HomeCard> _shown = {
    ...ref.read(kioskSettingsProvider).homeCards,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(HomeCard c) => switch (c) {
      HomeCard.cameras => l10n.camerasTitle,
      HomeCard.weather => l10n.dashCardWeather,
      HomeCard.media => l10n.mediaTitle,
      HomeCard.calendar => l10n.calendarTitle,
      HomeCard.lists => l10n.todoTitle,
      HomeCard.floorPlan => l10n.floorPlanTitle,
    };
    IconData icon(HomeCard c) => switch (c) {
      HomeCard.cameras => Icons.videocam_outlined,
      HomeCard.weather => Icons.wb_cloudy_outlined,
      HomeCard.media => Icons.music_note_outlined,
      HomeCard.calendar => Icons.calendar_month_outlined,
      HomeCard.lists => Icons.checklist,
      HomeCard.floorPlan => Icons.map_outlined,
    };
    return AlertDialog(
      title: Text(l10n.kioskHomeCards),
      content: SizedBox(
        width: 420,
        height: 380,
        child: ReorderableListView(
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) => setState(() {
            _order.insert(to, _order.removeAt(from));
          }),
          children: [
            for (final (i, c) in _order.indexed)
              CheckboxListTile(
                key: ValueKey('kioskHomeCard-${c.name}'),
                value: _shown.contains(c),
                onChanged: (v) => setState(
                  () => v == true ? _shown.add(c) : _shown.remove(c),
                ),
                secondary: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle),
                ),
                title: Row(
                  children: [
                    Icon(icon(c), size: 20),
                    const SizedBox(width: 10),
                    Text(label(c)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('kioskHomeCardsSave'),
          onPressed: () {
            final navigator = Navigator.of(context);
            ref
                .read(kioskSettingsProvider.notifier)
                .update(
                  (s) => s.copyWith(
                    homeCards: [
                      for (final c in _order)
                        if (_shown.contains(c)) c,
                    ],
                  ),
                );
            navigator.pop();
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// The home's cameras on the overview: one picture, chips to switch.
class _OverviewCameras extends ConsumerStatefulWidget {
  const _OverviewCameras();

  @override
  ConsumerState<_OverviewCameras> createState() => _OverviewCamerasState();
}

class _OverviewCamerasState extends ConsumerState<_OverviewCameras> {
  String? _chosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ids = ref.watch(cameraIdsProvider);
    final id = ids.contains(_chosen) ? _chosen! : ids.first;
    final camera = ref.watch(deviceProvider(id));
    return Card(
      key: const Key('kioskColumnsCameras'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.camerasTitle, style: theme.textTheme.titleMedium),
            if (ids.length > 1) ...[
              const SizedBox(height: 10),
              CardChips(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ids)
                      ChoiceChip(
                        key: ValueKey('kioskColumnsCamera-$c'),
                        label: Text(ref.watch(deviceProvider(c))?.name ?? c),
                        selected: c == id,
                        onSelected: (_) => setState(() => _chosen = c),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            // A glance, not a wall of video: a strip as wide as the card,
            // the full picture a tap away.
            if (camera != null)
              LayoutBuilder(
                builder: (context, c) => _CameraCard(
                  camera: camera,
                  aspectRatio: c.maxWidth > 480 ? 21 / 9 : 16 / 9,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
