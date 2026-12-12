import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'native.dart';
import 'names.dart';
import 'prayers_seed.dart';
import 'temples_seed.dart';

/// Источник высказываний: книга, сайт или своя подборка.
class Source {
  final int id;
  final String name;
  final String url;
  final String note;
  final bool enabled;
  final bool builtin;
  final int count;

  const Source({
    required this.id,
    required this.name,
    required this.url,
    required this.note,
    required this.enabled,
    required this.builtin,
    this.count = 0,
  });

  factory Source.fromRow(Map<String, Object?> r) => Source(
        id: r['id'] as int,
        name: (r['name'] as String?) ?? '',
        url: (r['url'] as String?) ?? '',
        note: (r['note'] as String?) ?? '',
        enabled: (r['enabled'] as int? ?? 1) == 1,
        builtin: (r['builtin'] as int? ?? 0) == 1,
        count: (r['cnt'] as int?) ?? 0,
      );
}

/// Одно высказывание.
class Quote {
  final int id;
  final String text;
  final String author;
  final int sourceId;
  final String sourceName;
  final String sourceUrl;
  final bool favorite;
  final bool builtin;

  const Quote({
    required this.id,
    required this.text,
    required this.author,
    required this.sourceId,
    required this.sourceName,
    required this.sourceUrl,
    required this.favorite,
    required this.builtin,
  });

  factory Quote.fromRow(Map<String, Object?> r) => Quote(
        id: r['id'] as int,
        text: (r['text'] as String?) ?? '',
        author: (r['author'] as String?) ?? '',
        sourceId: (r['source_id'] as int?) ?? 0,
        sourceName: (r['source_name'] as String?) ?? '',
        sourceUrl: (r['source_url'] as String?) ?? '',
        favorite: (r['favorite'] as int? ?? 0) == 1,
        builtin: (r['builtin'] as int? ?? 0) == 1,
      );

  /// Текст для «Поделиться» и «Копировать».
  String get shareText {
    final b = StringBuffer('«$text»');
    if (author.isNotEmpty) b.write('\n— $author');
    return b.toString();
  }
}

/// Картинка или аудио, прикреплённые к молитве.
class Attachment {
  final int id;
  final String kind; // image | audio
  final String file; // имя файла в папке media
  final String name; // как показывать
  const Attachment(
      {this.id = 0, required this.kind, required this.file, required this.name});

  String get path => p.join(Store.instance.mediaDir, file);

  Attachment rename(String n) =>
      Attachment(id: id, kind: kind, file: file, name: n);
}

class Prayer {
  final int id;
  final String title;
  final String text;
  final bool favorite;
  final Attachment? icon; // главная икона — сверху и в списке
  final List<Attachment> images; // иконы и картинки под текстом
  final List<Attachment> audios;

  const Prayer({
    required this.id,
    required this.title,
    required this.text,
    required this.favorite,
    this.icon,
    this.images = const [],
    this.audios = const [],
  });

  /// Картинка для списка: главная икона, иначе первая картинка.
  Attachment? get thumb => icon ?? (images.isEmpty ? null : images.first);

  String get shareText => '$title\n\n$text';
}

/// Монастырь или храм, где можно подать записки.
class Temple {
  final int id;
  final String name, place, url, note;
  final bool pinned;
  const Temple({
    required this.id,
    required this.name,
    required this.place,
    required this.url,
    required this.note,
    required this.pinned,
  });

  factory Temple.fromRow(Map<String, Object?> r) => Temple(
        id: r['id'] as int,
        name: (r['name'] as String?) ?? '',
        place: (r['place'] as String?) ?? '',
        url: (r['url'] as String?) ?? '',
        note: (r['note'] as String?) ?? '',
        pinned: (r['pinned'] as int? ?? 0) == 1,
      );
}

/// Записка: список имён о здравии (kind = health) или об упокоении (repose).
class NameList {
  final int id;
  final String kind;
  final String title;
  final List<PersonName> names;
  const NameList(
      {required this.id,
      required this.kind,
      required this.title,
      this.names = const []});

  bool get repose => kind == 'repose';
  String get heading => repose ? 'Об упокоении' : 'О здравии';

  /// Имена, как в записке. column — каждое с новой строки, иначе через запятую.
  String namesText({bool column = true}) =>
      names.map((n) => n.noteForm).join(column ? '\n' : ', ');

  /// Вся записка с заголовком — для «Поделиться».
  String noteText() => '$heading\n\n${namesText()}';
}

class PersonName {
  final int id;
  final String name; // как ввели: Михаил
  final bool female;
  final String mark; // ключ пометки: sick, infant…
  final String form; // своё написание для записки; '' — составить само

  const PersonName({
    this.id = 0,
    required this.name,
    required this.female,
    this.mark = '',
    this.form = '',
  });

  factory PersonName.fromRow(Map<String, Object?> r) => PersonName(
        id: r['id'] as int,
        name: (r['name'] as String?) ?? '',
        female: (r['female'] as int? ?? 0) == 1,
        mark: (r['mark'] as String?) ?? '',
        form: (r['form'] as String?) ?? '',
      );

  /// Как писать в записке: «болящей Марии», «младенца Иоанна».
  String get autoForm {
    final m = markFor(mark).gen(female);
    final g = genitive(name, female);
    return m.isEmpty ? g : '$m $g';
  }

  String get noteForm => form.trim().isNotEmpty ? form.trim() : autoForm;
}

/// Всё хранение приложения: SQLite-база с источниками, цитатами и настройками.
/// Любое изменение оповещает слушателей, чтобы экраны перерисовались.
class Store extends ChangeNotifier {
  Store._();
  static final Store instance = Store._();

  late Database _db;
  final Map<String, String> _settings = {};

  /// Полный путь к файлу базы (для резервной копии).
  String dbPath = '';

  /// Папка с картинками и аудио молитв.
  String mediaDir = '';

  /// Версия встроенной подборки. Если в новой версии приложения в
  /// assets/data/quotes.json добавятся цитаты — увеличить здесь и там.
  static const _seedVersion = 1;

  Future<void> open() async {
    _settings.clear();
    dbPath = p.join(await getDatabasesPath(), 'slovo.db');
    _db = await openDatabase(
      dbPath,
      version: 3,
      onUpgrade: (db, from, to) async {
        if (from < 2) await _createPrayerTables(db);
        if (from < 3) await _createTrebyTables(db);
      },
      onCreate: (db, v) async {
        await _createPrayerTables(db);
        await _createTrebyTables(db);
        await db.execute('''
          CREATE TABLE sources(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            skey TEXT,
            name TEXT NOT NULL,
            url TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            enabled INTEGER NOT NULL DEFAULT 1,
            builtin INTEGER NOT NULL DEFAULT 0,
            created INTEGER NOT NULL DEFAULT 0
          )''');
        await db.execute('''
          CREATE TABLE quotes(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            text TEXT NOT NULL,
            author TEXT NOT NULL DEFAULT '',
            source_id INTEGER NOT NULL,
            favorite INTEGER NOT NULL DEFAULT 0,
            builtin INTEGER NOT NULL DEFAULT 0,
            created INTEGER NOT NULL DEFAULT 0
          )''');
        await db.execute(
            'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute('CREATE INDEX q_src ON quotes(source_id)');
      },
    );
    for (final r in await _db.query('settings')) {
      _settings[r['key'] as String] = r['value'] as String;
    }
    await _seedIfNeeded();
    await _seedPrayers();
    await _seedTreby();
    mediaDir = await Native.mediaDir();
    await _cleanMedia();
    notifyListeners();
  }

  /// Закрыть базу (перед сохранением или восстановлением копии).
  Future<void> close() => _db.close();

  static Future<void> _createPrayerTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS prayers(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        text TEXT NOT NULL DEFAULT '',
        favorite INTEGER NOT NULL DEFAULT 0,
        builtin INTEGER NOT NULL DEFAULT 0,
        sort INTEGER NOT NULL DEFAULT 0,
        created INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS attachments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        prayer_id INTEGER NOT NULL,
        kind TEXT NOT NULL,
        file TEXT NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        sort INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS a_prayer ON attachments(prayer_id)');
  }

  static Future<void> _createTrebyTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS temples(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        place TEXT NOT NULL DEFAULT '',
        url TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        pinned INTEGER NOT NULL DEFAULT 0,
        builtin INTEGER NOT NULL DEFAULT 0,
        sort INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS name_lists(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        sort INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS names(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        list_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        female INTEGER NOT NULL DEFAULT 0,
        mark TEXT NOT NULL DEFAULT '',
        form TEXT NOT NULL DEFAULT '',
        sort INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS n_list ON names(list_id)');
  }

  Future<void> _seedTreby() async {
    await _seedTreby1();
    if ((int.tryParse(setting('temples_v')) ?? 1) >= 2) return;
    // Вторая партия монастырей: добавить те, чьих адресов ещё нет.
    final have = {
      for (final r in await _db.query('temples', columns: ['url']))
        _urlKey(r['url'] as String),
    };
    await _db.update('temples', {'url': 'https://visotskymonastir.ru/treby/'},
        where: 'url = ?', whereArgs: ['http://visotskymonastir.ru/rites3.php']);
    final mx = await _db.rawQuery('SELECT MAX(sort) AS m FROM temples');
    var i = ((mx.first['m'] as int?) ?? -1) + 1;
    final batch = _db.batch();
    for (final (name, place, url, note) in templeSeed2) {
      if (have.contains(_urlKey(url))) continue;
      batch.insert('temples', {
        'name': name,
        'place': place,
        'url': url,
        'note': note,
        'builtin': 1,
        'sort': i++,
      });
    }
    await batch.commit(noResult: true);
    await setSetting('temples_v', '2');
  }

  static String _urlKey(String u) => u
      .toLowerCase()
      .replaceFirst(RegExp(r'^https?://(www\.)?'), '')
      .replaceFirst(RegExp(r'/+$'), '');

  Future<void> _seedTreby1() async {
    if (setting('treby_seed') == '1') return;
    final batch = _db.batch();
    var i = 0;
    for (final (name, place, url, note) in templeSeed) {
      batch.insert('temples', {
        'name': name,
        'place': place,
        'url': url,
        'note': note,
        'builtin': 1,
        'sort': i++,
      });
    }
    batch.insert('name_lists', {'kind': 'health', 'title': 'О здравии', 'sort': 0});
    batch.insert(
        'name_lists', {'kind': 'repose', 'title': 'Об упокоении', 'sort': 1});
    await batch.commit(noResult: true);
    await setSetting('treby_seed', '1');
  }

  // ---------- Требы: монастыри ----------

  Future<List<Temple>> temples() async {
    final rows =
        await _db.query('temples', orderBy: 'pinned DESC, sort, id');
    return rows.map(Temple.fromRow).toList();
  }

  Future<int> saveTemple(
      {int? id,
      required String name,
      required String place,
      required String url,
      required String note}) async {
    var u = url.trim();
    if (u.isNotEmpty && !u.contains('://')) u = 'https://$u';
    final data = {
      'name': name.trim(),
      'place': place.trim(),
      'url': u,
      'note': note.trim(),
    };
    int rid;
    if (id == null) {
      final mx = await _db.rawQuery('SELECT MAX(sort) AS m FROM temples');
      rid = await _db.insert(
          'temples', {...data, 'sort': ((mx.first['m'] as int?) ?? -1) + 1});
    } else {
      rid = id;
      await _db.update('temples', data, where: 'id = ?', whereArgs: [id]);
    }
    notifyListeners();
    return rid;
  }

  Future<void> setTemplePinned(int id, bool on) async {
    await _db.update('temples', {'pinned': on ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<void> deleteTemple(int id) async {
    await _db.delete('temples', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  // ---------- Требы: записки ----------

  Future<List<NameList>> nameLists() async {
    final lists = await _db.query('name_lists', orderBy: 'sort, id');
    final names = await _db.query('names', orderBy: 'sort, id');
    final by = <int, List<PersonName>>{};
    for (final r in names) {
      by.putIfAbsent(r['list_id'] as int, () => []).add(PersonName.fromRow(r));
    }
    return [
      for (final l in lists)
        NameList(
          id: l['id'] as int,
          kind: l['kind'] as String,
          title: l['title'] as String,
          names: by[l['id'] as int] ?? const [],
        ),
    ];
  }

  Future<NameList?> nameList(int id) async =>
      (await nameLists()).where((l) => l.id == id).firstOrNull;

  Future<int> saveNameList({int? id, required String kind, required String title}) async {
    int rid;
    if (id == null) {
      final mx = await _db.rawQuery('SELECT MAX(sort) AS m FROM name_lists');
      rid = await _db.insert('name_lists', {
        'kind': kind,
        'title': title.trim(),
        'sort': ((mx.first['m'] as int?) ?? -1) + 1,
      });
    } else {
      rid = id;
      await _db.update('name_lists', {'kind': kind, 'title': title.trim()},
          where: 'id = ?', whereArgs: [id]);
    }
    notifyListeners();
    return rid;
  }

  Future<void> deleteNameList(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('names', where: 'list_id = ?', whereArgs: [id]);
      await txn.delete('name_lists', where: 'id = ?', whereArgs: [id]);
    });
    notifyListeners();
  }

  Future<void> saveName(int listId, PersonName n) async {
    final data = {
      'list_id': listId,
      'name': capitalize(n.name),
      'female': n.female ? 1 : 0,
      'mark': n.mark,
      'form': n.form.trim(),
    };
    if (n.id == 0) {
      final mx = await _db.rawQuery(
          'SELECT MAX(sort) AS m FROM names WHERE list_id = ?', [listId]);
      await _db.insert(
          'names', {...data, 'sort': ((mx.first['m'] as int?) ?? -1) + 1});
    } else {
      await _db.update('names', data, where: 'id = ?', whereArgs: [n.id]);
    }
    notifyListeners();
  }

  /// Добавить разобранные из текста имена. Если [listId] не задан —
  /// в первую записку нужного вида (или в новую).
  Future<int> importNames(ParsedNote note, {int? listId}) async {
    var added = 0;
    Future<void> put(String kind, List<PersonDraft> items) async {
      if (items.isEmpty) return;
      var id = listId;
      if (id == null) {
        final rows = await _db.query('name_lists',
            columns: ['id'],
            where: 'kind = ?',
            whereArgs: [kind],
            orderBy: 'sort, id',
            limit: 1);
        id = rows.isNotEmpty
            ? rows.first['id'] as int
            : await saveNameList(
                kind: kind,
                title: kind == 'repose' ? 'Об упокоении' : 'О здравии');
      }
      for (final d in items) {
        await saveName(
            id,
            PersonName(
                name: d.name, female: d.female, mark: d.mark, form: d.form));
        added++;
      }
    }

    await put('health', note.health);
    await put('repose', note.repose);
    return added;
  }

  Future<void> deleteName(int id) async {
    await _db.delete('names', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<void> reorderNames(List<int> ids) async {
    final batch = _db.batch();
    for (var i = 0; i < ids.length; i++) {
      batch.update('names', {'sort': i}, where: 'id = ?', whereArgs: [ids[i]]);
    }
    await batch.commit(noResult: true);
    notifyListeners();
  }

  Future<void> _seedPrayers() async {
    if (setting('prayers_seed') == '1') return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = _db.batch();
    var i = 0;
    for (final (title, text) in prayerSeed) {
      batch.insert('prayers', {
        'title': title,
        'text': text,
        'builtin': 1,
        'sort': i++,
        'created': now,
      });
    }
    await batch.commit(noResult: true);
    await setSetting('prayers_seed', '1');
  }

  /// Удалить из папки media файлы, которые ни к чему не прикреплены
  /// (например, выбранные, но не сохранённые).
  Future<void> _cleanMedia() async {
    if (mediaDir.isEmpty) return;
    try {
      final used = {
        for (final r in await _db.query('attachments', columns: ['file']))
          r['file'] as String,
      };
      for (final f in Directory(mediaDir).listSync().whereType<File>()) {
        if (!used.contains(p.basename(f.path))) f.deleteSync();
      }
    } catch (_) {}
  }

  // ---------- Молитвы ----------

  Future<List<Prayer>> prayers({String search = ''}) async {
    final rows = await _db.query('prayers', orderBy: 'sort, id');
    final att = await _db.query('attachments', orderBy: 'sort, id');
    final byPrayer = <int, List<Attachment>>{};
    for (final a in att) {
      byPrayer.putIfAbsent(a['prayer_id'] as int, () => []).add(Attachment(
            id: a['id'] as int,
            kind: a['kind'] as String,
            file: a['file'] as String,
            name: (a['name'] as String?) ?? '',
          ));
    }
    var list = [
      for (final r in rows)
        _prayerFrom(r, byPrayer[r['id'] as int] ?? const []),
    ];
    final needle = search.trim().toLowerCase();
    if (needle.isNotEmpty) {
      list = list
          .where((x) =>
              x.title.toLowerCase().contains(needle) ||
              x.text.toLowerCase().contains(needle))
          .toList();
    }
    return list;
  }

  Prayer _prayerFrom(Map<String, Object?> r, List<Attachment> att) => Prayer(
        id: r['id'] as int,
        title: (r['title'] as String?) ?? '',
        text: (r['text'] as String?) ?? '',
        favorite: (r['favorite'] as int? ?? 0) == 1,
        icon: att.where((a) => a.kind == 'icon').firstOrNull,
        images: att.where((a) => a.kind == 'image').toList(),
        audios: att.where((a) => a.kind == 'audio').toList(),
      );

  Future<Prayer?> prayer(int id) async {
    final rows =
        await _db.query('prayers', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final att = await _db.query('attachments',
        where: 'prayer_id = ?', whereArgs: [id], orderBy: 'sort, id');
    return _prayerFrom(rows.first, [
      for (final a in att)
        Attachment(
          id: a['id'] as int,
          kind: a['kind'] as String,
          file: a['file'] as String,
          name: (a['name'] as String?) ?? '',
        ),
    ]);
  }

  /// Сохранить молитву со всеми вложениями. Файлы, которые были
  /// прикреплены раньше, а теперь убраны, удаляются с телефона.
  Future<int> savePrayer({
    int? id,
    required String title,
    required String text,
    required List<Attachment> attachments,
  }) async {
    final oldFiles = <String>{};
    late int pid;
    await _db.transaction((txn) async {
      if (id == null) {
        final mx = await txn.rawQuery('SELECT MAX(sort) AS m FROM prayers');
        final sort = ((mx.first['m'] as int?) ?? -1) + 1;
        pid = await txn.insert('prayers', {
          'title': title.trim(),
          'text': text.trim(),
          'sort': sort,
          'created': DateTime.now().millisecondsSinceEpoch,
        });
      } else {
        pid = id;
        await txn.update(
            'prayers', {'title': title.trim(), 'text': text.trim()},
            where: 'id = ?', whereArgs: [id]);
        for (final r in await txn.query('attachments',
            columns: ['file'], where: 'prayer_id = ?', whereArgs: [id])) {
          oldFiles.add(r['file'] as String);
        }
        await txn.delete('attachments', where: 'prayer_id = ?', whereArgs: [id]);
      }
      var i = 0;
      for (final a in attachments) {
        await txn.insert('attachments', {
          'prayer_id': pid,
          'kind': a.kind,
          'file': a.file,
          'name': a.name,
          'sort': i++,
        });
      }
    });
    oldFiles.removeAll(attachments.map((a) => a.file));
    deleteMediaFiles(oldFiles);
    notifyListeners();
    return pid;
  }

  /// Добавить молитвы из копии старого «Молитвослова».
  /// Совпадающие (по названию или началу текста) не дублируются:
  /// к ним только добавляются иконы и аудио, которых не было.
  /// Возвращает (добавлено, дополнено).
  Future<(int, int)> importMolitvoslov(
      String json, Map<String, String> files) async {
    final data = jsonDecode(json) as Map<String, dynamic>;
    final list = (data['prayers'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList()
      ..sort((a, b) =>
          ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
    String key(String s) => s
        .replaceAll('\u0301', '')
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z]'), '');
    final existing = await prayers();
    var added = 0, merged = 0;
    final used = <String>{};
    for (final m in list) {
      final title = '${m['title'] ?? ''}'.trim();
      final text = '${m['text'] ?? ''}'.trim();
      if (title.isEmpty && text.isEmpty) continue;
      List<Attachment> att(String field, String kind) => [
            for (final n in (m[field] as List? ?? const []))
              if (files['$n'] != null)
                Attachment(kind: kind, file: files['$n']!, name: _audioName(title, '$n')),
          ];
      final icon = m['iconName'] != null && files['${m['iconName']}'] != null
          ? [Attachment(kind: 'icon', file: files['${m['iconName']}']!, name: '')]
          : <Attachment>[];
      final images = att('imageNames', 'image');
      final audios = att('audioNames', 'audio');
      used.addAll([...icon, ...images, ...audios].map((a) => a.file));

      final tk = key(title), xk = key(text);
      final same = existing.where((p) =>
          (tk.isNotEmpty && key(p.title) == tk) ||
          (xk.length >= 40 &&
              key(p.text).length >= 40 &&
              key(p.text).substring(0, 40) == xk.substring(0, 40)));
      if (same.isNotEmpty) {
        final p = same.first;
        final newAtt = [
          if (p.icon != null) p.icon! else ...icon,
          ...p.images,
          ...images,
          ...p.audios,
          ...audios,
        ];
        // Иконы прежней молитвы, если у неё уже была своя, не нужны.
        if (p.icon != null) deleteMediaFiles(icon.map((a) => a.file));
        await savePrayer(
            id: p.id,
            title: p.title,
            text: p.text.trim().isEmpty ? text : p.text,
            attachments: newAtt);
        if (m['favorite'] == true && !p.favorite) {
          await setPrayerFavorite(p.id, true);
        }
        merged++;
      } else {
        final id = await savePrayer(
            title: title.isEmpty ? 'Молитва' : title,
            text: text,
            attachments: [...icon, ...images, ...audios]);
        if (m['favorite'] == true) await setPrayerFavorite(id, true);
        added++;
      }
    }
    // Файлы из копии, которые ни к чему не прикрепились, — удалить.
    deleteMediaFiles(files.values.where((f) => !used.contains(f)));
    return (added, merged);
  }

  static String _audioName(String title, String file) {
    final t = title.trim();
    return t.isEmpty ? 'Аудио' : t;
  }

  Future<void> deletePrayer(int id) async {
    final files = [
      for (final r in await _db.query('attachments',
          columns: ['file'], where: 'prayer_id = ?', whereArgs: [id]))
        r['file'] as String,
    ];
    await _db.transaction((txn) async {
      await txn.delete('attachments', where: 'prayer_id = ?', whereArgs: [id]);
      await txn.delete('prayers', where: 'id = ?', whereArgs: [id]);
    });
    deleteMediaFiles(files);
    notifyListeners();
  }

  Future<void> setPrayerFavorite(int id, bool fav) async {
    await _db.update('prayers', {'favorite': fav ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  /// Новый порядок молитв (id сверху вниз).
  Future<void> reorderPrayers(List<int> ids) async {
    final batch = _db.batch();
    for (var i = 0; i < ids.length; i++) {
      batch.update('prayers', {'sort': i}, where: 'id = ?', whereArgs: [ids[i]]);
    }
    await batch.commit(noResult: true);
    notifyListeners();
  }

  Future<int> prayerCount() async {
    final r = await _db.rawQuery('SELECT COUNT(*) AS c FROM prayers');
    return (r.first['c'] as int?) ?? 0;
  }

  void deleteMediaFiles(Iterable<String> files) {
    for (final f in files) {
      try {
        final file = File(p.join(mediaDir, f));
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _seedIfNeeded() async {
    final have = int.tryParse(_settings['seed_version'] ?? '') ?? 0;
    if (have >= _seedVersion) return;
    final raw = await rootBundle.loadString('assets/data/quotes.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final ids = <String, int>{};
      for (final s in (data['sources'] as List)) {
        final m = s as Map<String, dynamic>;
        final key = m['k'] as String;
        final found = await txn.query('sources',
            columns: ['id'], where: 'skey = ?', whereArgs: [key], limit: 1);
        if (found.isNotEmpty) {
          ids[key] = found.first['id'] as int;
        } else {
          ids[key] = await txn.insert('sources', {
            'skey': key,
            'name': m['n'] ?? '',
            'url': m['u'] ?? '',
            'note': m['d'] ?? '',
            'enabled': 1,
            'builtin': 1,
            'created': now,
          });
        }
      }
      // Уже имеющиеся встроенные цитаты не дублируем.
      final existing = <String>{};
      for (final r in await txn
          .query('quotes', columns: ['text'], where: 'builtin = 1')) {
        existing.add(r['text'] as String);
      }
      final batch = txn.batch();
      for (final q in (data['quotes'] as List)) {
        final m = q as Map<String, dynamic>;
        final text = m['t'] as String;
        if (existing.contains(text)) continue;
        batch.insert('quotes', {
          'text': text,
          'author': m['a'] ?? '',
          'source_id': ids[m['s']] ?? 0,
          'builtin': 1,
          'created': now,
        });
      }
      await batch.commit(noResult: true);
    });
    await setSetting('seed_version', '$_seedVersion');
  }

  // ---------- Настройки ----------

  String setting(String key, [String def = '']) => _settings[key] ?? def;

  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
    await _db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  // ---------- Цитаты ----------

  static const _quoteSelect = '''
    SELECT q.id, q.text, q.author, q.source_id, q.favorite, q.builtin,
           s.name AS source_name, s.url AS source_url
    FROM quotes q LEFT JOIN sources s ON s.id = q.source_id''';

  /// Цитаты, участвующие в «слове дня»: из включённых источников.
  /// Порядок — по id, чтобы перемешивание было воспроизводимым.
  Future<List<Quote>> dailyPool() async {
    final rows = await _db.rawQuery(
        '$_quoteSelect WHERE s.enabled = 1 ORDER BY q.id');
    return rows.map(Quote.fromRow).toList();
  }

  Future<List<Quote>> search({
    String text = '',
    bool favoritesOnly = false,
    int? sourceId,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (favoritesOnly) where.add('q.favorite = 1');
    if (sourceId != null) {
      where.add('q.source_id = ?');
      args.add(sourceId);
    }
    final rows = await _db.rawQuery(
      '$_quoteSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} '
      'ORDER BY q.author COLLATE NOCASE, q.id',
      args,
    );
    var list = rows.map(Quote.fromRow).toList();
    final needle = text.trim().toLowerCase();
    if (needle.isNotEmpty) {
      // SQLite LOWER() не умеет кириллицу, поэтому фильтруем в Dart.
      list = list
          .where((q) =>
              q.text.toLowerCase().contains(needle) ||
              q.author.toLowerCase().contains(needle))
          .toList();
    }
    return list;
  }

  Future<Quote?> quote(int id) async {
    final rows =
        await _db.rawQuery('$_quoteSelect WHERE q.id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : Quote.fromRow(rows.first);
  }

  Future<void> setFavorite(int id, bool fav) async {
    await _db.update('quotes', {'favorite': fav ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<int> addQuote(String text, String author, int sourceId) async {
    final id = await _db.insert('quotes', {
      'text': text.trim(),
      'author': author.trim(),
      'source_id': sourceId,
      'builtin': 0,
      'created': DateTime.now().millisecondsSinceEpoch,
    });
    notifyListeners();
    return id;
  }

  Future<int> addQuotes(List<(String, String)> items, int sourceId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = _db.batch();
    for (final (text, author) in items) {
      batch.insert('quotes', {
        'text': text.trim(),
        'author': author.trim(),
        'source_id': sourceId,
        'builtin': 0,
        'created': now,
      });
    }
    await batch.commit(noResult: true);
    notifyListeners();
    return items.length;
  }

  Future<void> updateQuote(int id, String text, String author) async {
    await _db.update('quotes', {'text': text.trim(), 'author': author.trim()},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<void> deleteQuote(int id) async {
    await _db.delete('quotes', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<List<String>> authors() async {
    final rows = await _db.rawQuery(
        "SELECT DISTINCT author FROM quotes WHERE author <> '' "
        'ORDER BY author COLLATE NOCASE');
    return rows.map((r) => r['author'] as String).toList();
  }

  Future<int> quoteCount() async {
    final r = await _db.rawQuery('SELECT COUNT(*) AS c FROM quotes');
    return (r.first['c'] as int?) ?? 0;
  }

  // ---------- Источники ----------

  Future<List<Source>> sources() async {
    final rows = await _db.rawQuery('''
      SELECT s.*, (SELECT COUNT(*) FROM quotes q WHERE q.source_id = s.id) AS cnt
      FROM sources s
      ORDER BY s.builtin ASC, cnt DESC, s.name COLLATE NOCASE''');
    return rows.map(Source.fromRow).toList();
  }

  Future<Source?> source(int id) async {
    final rows = await _db.rawQuery('''
      SELECT s.*, (SELECT COUNT(*) FROM quotes q WHERE q.source_id = s.id) AS cnt
      FROM sources s WHERE s.id = ? LIMIT 1''', [id]);
    return rows.isEmpty ? null : Source.fromRow(rows.first);
  }

  Future<int> addSource(String name, String url, String note) async {
    final id = await _db.insert('sources', {
      'name': name.trim(),
      'url': url.trim(),
      'note': note.trim(),
      'enabled': 1,
      'builtin': 0,
      'created': DateTime.now().millisecondsSinceEpoch,
    });
    notifyListeners();
    return id;
  }

  Future<void> updateSource(int id, String name, String url, String note) async {
    await _db.update(
        'sources', {'name': name.trim(), 'url': url.trim(), 'note': note.trim()},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<void> setSourceEnabled(int id, bool on) async {
    await _db.update('sources', {'enabled': on ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  /// Удаляет источник вместе с его цитатами.
  Future<void> deleteSource(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('quotes', where: 'source_id = ?', whereArgs: [id]);
      await txn.delete('sources', where: 'id = ?', whereArgs: [id]);
    });
    notifyListeners();
  }

  /// «Мои цитаты» — источник по умолчанию для добавленного вручную.
  Future<int> myQuotesSourceId() async {
    final rows = await _db.query('sources',
        columns: ['id'], where: 'skey = ?', whereArgs: ['mine'], limit: 1);
    if (rows.isNotEmpty) return rows.first['id'] as int;
    final id = await _db.insert('sources', {
      'skey': 'mine',
      'name': 'Мои цитаты',
      'url': '',
      'note': 'Добавленные вручную',
      'enabled': 1,
      'builtin': 0,
      'created': DateTime.now().millisecondsSinceEpoch,
    });
    notifyListeners();
    return id;
  }
}
