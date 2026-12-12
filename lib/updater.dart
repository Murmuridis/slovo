import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'native.dart';
import 'store.dart';

/// Номер сборки, который CI подставляет при сборке (--dart-define=BUILD=…).
const int kBuild = int.fromEnvironment('BUILD', defaultValue: 0);

const _repo = 'Murmuridis/slovo';
const _releaseApi = 'https://api.github.com/repos/$_repo/releases/tags/latest';

class UpdateInfo {
  final int build;
  final String url;
  final int size;
  final String name;
  const UpdateInfo(this.build, this.url, this.size, this.name);
}

class Updater {
  static bool _busy = false;

  /// Спрашивает у GitHub, нет ли сборки новее установленной.
  /// null — новее нет; бросает исключение, если не удалось связаться.
  static Future<UpdateInfo?> check() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await c.getUrl(Uri.parse(_releaseApi));
      req.headers.set('User-Agent', 'moy-svet');
      req.headers.set('Accept', 'application/vnd.github+json');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        throw HttpException('GitHub ответил ${resp.statusCode}');
      }
      final body = await resp.transform(utf8.decoder).join();
      final j = jsonDecode(body) as Map<String, dynamic>;
      final notes = '${j['body'] ?? ''}';
      final m = RegExp(r'build=(\d+)').firstMatch(notes);
      final build = int.tryParse(m?.group(1) ?? '') ?? 0;
      Map<String, dynamic>? apk;
      for (final a in (j['assets'] as List? ?? const [])) {
        if (a is Map<String, dynamic> &&
            '${a['name']}'.toLowerCase().endsWith('.apk')) {
          apk = a;
          break;
        }
      }
      if (apk == null || build <= kBuild) return null;
      return UpdateInfo(build, '${apk['browser_download_url']}',
          (apk['size'] as num?)?.toInt() ?? 0, '${apk['name']}');
    } finally {
      c.close(force: true);
    }
  }

  static Future<File> _file(UpdateInfo u) async {
    final dir = await Native.updateDir();
    if (dir.isEmpty) throw const FileSystemException('Нет папки для файла');
    return File('$dir/moy-svet-${u.build}.apk');
  }

  /// Удалить старые скачанные файлы обновлений.
  static Future<void> cleanup() async {
    try {
      final dir = await Native.updateDir();
      if (dir.isEmpty) return;
      for (final f in Directory(dir).listSync()) {
        if (f is File) f.deleteSync();
      }
    } catch (_) {}
  }

  static Future<void> _download(
      UpdateInfo u, File out, ValueNotifier<double?> progress, bool Function() cancelled) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final tmp = File('${out.path}.part');
    try {
      final req = await c.getUrl(Uri.parse(u.url));
      req.headers.set('User-Agent', 'moy-svet');
      req.followRedirects = true;
      final resp = await req.close();
      if (resp.statusCode != 200) {
        throw HttpException('Сервер ответил ${resp.statusCode}');
      }
      final total = resp.contentLength > 0 ? resp.contentLength : u.size;
      final sink = tmp.openWrite();
      var got = 0;
      try {
        await for (final chunk in resp.timeout(const Duration(seconds: 30))) {
          if (cancelled()) throw const _Cancelled();
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) progress.value = got / total;
        }
      } finally {
        await sink.close();
      }
      if (u.size > 0 && got != u.size) {
        throw const HttpException('Файл скачался не полностью');
      }
      if (await out.exists()) await out.delete();
      await tmp.rename(out.path);
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      rethrow;
    } finally {
      c.close(force: true);
    }
  }

  /// Проверка и предложение обновиться. [silent] — при запуске: молчим,
  /// если новой версии нет или нет сети, и не чаще раза в сутки.
  static Future<void> checkAndPrompt(BuildContext context,
      {bool silent = false}) async {
    if (_busy) return;
    final store = Store.instance;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (silent && store.setting('update_checked') == today) return;
    _busy = true;
    UpdateInfo? info;
    try {
      info = await check();
      if (silent) await store.setSetting('update_checked', today);
    } catch (e) {
      _busy = false;
      if (!silent && context.mounted) {
        _msg(context, 'Не удалось проверить обновление. Проверьте интернет.');
      }
      return;
    }
    _busy = false;
    if (!context.mounted) return;
    if (info == null) {
      if (!silent) {
        _msg(context, 'Установлена последняя версия'
            '${kBuild > 0 ? ' (сборка $kBuild)' : ''}.');
      }
      unawaited(cleanup());
      return;
    }
    if (silent && store.setting('update_later') == '${info.build}') return;
    final mb = info.size > 0 ? ' (${(info.size / 1048576).toStringAsFixed(1)} МБ)' : '';
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Есть обновление'),
        content: Text('Вышла новая версия «Моего света» — сборка ${info!.build}$mb. '
            'Скачать и установить? Ваши записи, молитвы и настройки сохранятся.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Позже')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Обновить')),
        ],
      ),
    );
    if (go != true) {
      if (silent) await store.setSetting('update_later', '${info.build}');
      return;
    }
    if (!context.mounted) return;
    await _install(context, info);
  }

  static Future<void> _install(BuildContext context, UpdateInfo info) async {
    final out = await _file(info);
    final ready = await out.exists() && (info.size == 0 || await out.length() == info.size);
    if (!ready) {
      final progress = ValueNotifier<double?>(null);
      var cancelled = false;
      final nav = Navigator.of(context, rootNavigator: true);
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Скачиваю обновление'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: v),
              const SizedBox(height: 10),
              Text(v == null ? 'Подключаюсь…' : '${(v * 100).round()} %'),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  cancelled = true;
                },
                child: const Text('Отмена')),
          ],
        ),
      ));
      String? error;
      try {
        await _download(info, out, progress, () => cancelled);
      } on _Cancelled {
        error = '';
      } catch (e) {
        error = 'Не удалось скачать обновление. Проверьте интернет и повторите.';
      }
      if (nav.canPop()) nav.pop();
      progress.dispose();
      if (error != null) {
        if (error.isNotEmpty && context.mounted) _msg(context, error);
        return;
      }
    }
    final r = await Native.installApk(out.path);
    if (!context.mounted) return;
    if (r == 'permission') {
      _msg(context,
          'Разрешите «Моему свету» устанавливать приложения и вернитесь сюда — '
          'нажмите «Проверить обновление» ещё раз. Файл уже скачан.');
    } else if (r != 'ok') {
      _msg(context, r);
    }
  }

  static void _msg(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
