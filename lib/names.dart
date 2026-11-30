/// Имена для записок: родительный падеж, пол, пометки, церковное написание.
library;

/// Пометка перед именем: ключ → (мужской, женский) в родительном падеже
/// и подпись для выбора.
class NameMark {
  final String key;
  final String labelM, labelF; // как показывать при выборе
  final String genM, genF; // как писать в записке
  final bool health, repose;
  const NameMark(this.key, this.labelM, this.labelF, this.genM, this.genF,
      {this.health = false, this.repose = false});

  String label(bool female) => female ? labelF : labelM;
  String gen(bool female) => female ? genF : genM;
}

const nameMarks = <NameMark>[
  NameMark('', 'без пометки', 'без пометки', '', '', health: true, repose: true),
  NameMark('sick', 'болящий', 'болящая', 'болящего', 'болящей', health: true),
  NameMark('travel', 'путешествующий', 'путешествующая', 'путешествующего',
      'путешествующей',
      health: true),
  NameMark('pregnant', 'непраздная (ждёт ребёнка)', 'непраздная (ждёт ребёнка)',
      'непраздной', 'непраздной',
      health: true),
  NameMark('student', 'учащийся', 'учащаяся', 'учащегося', 'учащейся',
      health: true),
  NameMark('lost', 'заблудший', 'заблудшая', 'заблудшего', 'заблудшей',
      health: true),
  NameMark('soldier', 'воин', 'воин', 'воина', 'воина',
      health: true, repose: true),
  NameMark('infant', 'младенец (до 7 лет)', 'младенец (до 7 лет)', 'младенца',
      'младенца',
      health: true, repose: true),
  NameMark('youth', 'отрок (7–15 лет)', 'отроковица (7–15 лет)', 'отрока',
      'отроковицы',
      health: true, repose: true),
  NameMark('newly', 'новопреставленный (до 40 дней)',
      'новопреставленная (до 40 дней)', 'новопреставленного', 'новопреставленной',
      repose: true),
  NameMark('ever', 'приснопоминаемый', 'приснопоминаемая', 'приснопоминаемого',
      'приснопоминаемой',
      repose: true),
  NameMark('killed', 'убиенный', 'убиенная', 'убиенного', 'убиенной',
      repose: true),
  NameMark('priest', 'иерей', 'иерей', 'иерея', 'иерея',
      health: true, repose: true),
  NameMark('archpriest', 'протоиерей', 'протоиерей', 'протоиерея', 'протоиерея',
      health: true, repose: true),
  NameMark('deacon', 'диакон', 'диакон', 'диакона', 'диакона',
      health: true, repose: true),
  NameMark('monk', 'монах', 'монахиня', 'монаха', 'монахини',
      health: true, repose: true),
];

NameMark markFor(String key) =>
    nameMarks.firstWhere((m) => m.key == key, orElse: () => nameMarks.first);

List<NameMark> marksFor(String kind) => nameMarks
    .where((m) => kind == 'repose' ? m.repose : m.health)
    .toList();

const _maleOnA = {
  'никита', 'илья', 'илия', 'фома', 'кузьма', 'косма', 'савва', 'лука', 'иона',
  'захария', 'иеремия', 'исаия', 'софония', 'зосима', 'фока', 'сила', 'иуда',
  'варнава', 'анания', 'азария', 'вавила', 'никола',
};
const _femaleOnSoft = {'любовь', 'руфь', 'есфирь', 'агарь', 'юдифь'};

/// Угадать пол по имени (можно поправить вручную).
bool guessFemale(String name) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return false;
  if (_maleOnA.contains(n)) return false;
  if (_femaleOnSoft.contains(n)) return true;
  return n.endsWith('а') || n.endsWith('я');
}

const _genExceptions = {
  'любовь': 'Любови',
  'павел': 'Павла',
  'пётр': 'Петра',
  'петр': 'Петра',
  'лев': 'Льва',
};

/// Имя в родительном падеже: «о здравии кого?» — Михаила, Марии, Сергия.
String genitive(String name, bool female) {
  final n = name.trim();
  if (n.isEmpty) return n;
  final low = n.toLowerCase();
  final ex = _genExceptions[low];
  if (ex != null) return ex;
  final last = low[low.length - 1];
  final stem = n.substring(0, n.length - 1);
  switch (last) {
    case 'й':
      return '${stem}я';
    case 'ь':
      return female ? '${stem}и' : '${stem}я';
    case 'а':
      final prev = low.length > 1 ? low[low.length - 2] : '';
      return 'гкхжчшщ'.contains(prev) ? '${stem}и' : '${stem}ы';
    case 'я':
      return '${stem}и';
  }
  if ('еиоуюэыё'.contains(last)) return n; // не склоняется
  if (female) return n; // женские на согласный не склоняются
  return '${n}а';
}

/// Частые мирские имена → церковное написание.
const churchNames = <String, String>{
  'юрий': 'Георгий', 'егор': 'Георгий', 'иван': 'Иоанн', 'ян': 'Иоанн',
  'светлана': 'Фотиния', 'полина': 'Пелагия', 'денис': 'Дионисий',
  'оксана': 'Ксения', 'аксинья': 'Ксения', 'алёна': 'Елена', 'алена': 'Елена',
  'жанна': 'Иоанна', 'яна': 'Иоанна', 'анжелика': 'Ангелина',
  'артём': 'Артемий', 'артем': 'Артемий', 'дарина': 'Дария', 'дарья': 'Дария',
  'ульяна': 'Иулиания', 'юлиана': 'Иулиания', 'юлия': 'Иулия',
  'фёдор': 'Феодор', 'федор': 'Феодор', 'семён': 'Симеон', 'семен': 'Симеон',
  'степан': 'Стефан', 'илья': 'Илия', 'наталья': 'Наталия',
  'татьяна': 'Татиана', 'матвей': 'Матфей', 'софья': 'София',
  'сергей': 'Сергий', 'антон': 'Антоний', 'тимофей': 'Тимофей',
  'олеся': 'Александра', 'лиза': 'Елисавета', 'елизавета': 'Елисавета',
  'макар': 'Макарий', 'аркадий': 'Аркадий', 'филипп': 'Филипп',
  'эмилия': 'Емилия', 'захар': 'Захария', 'тихон': 'Тихон',
  'савелий': 'Савватий', 'евдокия': 'Евдокия', 'авдотья': 'Евдокия',
  'марфа': 'Марфа', 'прасковья': 'Параскева', 'агафья': 'Агафия',
  'алевтина': 'Алевтина', 'данила': 'Даниил', 'данил': 'Даниил',
  'никола': 'Николай', 'ефим': 'Евфимий', 'нестор': 'Нестор',
  'лукерья': 'Гликерия', 'василиса': 'Василисса', 'майя': 'Мария',
  'варвара': 'Варвара', 'стефания': 'Стефанида', 'ксения': 'Ксения',
};

/// Церковное написание, если оно отличается от введённого, иначе null.
String? churchNameFor(String name) {
  final c = churchNames[name.trim().toLowerCase()];
  if (c == null || c.toLowerCase() == name.trim().toLowerCase()) return null;
  return c;
}

String capitalize(String s) {
  final t = s.trim();
  if (t.isEmpty) return t;
  return t[0].toUpperCase() + t.substring(1);
}

/// Обратно из родительного падежа: «Михаила» → Михаил, «Марии» → Мария.
({String name, bool female}) fromGenitive(String g) {
  final n = g.trim();
  final low = n.toLowerCase();
  const ex = {
    'любови': ('Любовь', true),
    'павла': ('Павел', false),
    'петра': ('Петр', false),
    'льва': ('Лев', false),
  };
  final e = ex[low];
  if (e != null) return (name: e.$1, female: e.$2);
  String cut(int k, String add) => n.substring(0, n.length - k) + add;
  if (low.length < 3) return (name: n, female: guessFemale(n));
  if (low.endsWith('ии')) {
    final r = cut(1, 'я');
    return (name: r, female: guessFemale(r));
  }
  if (low.endsWith('ьи')) return (name: cut(1, 'я'), female: true);
  if (low.endsWith('ы')) {
    final r = cut(1, 'а');
    return (name: r, female: guessFemale(r));
  }
  if (low.endsWith('и') &&
      'гкхжчшщ'.contains(low[low.length - 2])) {
    final r = cut(1, 'а');
    return (name: r, female: guessFemale(r));
  }
  if (low.endsWith('ия') || low.endsWith('ея') || low.endsWith('ая') ||
      low.endsWith('оя') || low.endsWith('уя')) {
    return (name: cut(1, 'й'), female: false);
  }
  if (low.endsWith('я')) return (name: cut(1, 'ь'), female: false);
  if (low.endsWith('а')) return (name: cut(1, ''), female: false);
  return (name: n, female: guessFemale(n));
}

/// Разобранная из текста записка.
class ParsedNote {
  final List<PersonDraft> health = [];
  final List<PersonDraft> repose = [];
  bool get isEmpty => health.isEmpty && repose.isEmpty;
}

class PersonDraft {
  final String name;
  final bool female;
  final String mark;
  final String form; // '' — приложение напишет так же, как в тексте
  const PersonDraft(this.name, this.female, this.mark, this.form);
}

const _abbr = {
  'млад': 'infant', 'мл': 'infant', 'отр': 'youth', 'бол': 'sick',
  'болящ': 'sick', 'пут': 'travel', 'путеш': 'travel', 'нпр': 'newly',
  'новопр': 'newly', 'новопрест': 'newly', 'уч': 'student', 'заблуд': 'lost',
  'непразд': 'pregnant', 'иер': 'priest', 'прот': 'archpriest',
  'протоиер': 'archpriest', 'диак': 'deacon', 'мон': 'monk', 'уб': 'killed',
};

/// Разобрать текст записки: «О здравии … О упокоении …», имена в
/// родительном падеже через запятую или столбиком, с пометками.
/// Имена до первого заголовка идут в [defaultKind].
ParsedNote parseNoteText(String text, {String defaultKind = 'health'}) {
  final out = ParsedNote();
  final heading = RegExp(
      r'^\s*(?:о|об|за)\s+(здрави[еия]|упокое?ни[еия]|упокой)\s*[:\-–—.]?\s*',
      caseSensitive: false);
  final sections = <(String, String)>[];
  var kind = defaultKind;
  final buf = StringBuffer();
  void flush() {
    if (buf.toString().trim().isNotEmpty) sections.add((kind, buf.toString()));
    buf.clear();
  }

  for (final line in text.replaceAll('\r', '').split('\n')) {
    final m = heading.firstMatch(line);
    if (m != null) {
      flush();
      kind = m.group(1)!.toLowerCase().startsWith('здрав') ? 'health' : 'repose';
      buf.writeln(line.substring(m.end));
    } else {
      buf.writeln(line);
    }
  }
  flush();

  for (final (k, body) in sections) {
    // Сокращения с точкой: «млад. Иоанна» → «младенца Иоанна».
    var t = body.replaceAllMapped(
        RegExp(r'(?<![а-яё])([а-яё]{1,9})\.\s*(?=[А-ЯЁ])'), (m) {
      final key = _abbr[m.group(1)!.toLowerCase()];
      return key == null ? '${m.group(0)}' : '{$key} ';
    });
    t = t.replaceAll(RegExp(r'р\.\s*[бБ]\.?|рабы?\s+Божи[ейяи]', caseSensitive: false), '');
    final names = <PersonDraft>[];
    for (var part in t.split(RegExp(r'[,;.\n•·]+'))) {
      part = part.replaceAll(RegExp(r'[«»"()\d]'), ' ').trim();
      if (part.isEmpty) continue;
      var mark = '';
      final mk = RegExp(r'^\{(\w+)\}\s*').firstMatch(part);
      if (mk != null) {
        mark = mk.group(1)!;
        part = part.substring(mk.end).trim();
      }
      final words = part.split(RegExp(r'\s+'));
      // Пометка словом: «монаха Гавриила», «болящей Марии».
      if (words.length > 1 && mark.isEmpty) {
        final w = words.first.toLowerCase();
        for (final nm in nameMarks) {
          if (nm.key.isNotEmpty && (nm.genM == w || nm.genF == w)) {
            mark = nm.key;
            words.removeAt(0);
            break;
          }
        }
      }
      final g = words.join(' ');
      if (g.isEmpty || !RegExp(r'^[А-ЯЁа-яё][А-ЯЁа-яё\- ]*$').hasMatch(g)) {
        continue;
      }
      final r = fromGenitive(capitalize(g));
      var female = r.female;
      if (mark == 'pregnant') female = true;
      final draft = PersonDraft(r.name, female, mark, '');
      // Если приложение склонило бы иначе — сохранить написание из текста.
      final auto = genitive(r.name, female);
      names.add(auto.toLowerCase() == g.toLowerCase()
          ? draft
          : PersonDraft(r.name, female, mark,
              '${markFor(mark).gen(female)} ${capitalize(g)}'.trim()));
    }
    // Тот же список дважды подряд (столбиком и через запятую) — оставить один.
    final h = names.length ~/ 2;
    final doubled = names.length.isEven &&
        h > 0 &&
        List.generate(h, (i) => names[i].name == names[i + h].name)
            .every((x) => x);
    final list = doubled ? names.sublist(0, h) : names;
    (k == 'repose' ? out.repose : out.health).addAll(list);
  }
  return out;
}
