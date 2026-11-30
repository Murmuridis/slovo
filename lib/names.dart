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
