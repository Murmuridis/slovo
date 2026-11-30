import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../names.dart';
import '../native.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'edit.dart';

/// Вкладка «Требы»: свои записки и монастыри, где их подать.
class TrebyScreen extends StatelessWidget {
  const TrebyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        TabBar(
          labelColor: scheme.primary,
          unselectedLabelColor: scheme.onSurfaceVariant,
          indicatorColor: scheme.primary,
          labelStyle: const TextStyle(
              fontFamily: uiFont, fontWeight: FontWeight.w700, fontSize: 14.5),
          tabs: const [
            Tab(text: 'Мои записки'),
            Tab(text: 'Монастыри и храмы'),
          ],
        ),
        const Expanded(
          child: TabBarView(children: [_ListsTab(), _TemplesTab()]),
        ),
      ]),
    );
  }
}

// ---------------- Мои записки ----------------

class _ListsTab extends StatefulWidget {
  const _ListsTab();

  @override
  State<_ListsTab> createState() => _ListsTabState();
}

class _ListsTabState extends State<_ListsTab> {
  List<NameList> _lists = [];
  bool _loading = true;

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
    try {
      final l = await Store.instance.nameLists();
      if (mounted) {
        setState(() {
          _lists = l;
          _loading = false;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final scheme = Theme.of(context).colorScheme;
    final health = _lists.where((l) => !l.repose).toList();
    final repose = _lists.where((l) => l.repose).toList();
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(t,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: scheme.primary)),
        );
    return Stack(children: [
      ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          Text(
            'Имена пишутся так, как человек крещён, в родительном падеже: '
            '«о здравии кого?» — Михаила, Марии. Падеж приложение '
            'поставит само.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => importNotesDialog(context),
              icon: const Icon(Icons.content_paste),
              label: const Text('Вставить имена из текста'),
            ),
          ),
          header('О здравии'),
          for (final l in health) _ListCard(list: l),
          if (health.isEmpty) _emptyLine(context),
          header('Об упокоении'),
          for (final l in repose) _ListCard(list: l),
          if (repose.isEmpty) _emptyLine(context),
        ],
      ),
      Positioned(
        right: 16,
        bottom: 16,
        child: FloatingActionButton.extended(
          heroTag: 'new_list',
          onPressed: () => _newList(context),
          icon: const Icon(Icons.add),
          label: const Text('Записка'),
        ),
      ),
    ]);
  }

  Widget _emptyLine(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text('Пока нет',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  Future<void> _newList(BuildContext context) async {
    final r = await _editListDialog(context);
    if (r == null) return;
    final id =
        await Store.instance.saveNameList(kind: r.$1, title: r.$2);
    if (context.mounted) {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => NameListScreen(listId: id)));
    }
  }
}

/// Диалог: вид записки и название. Возвращает (kind, title).
Future<(String, String)?> _editListDialog(BuildContext context,
    {NameList? list}) {
  final title = TextEditingController(text: list?.title ?? '');
  var kind = list?.kind ?? 'health';
  return showDialog<(String, String)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(list == null ? 'Новая записка' : 'Записка'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'health', label: Text('О здравии')),
              ButtonSegment(value: 'repose', label: Text('Об упокоении')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => set(() => kind = v.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: title,
            autofocus: list == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Название', hintText: 'Семья, родные, крёстные…'),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              var t = title.text.trim();
              if (t.isEmpty) t = kind == 'repose' ? 'Об упокоении' : 'О здравии';
              Navigator.pop(ctx, (kind, t));
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    ),
  );
}

class _ListCard extends StatelessWidget {
  final NameList list;
  const _ListCard({required this.list});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = list.names.map((n) => n.noteForm).join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
          leading: _KindIcon(repose: list.repose),
          title: Text(list.title,
              style: const TextStyle(
                  fontFamily: quoteFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 17)),
          subtitle: Text(
            list.names.isEmpty
                ? 'Имён пока нет'
                : '${_plural(list.names.length)}: $preview',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => NameListScreen(listId: list.id))),
        ),
      ),
    );
  }
}

class _KindIcon extends StatelessWidget {
  final bool repose;
  const _KindIcon({required this.repose});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: (repose ? scheme.onSurfaceVariant : scheme.primary)
            .withValues(alpha: 0.12),
      ),
      alignment: Alignment.center,
      child: CrossMark(
          size: 22, color: repose ? scheme.onSurfaceVariant : scheme.primary),
    );
  }
}

String _plural(int n) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return '$n имя';
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return '$n имени';
  return '$n имён';
}

// ---------------- Одна записка ----------------

class NameListScreen extends StatefulWidget {
  final int listId;
  const NameListScreen({super.key, required this.listId});

  @override
  State<NameListScreen> createState() => _NameListScreenState();
}

class _NameListScreenState extends State<NameListScreen> {
  NameList? _l;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    Store.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Store.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await Store.instance.nameList(widget.listId);
      if (mounted) {
        setState(() {
          _l = l;
          _gone = l == null;
        });
      }
    } catch (_) {}
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  Future<void> _copy({bool column = true}) async {
    final l = _l!;
    await Clipboard.setData(ClipboardData(text: l.namesText(column: column)));
    _toast('Имена скопированы');
  }

  Future<void> _reorder(int from, int to) async {
    if (to > from) to -= 1;
    final names = List<PersonName>.of(_l!.names);
    final n = names.removeAt(from);
    names.insert(to, n);
    setState(() => _l = NameList(
        id: _l!.id, kind: _l!.kind, title: _l!.title, names: names));
    await Store.instance.reorderNames(names.map((x) => x.id).toList());
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    if (l == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _gone
            ? const EmptyHint(icon: Icons.delete_outline, text: 'Записка удалена.')
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 19)),
        actions: [
          IconButton(
            tooltip: 'Поделиться',
            icon: const Icon(Icons.share_outlined),
            onPressed: l.names.isEmpty ? null : () => Native.share(l.noteText()),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'col':
                  await _copy();
                case 'row':
                  await _copy(column: false);
                case 'paste':
                  await importNotesDialog(context, list: l);
                case 'edit':
                  final r = await _editListDialog(context, list: l);
                  if (r != null) {
                    await Store.instance
                        .saveNameList(id: l.id, kind: r.$1, title: r.$2);
                  }
                case 'delete':
                  final ok = await confirm(context, 'Удалить записку?',
                      'Вместе с ней удалятся ${_plural(l.names.length)}.');
                  if (ok) {
                    await Store.instance.deleteNameList(l.id);
                    if (context.mounted) Navigator.pop(context);
                  }
              }
            },
            itemBuilder: (_) => [
              if (l.names.isNotEmpty) ...const [
                PopupMenuItem(
                    value: 'col', child: Text('Скопировать столбиком')),
                PopupMenuItem(
                    value: 'row', child: Text('Скопировать через запятую')),
              ],
              const PopupMenuItem(
                  value: 'paste', child: Text('Вставить имена из текста')),
              const PopupMenuItem(value: 'edit', child: Text('Переименовать')),
              const PopupMenuItem(value: 'delete', child: Text('Удалить')),
            ],
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 110),
        header: _NotePaper(list: l),
        itemCount: l.names.length,
        onReorder: _reorder,
        itemBuilder: (_, i) {
          final n = l.names[i];
          final mark = markFor(n.mark);
          return Padding(
            key: ValueKey(n.id),
            padding: const EdgeInsets.only(bottom: 6),
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
                title: Text(n.noteForm,
                    style:
                        const TextStyle(fontFamily: quoteFont, fontSize: 18)),
                subtitle: Text(
                  [
                    n.name,
                    if (mark.key.isNotEmpty) mark.label(n.female),
                  ].join(' · '),
                  style: TextStyle(
                      fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                onTap: () => _editName(context, l, name: n),
                trailing: IconButton(
                  tooltip: 'Убрать',
                  icon: const Icon(Icons.close),
                  onPressed: () => Store.instance.deleteName(n.id),
                ),
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editName(context, l),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Имя'),
      ),
      bottomNavigationBar: l.names.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: FilledButton.icon(
                  onPressed: () => _submitTo(context, l),
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Подать в монастырь'),
                ),
              ),
            ),
    );
  }
}

/// Записка «как на бумаге»: крест, заголовок, имена столбиком.
class _NotePaper extends StatelessWidget {
  final NameList list;
  const _NotePaper({required this.list});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final red = list.repose ? scheme.onSurface : scheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: scheme.outline),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 3)),
          ],
        ),
        child: Column(children: [
          CrossMark(size: 30, color: red),
          const SizedBox(height: 6),
          Text(list.heading,
              style: TextStyle(
                  fontFamily: quoteFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                  color: red)),
          const SizedBox(height: 10),
          if (list.names.isEmpty)
            Text('Добавьте имена кнопкой «Имя»',
                style: TextStyle(color: scheme.onSurfaceVariant))
          else
            for (final n in list.names)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1.5),
                child: Text(n.noteForm,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: quoteFont,
                        fontSize: 18 * textScale(),
                        color: scheme.onSurface)),
              ),
        ]),
      ),
    );
  }
}

/// Добавить или изменить имя. Через запятую можно ввести сразу несколько.
Future<void> _editName(BuildContext context, NameList list,
    {PersonName? name}) {
  return showDialog(
    context: context,
    builder: (_) => _NameDialog(list: list, name: name),
  );
}

class _NameDialog extends StatefulWidget {
  final NameList list;
  final PersonName? name;
  const _NameDialog({required this.list, this.name});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name?.name ?? '');
  late final _form = TextEditingController(text: widget.name?.form ?? '');
  late bool _female = widget.name?.female ?? false;
  late String _mark = widget.name?.mark ?? '';
  late bool _manual = (widget.name?.form ?? '').isNotEmpty;
  bool _genderTouched = false;

  @override
  void initState() {
    super.initState();
    _genderTouched = widget.name != null;
  }

  @override
  void dispose() {
    _name.dispose();
    _form.dispose();
    super.dispose();
  }

  bool get _many => RegExp(r'[,;\n]').hasMatch(_name.text);

  PersonName get _current => PersonName(
        id: widget.name?.id ?? 0,
        name: capitalize(_name.text),
        female: _female,
        mark: _mark,
        form: _manual ? _form.text : '',
      );

  Future<void> _save() async {
    final store = Store.instance;
    if (_many) {
      for (final part in _name.text.split(RegExp(r'[,;\n]'))) {
        final n = capitalize(part);
        if (n.isEmpty) continue;
        await store.saveName(widget.list.id,
            PersonName(name: n, female: guessFemale(n), mark: _mark));
      }
    } else {
      if (_name.text.trim().isEmpty) return;
      await store.saveName(widget.list.id, _current);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final church = _many ? null : churchNameFor(_name.text);
    final marks = marksFor(widget.list.kind)
        .where((m) =>
            !(m.key == 'pregnant' && !_female) && !(m.key == 'priest' && _female) &&
            !(m.key == 'archpriest' && _female) && !(m.key == 'deacon' && _female) &&
            !(m.key == 'soldier' && _female))
        .toList();
    if (!marks.any((m) => m.key == _mark)) _mark = '';
    return AlertDialog(
      title: Text(widget.name == null ? 'Добавить имя' : 'Имя'),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: widget.name == null,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Имя при крещении',
                  hintText: 'Михаил',
                  helperText: widget.name == null
                      ? 'Можно сразу несколько через запятую'
                      : null,
                ),
                onChanged: (v) => setState(() {
                  if (!_genderTouched && !_many) _female = guessFemale(v);
                }),
              ),
              if (church != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.auto_fix_high, size: 18),
                    label: Text('В церковном написании: $church'),
                    onPressed: () => setState(() {
                      _name.text = church;
                      if (!_genderTouched) _female = guessFemale(church);
                    }),
                  ),
                ),
              if (!_many) ...[
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Мужское')),
                    ButtonSegment(value: true, label: Text('Женское')),
                  ],
                  selected: {_female},
                  onSelectionChanged: (v) => setState(() {
                    _female = v.first;
                    _genderTouched = true;
                  }),
                ),
              ],
              const SizedBox(height: 12),
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Пометка'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _mark,
                    isExpanded: true,
                    isDense: true,
                    items: [
                      for (final m in marks)
                        DropdownMenuItem(
                            value: m.key,
                            child: Text(m.label(_female),
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _mark = v ?? ''),
                  ),
                ),
              ),
              if (!_many && _name.text.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('В записке:',
                    style: TextStyle(
                        fontSize: 12.5, color: scheme.onSurfaceVariant)),
                if (_manual)
                  TextField(
                    controller: _form,
                    style: const TextStyle(fontFamily: quoteFont, fontSize: 18),
                    decoration: InputDecoration(
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: 'Как предлагает приложение',
                        icon: const Icon(Icons.restart_alt),
                        onPressed: () => setState(() {
                          _manual = false;
                          _form.clear();
                        }),
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: Text(_current.autoForm,
                          style: const TextStyle(
                              fontFamily: quoteFont, fontSize: 19)),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _manual = true;
                        _form.text = _current.autoForm;
                      }),
                      child: const Text('Исправить'),
                    ),
                  ]),
              ],
            ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена')),
        FilledButton(onPressed: _save, child: const Text('Сохранить')),
      ],
    );
  }
}

/// Выбрать монастырь, скопировать имена и открыть его страницу.
Future<void> _submitTo(BuildContext context, NameList list) async {
  final temples =
      (await Store.instance.temples()).where((t) => t.url.isNotEmpty).toList();
  if (!context.mounted) return;
  final t = await showModalBottomSheet<Temple>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
                'Имена скопируются, и откроется страница монастыря — '
                'вставьте их в форму на сайте.',
                textAlign: TextAlign.center),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final t in temples)
                ListTile(
                  leading: t.pinned
                      ? Icon(Icons.push_pin,
                          color: Theme.of(ctx).colorScheme.primary)
                      : const Icon(Icons.church_outlined),
                  title: Text(t.name),
                  subtitle: t.place.isEmpty ? null : Text(t.place),
                  onTap: () => Navigator.pop(ctx, t),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (t == null || !context.mounted) return;
  await _copyAndOpen(context, list, t);
}

Future<void> _copyAndOpen(
    BuildContext context, NameList list, Temple t) async {
  await Clipboard.setData(ClipboardData(text: list.namesText()));
  final ok = await Native.openUrl(t.url);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    duration: const Duration(seconds: 4),
    content: Text(ok
        ? '«${list.title}»: имена скопированы — вставьте их на сайте'
        : 'Имена скопированы, но ссылку открыть не удалось'),
  ));
}

// ---------------- Монастыри и храмы ----------------

class _TemplesTab extends StatefulWidget {
  const _TemplesTab();

  @override
  State<_TemplesTab> createState() => _TemplesTabState();
}

class _TemplesTabState extends State<_TemplesTab> {
  final _search = TextEditingController();
  List<Temple> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Store.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    Store.instance.removeListener(_reload);
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final all = await Store.instance.temples();
      final q = _search.text.trim().toLowerCase();
      if (mounted) {
        setState(() {
          _items = q.isEmpty
              ? all
              : all
                  .where((t) =>
                      t.name.toLowerCase().contains(q) ||
                      t.place.toLowerCase().contains(q) ||
                      t.note.toLowerCase().contains(q))
                  .toList();
          _loading = false;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(children: [
      Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => _reload(),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search),
              hintText: 'Монастырь, город, икона…',
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? const EmptyHint(
                      icon: Icons.search_off, text: 'Ничего не найдено.')
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final t = _items[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _templeSheet(context, t),
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 12, 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(t.name,
                                              style: const TextStyle(
                                                  fontFamily: quoteFont,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 16.5)),
                                          if (t.place.isNotEmpty)
                                            Text(t.place,
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color: scheme.primary)),
                                          if (t.note.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(t.note,
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color: scheme
                                                        .onSurfaceVariant)),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (t.pinned)
                                      Icon(Icons.push_pin,
                                          size: 18, color: scheme.primary),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ]),
      Positioned(
        right: 16,
        bottom: 16,
        child: FloatingActionButton(
          heroTag: 'new_temple',
          tooltip: 'Добавить монастырь или храм',
          onPressed: () => _editTemple(context),
          child: const Icon(Icons.add),
        ),
      ),
    ]);
  }
}

Future<void> _templeSheet(BuildContext context, Temple t) async {
  final lists =
      (await Store.instance.nameLists()).where((l) => l.names.isNotEmpty).toList();
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(t.name,
                      style: const TextStyle(
                          fontFamily: quoteFont,
                          fontWeight: FontWeight.w700,
                          fontSize: 19)),
                ),
                if (t.url.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(Uri.tryParse(t.url)?.host ?? t.url,
                        style: TextStyle(
                            fontSize: 12.5, color: scheme.onSurfaceVariant)),
                  ),
                if (t.url.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.open_in_new),
                    title: const Text('Открыть страницу треб'),
                    onTap: () {
                      Navigator.pop(ctx);
                      Native.openUrl(t.url);
                    },
                  ),
                if (t.url.isNotEmpty)
                  for (final l in lists)
                    ListTile(
                      leading: _KindIcon(repose: l.repose),
                      title: Text('Подать «${l.title}»'),
                      subtitle: Text('Скопировать ${_plural(l.names.length)} '
                          'и открыть сайт'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _copyAndOpen(context, l, t);
                      },
                    ),
                const Divider(),
                ListTile(
                  leading: Icon(t.pinned ? Icons.push_pin : Icons.push_pin_outlined),
                  title: Text(t.pinned ? 'Открепить' : 'Закрепить наверху'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Store.instance.setTemplePinned(t.id, !t.pinned);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Изменить'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _editTemple(context, temple: t);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Удалить'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final ok = await confirm(
                        context, 'Удалить «${t.name}»?', 'Записки не затронутся.');
                    if (ok) await Store.instance.deleteTemple(t.id);
                  },
                ),
              ]),
        ),
      );
    },
  );
}

Future<void> _editTemple(BuildContext context, {Temple? temple}) {
  final name = TextEditingController(text: temple?.name ?? '');
  final place = TextEditingController(text: temple?.place ?? '');
  final url = TextEditingController(text: temple?.url ?? '');
  final note = TextEditingController(text: temple?.note ?? '');
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(temple == null ? 'Монастырь или храм' : 'Изменить'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: name,
            autofocus: temple == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Название'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: place,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Где находится'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
                labelText: 'Ссылка на страницу треб', hintText: 'https://…'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Заметка'),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
        FilledButton(
          onPressed: () async {
            if (name.text.trim().isEmpty) return;
            await Store.instance.saveTemple(
                id: temple?.id,
                name: name.text,
                place: place.text,
                url: url.text,
                note: note.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Сохранить'),
        ),
      ],
    ),
  );
}


// ---------------- Вставить имена из текста ----------------

/// Вставить записку из текста (например, из Word или сообщения).
/// Без [list] имена раскладываются по запискам «О здравии» / «Об упокоении»
/// по заголовкам в тексте; с [list] — все идут в эту записку.
Future<void> importNotesDialog(BuildContext context, {NameList? list}) {
  return showDialog(
      context: context, builder: (_) => _ImportDialog(list: list));
}

class _ImportDialog extends StatefulWidget {
  final NameList? list;
  const _ImportDialog({this.list});

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _text = TextEditingController();
  ParsedNote _parsed = ParsedNote();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _parse() => setState(() => _parsed = parseNoteText(_text.text,
      defaultKind: widget.list?.kind ?? 'health'));

  List<PersonDraft> get _all => [..._parsed.health, ..._parsed.repose];

  String _show(PersonDraft d) => d.form.isNotEmpty
      ? d.form
      : PersonName(name: d.name, female: d.female, mark: d.mark).autoForm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final single = widget.list != null;
    Widget group(String title, List<PersonDraft> items) => items.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$title — ${_plural(items.length)}',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: scheme.primary)),
                  const SizedBox(height: 2),
                  Text(items.map(_show).join(', '),
                      style: const TextStyle(fontFamily: quoteFont, fontSize: 16)),
                ]),
          );
    return AlertDialog(
      title: Text(single ? 'Вставить в «${widget.list!.title}»' : 'Вставить имена'),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                single
                    ? 'Имена через запятую или столбиком, как в записке: '
                        'Михаила, болящей Марии, младенца Иоанна.'
                    : 'Скопируйте записки целиком. Имена после строки '
                        '«О упокоении» попадут в записку об упокоении, '
                        'остальные — о здравии.',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _text,
                minLines: 5,
                maxLines: 10,
                onChanged: (_) => _parse(),
                decoration: InputDecoration(
                  hintText: 'Михаила, болящей Марии…\n\nО упокоении\nИоанна, Анны…',
                  suffixIcon: IconButton(
                    tooltip: 'Вставить из буфера',
                    icon: const Icon(Icons.content_paste),
                    onPressed: () async {
                      final d = await Clipboard.getData(Clipboard.kTextPlain);
                      if (d?.text != null) {
                        _text.text = d!.text!;
                        _parse();
                      }
                    },
                  ),
                ),
              ),
              if (single)
                group('Найдено', _all)
              else ...[
                group('О здравии', _parsed.health),
                group('Об упокоении', _parsed.repose),
              ],
              if (_all.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Если какое-то имя разобралось неверно — '
                      'его можно поправить после добавления.',
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant)),
                ),
            ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        FilledButton(
          onPressed: _all.isEmpty
              ? null
              : () async {
                  final note = ParsedNote();
                  if (single) {
                    note.health.addAll(_all);
                  } else {
                    note.health.addAll(_parsed.health);
                    note.repose.addAll(_parsed.repose);
                  }
                  final n = await Store.instance
                      .importNames(note, listId: widget.list?.id);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Добавлено: ${_plural(n)}')));
                },
          child: Text(_all.isEmpty ? 'Добавить' : 'Добавить ${_all.length}'),
        ),
      ],
    );
  }
}
