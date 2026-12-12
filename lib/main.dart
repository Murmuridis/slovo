import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'native.dart';
import 'screens/edit.dart';
import 'screens/prayers.dart';
import 'screens/quotes.dart';
import 'screens/settings.dart';
import 'screens/sources.dart';
import 'screens/treby.dart';
import 'screens/today.dart';
import 'store.dart';
import 'updater.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.instance.open();
  Store.instance.addListener(Reminder.syncSoon);
  Reminder.sync();
  runApp(const SlovoApp());
}

class SlovoApp extends StatelessWidget {
  const SlovoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Store.instance,
      builder: (context, _) {
        final mode = switch (Store.instance.setting('theme', 'system')) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        };
        return MaterialApp(
          title: 'Мой свет',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: mode,
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const HomeScreen(),
        );
      },
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;

  static const _titles = [
    'Мой свет',
    'Все цитаты',
    'Молитвы',
    'Требы',
    'Источники',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Раз в сутки тихо проверяем, не вышла ли новая версия.
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) Updater.checkAndPrompt(context, silent: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Наступил новый день или приложение долго не открывали —
      // обновить «слово дня» и расписание напоминаний.
      setState(() {});
      Reminder.sync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_tab) {
      0 => const TodayScreen(),
      1 => const QuotesScreen(key: ValueKey('all')),
      2 => const PrayersScreen(),
      3 => const TrebyScreen(),
      _ => const SourcesScreen(),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        leadingWidth: 48,
        leading: const Center(child: CrossMark(size: 24)),
        actions: [
          const RadioVeraButton(),
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: body,
      floatingActionButton: switch (_tab) {
        1 => FloatingActionButton(
            tooltip: 'Добавить цитату',
            onPressed: () => editQuote(context),
            child: const Icon(Icons.add),
          ),
        2 => FloatingActionButton(
            tooltip: 'Новая молитва',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PrayerEditScreen())),
            child: const Icon(Icons.add),
          ),
        4 => FloatingActionButton.extended(
            onPressed: () async {
              final id = await editSource(context);
              if (id != null && context.mounted) {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SourceScreen(sourceId: id)));
              }
            },
            icon: const Icon(Icons.add_link),
            label: const Text('Источник'),
          ),
        _ => null,
      },
      bottomNavigationBar: _CompactNavBar(
        index: _tab,
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}


/// Компактное нижнее меню: значок и подпись, 52 точки в высоту
/// (стандартное меню Android занимает 80).
class _CompactNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _CompactNavBar({required this.index, required this.onTap});

  static const _items = [
    (Icons.wb_sunny_outlined, Icons.wb_sunny, 'Сегодня'),
    (Icons.menu_book_outlined, Icons.menu_book, 'Цитаты'),
    (Icons.auto_stories_outlined, Icons.auto_stories, 'Молитвы'),
    (Icons.edit_note_outlined, Icons.edit_note, 'Требы'),
    (Icons.library_books_outlined, Icons.library_books, 'Источники'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = theme.navigationBarTheme.backgroundColor ?? scheme.surface;
    return Material(
      color: bg,
      child: SafeArea(
        top: false,
        child: MediaQuery(
          // Подписи не растут вместе с системным шрифтом — иначе переносятся.
          data: MediaQuery.of(context).copyWith(
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.0),
          ),
          child: SizedBox(
            height: 52,
            child: Row(children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 48,
                          height: 26,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            color: i == index
                                ? scheme.primary.withValues(alpha: 0.16)
                                : Colors.transparent,
                          ),
                          child: Icon(
                            i == index ? _items[i].$2 : _items[i].$1,
                            size: 21,
                            color: i == index
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _items[i].$3,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            fontFamily: uiFont,
                            fontSize: 11,
                            height: 1.1,
                            fontWeight:
                                i == index ? FontWeight.w700 : FontWeight.w400,
                            color: i == index
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
