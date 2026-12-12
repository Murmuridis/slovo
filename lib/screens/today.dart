import 'dart:math';

import 'package:flutter/material.dart';

import '../calendar.dart';
import '../daily.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// Главный экран: слово на сегодня (и на соседние дни).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  List<Quote> _ordered = [];
  int _offset = 0; // 0 — сегодня, -1 — вчера, +1 — завтра
  Quote? _random; // если выбрана «случайная» цитата
  bool _loading = true;
  final _rnd = Random();

  @override
  void initState() {
    super.initState();
    Store.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    Store.instance.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final pool = await Store.instance.dailyPool();
    Quote? random = _random;
    if (random != null) {
      // обновить отметку «избранное» у случайной цитаты
      random = await Store.instance.quote(random.id);
    }
    if (!mounted) return;
    setState(() {
      _ordered = Daily.order(pool);
      _random = random;
      _loading = false;
    });
  }

  DateTime get _day {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + _offset);
  }

  void _shift(int d) => setState(() {
        _offset += d;
        _random = null;
      });

  void _pickRandom() {
    if (_ordered.isEmpty) return;
    setState(() => _random = _ordered[_rnd.nextInt(_ordered.length)]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    final quote = _random ?? Daily.forDay(_ordered, _day);
    if (quote == null) {
      return const EmptyHint(
          icon: Icons.menu_book_outlined,
          text: 'Нет цитат. Включите источники или добавьте свои '
              'на вкладке «Источники».');
    }
    final dayLabel = _random != null
        ? 'Случайное слово'
        : _offset == 0
            ? 'Сегодня'
            : _offset == -1
                ? 'Вчера'
                : _offset == 1
                    ? 'Завтра'
                    : formatWeekday(_day);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v > 300) _shift(-1);
        if (v < -300) _shift(1);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(children: [
            IconButton(
              tooltip: 'Предыдущий день',
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(children: [
                Text(dayLabel.toUpperCase(),
                    style: TextStyle(
                        letterSpacing: 2,
                        fontSize: 12.5,
                        color: scheme.primary,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${formatDate(_day)}, ${formatWeekday(_day)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15)),
                Text(formatOldStyle(_day),
                    style: TextStyle(
                        fontSize: 12.5, color: scheme.onSurfaceVariant)),
              ]),
            ),
            IconButton(
              tooltip: 'Следующий день',
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
          const SizedBox(height: 10),
          _ChurchDay(day: _day),
          const SizedBox(height: 10),
          Card(
            child: Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: scheme.secondary.withValues(alpha: 0.55), width: 1),
              ),
              child: Column(children: [
                const Ornament(),
                const SizedBox(height: 22),
                QuoteText(quote: quote),
                const SizedBox(height: 18),
                const Ornament(width: 120),
                const SizedBox(height: 6),
                QuoteActions(quote: quote, onChanged: _reload),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickRandom,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Ещё слово'),
              ),
              if (_offset != 0 || _random != null)
                TextButton.icon(
                  onPressed: () => setState(() {
                    _offset = 0;
                    _random = null;
                  }),
                  icon: const Icon(Icons.today_outlined),
                  label: const Text('К сегодняшнему'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'В подборке ${pluralQuotes(_ordered.length)}. Каждый день — новая, '
            'пока не будут прочитаны все.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12.5,
                fontFamily: uiFont,
                color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}


String _daysWord(int n) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return '$n день';
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return '$n дня';
  return '$n дней';
}

/// Церковный календарь на выбранный день: праздники, пост и ближайшие даты.
class _ChurchDay extends StatelessWidget {
  final DateTime day;
  const _ChurchDay({required this.day});

  static const _rankColor = <int, Color>{
    3: Color(0xFFB3261E),
    2: Color(0xFFB8860B),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final info = OrthoCalendar.info(day);
    final muted = TextStyle(
        fontFamily: uiFont, fontSize: 13, color: scheme.onSurfaceVariant);
    final children = <Widget>[];

    for (final f in info.feasts) {
      final color = _rankColor[f.rank] ?? scheme.onSurface;
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Icon(
                f.rank >= 3
                    ? Icons.star
                    : f.rank == 2
                        ? Icons.star_border
                        : f.rank == 0
                            ? Icons.local_florist_outlined
                            : Icons.brightness_low,
                size: 16,
                color: color),
          ),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: f.name,
                  style: TextStyle(
                      fontSize: 15.5,
                      height: 1.25,
                      fontWeight:
                          f.rank >= 2 ? FontWeight.w700 : FontWeight.w400,
                      color: f.rank >= 2 ? color : scheme.onSurface)),
              if (f.kind.isNotEmpty)
                TextSpan(text: '  ·  ${f.kind}', style: muted),
            ])),
          ),
        ]),
      ));
    }
    final fast = info.fast;
    if (fast != null) {
      children.add(Padding(
        padding: EdgeInsets.only(top: info.feasts.isEmpty ? 0 : 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Icon(fast.free ? Icons.celebration_outlined : Icons.eco_outlined,
                size: 16, color: scheme.primary),
          ),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: fast.title,
                  style: const TextStyle(
                      fontFamily: uiFont,
                      fontSize: 14,
                      fontWeight: FontWeight.w600)),
              TextSpan(text: '. ${fast.rule}', style: muted),
            ])),
          ),
        ]),
      ));
    }
    if (children.isEmpty) {
      children.add(Text('Будний день без особых церковных празднеств.', style: muted));
    }

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showUpcoming(context, day),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.church_outlined, size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text('ЦЕРКОВНЫЙ КАЛЕНДАРЬ',
                    style: TextStyle(
                        fontFamily: uiFont,
                        letterSpacing: 1.4,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary)),
              ),
              Text('Ближайшие', style: muted.copyWith(fontSize: 12)),
              Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
            ]),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      ),
    );
  }

  static void _showUpcoming(BuildContext context, DateTime from) {
    final list = OrthoCalendar.upcoming(from, minRank: 2, days: 400, limit: 14);
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text('Ближайшие праздники',
                style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('Двунадесятые и великие, а также Пасха.',
                style: TextStyle(
                    fontFamily: uiFont,
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            for (final e in list)
              for (final f in e.feasts.where((f) => f.rank >= 2))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(f.rank >= 3 ? Icons.star : Icons.star_border,
                      color: _rankColor[f.rank]),
                  title: Text(f.name),
                  subtitle: Text(
                      '${formatDate(e.day)}, ${formatWeekday(e.day)} · '
                      '${formatOldStyle(e.day)} · '
                      'через ${_daysWord(DateTime(e.day.year, e.day.month, e.day.day).difference(DateTime(from.year, from.month, from.day)).inDays)}'),
                ),
          ],
        ),
      ),
    );
  }
}
