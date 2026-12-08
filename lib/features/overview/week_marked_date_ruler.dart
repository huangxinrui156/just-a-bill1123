import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

DateTime _day(DateTime d, [int offset = 0]) => DateTime(d.year, d.month, d.day + offset);
int _distance(DateTime a, DateTime b) =>
    DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;

class WeekMarkedDateRuler extends StatefulWidget {
  const WeekMarkedDateRuler({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    this.expenseDates = const {},
  });
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final Set<DateTime> expenseDates;

  @override
  State<WeekMarkedDateRuler> createState() => _RulerState();
}

class _RulerState extends State<WeekMarkedDateRuler> {
  static const extent = 46.0;
  static const dayCount = 365;
  late DateTime start;
  late ScrollController controller;
  late int center;
  int? target;
  int revision = 0;
  bool _programmatic = false;

  @override
  void initState() {
    super.initState();
    final today = _day(DateTime.now());
    start = _day(today, -(dayCount - 1));
    _ensureRange();
    center = _distance(widget.selectedDate, start).clamp(0, dayCount - 1);
    controller = ScrollController(initialScrollOffset: center * extent)..addListener(_track);
  }

  void _ensureRange() {
    final index = _distance(widget.selectedDate, start);
    if (index < 0) {
      start = _day(widget.selectedDate, -30);
    } else if (index >= dayCount) {
      start = _day(widget.selectedDate, -(dayCount - 1));
    }
  }

  @override
  void didUpdateWidget(WeekMarkedDateRuler oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_distance(widget.selectedDate, oldWidget.selectedDate) == 0) {
      return;
    }
    _ensureRange();
    final index = _distance(widget.selectedDate, start).clamp(0, dayCount - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && index == _distance(widget.selectedDate, start).clamp(0, dayCount - 1)) {
        _snap(index);
      }
    });
  }

  void _track() {
    final index = (controller.offset / extent).round().clamp(0, dayCount - 1).toInt();
    if (index == center) {
      return;
    }
    final before = _day(start, center);
    final after = _day(start, index);
    if (_day(before, 1 - before.weekday) != _day(after, 1 - after.weekday)) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    setState(() => center = index);
  }

  Future<void> _snap(int index) async {
    if (!controller.hasClients) {
      return;
    }
    final clamped = index.clamp(0, dayCount - 1);
    final token = ++revision;
    target = clamped;
    final date = _day(start, clamped);
    if (center != clamped) {
      setState(() => center = clamped);
    }
    if (_distance(widget.selectedDate, date) != 0) {
      widget.onDateSelected(date);
    }
    if ((controller.offset - clamped * extent).abs() > .1) {
      _programmatic = true;
      try {
        await controller.animateTo(
          clamped * extent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      } finally {
        _programmatic = false;
      }
    }
    if (!mounted || token != revision) {
      return;
    }
    target = null;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 70,
    child: LayoutBuilder(
      builder: (context, bounds) => Stack(
        alignment: Alignment.topCenter,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) {
                revision++;
                target = null;
              }
              if (n is ScrollEndNotification && !_programmatic && target == null) {
                final token = revision;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && token == revision) {
                    _snap(center);
                  }
                });
              }
              return false;
            },
            child: ListView.builder(
              controller: controller,
              scrollDirection: Axis.horizontal,
              itemExtent: extent,
              itemCount: dayCount,
              padding: EdgeInsets.symmetric(horizontal: (bounds.maxWidth - extent) / 2),
              itemBuilder: (context, i) {
                final d = _day(start, i);
                final monday = d.weekday == DateTime.monday;
                final active = i == center;
                return Semantics(
                  button: true,
                  selected: active,
                  label: '${d.month}月${d.day}日 ${monday ? "周一" : ""}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _snap(i);
                    },
                    child: Column(
                      children: [
                        SizedBox(
                          height: 15,
                          child: monday
                              ? OverflowBox(
                                  maxWidth: 72,
                                  child: Text(
                                    '周一 ${d.month}/${d.day}',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: active ? .92 : .64),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        SizedBox(
                          height: 17,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (int tick = 0; tick < 5; tick++)
                                Container(
                                  width: tick == 2 && monday ? 2.5 : 1,
                                  height: tick == 2 ? (monday ? 17 : 11) : 5,
                                  color: tick == 2 ? Colors.white : Colors.white38,
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontSize: active ? 15 : 12,
                            color: active ? Colors.white : Colors.white70,
                            fontWeight: active ? FontWeight.w800 : FontWeight.normal,
                          ),
                        ),
                        if (widget.expenseDates.contains(d))
                          const DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                            child: SizedBox.square(dimension: 4),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const Positioned(
            top: 12,
            child: IgnorePointer(
              child: ColoredBox(
                color: Color(0xFFD94336),
                child: SizedBox(width: 2.2, height: 22),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
