import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../community/community_state.dart' show userScopeProvider;
import '../models/word_entry.dart';
import 'providers.dart';

/// The user's word book ("내 단어장"), newest first. Kept in local storage
/// under the current account, so it survives restarts and reloads and each
/// account has its own.
final wordbookProvider = NotifierProvider<WordbookNotifier, List<WordEntry>>(WordbookNotifier.new);

class WordbookNotifier extends Notifier<List<WordEntry>> {
  String get _key {
    final scope = ref.read(userScopeProvider);
    return scope.isEmpty ? 'wordbook.v1' : 'wordbook.v1@$scope';
  }

  @override
  List<WordEntry> build() {
    ref.watch(userScopeProvider);
    final raw = ref.watch(sharedPreferencesProvider).getString(_key);
    if (raw == null) return const [];
    final List<WordEntry> saved;
    try {
      saved = [for (final e in jsonDecode(raw) as List) WordEntry.fromJson(e as Map<String, dynamic>)];
    } catch (_) {
      return const [];
    }
    // Saved entries keep a copy of their sign photo: once the app's photos
    // are loaded, follow any that were replaced or removed, so no old
    // picture (or a missing file) shows. Kept that way.
    final photos = ref.watch(photosProvider).valueOrNull;
    if (photos == null) return saved;
    final current = [for (final e in saved) e.withCurrentPhoto(photos)];
    if (!_same(saved, current)) {
      ref.read(sharedPreferencesProvider).setString(_key, jsonEncode([for (final e in current) e.toJson()]));
    }
    return current;
  }

  static bool _same(List<WordEntry> a, List<WordEntry> b) {
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  bool contains(String id) => state.any((e) => e.id == id);

  void save(WordEntry e) {
    if (contains(e.id)) return;
    _set([e, ...state]);
  }

  void remove(String id) => _set([for (final e in state) if (e.id != id) e]);

  /// Saves [e], or removes it when it is already saved. Returns whether it
  /// is saved now.
  bool toggle(WordEntry e) {
    if (contains(e.id)) {
      remove(e.id);
      return false;
    }
    save(e);
    return true;
  }

  /// Records a review answer; counts toward today's mission and streak.
  void review(String id, {required bool knew}) {
    final now = ref.read(clockProvider)();
    WordEntry? done;
    _set([
      for (final e in state)
        if (e.id == id) done = e.reviewed(knew: knew, at: now) else e,
    ]);
    if (done != null) ref.read(progressProvider.notifier).studyWord(done.studyId);
  }

  void _set(List<WordEntry> list) {
    state = list;
    ref.read(sharedPreferencesProvider).setString(_key, jsonEncode([for (final e in list) e.toJson()]));
  }
}
