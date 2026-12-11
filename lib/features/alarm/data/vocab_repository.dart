import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'alarm_storage.dart';

class Vocab {
  const Vocab({
    required this.id,
    required this.word,
    required this.pos,
    required this.ipa,
    required this.meaningVi,
    required this.example,
    required this.category,
  });
  factory Vocab.fromJson(Map<String, dynamic> j) => Vocab(
    id: j['id'] as String,
    word: j['word'] as String,
    pos: j['pos'] as String,
    ipa: j['ipa'] as String,
    meaningVi: j['meaning_vi'] as String,
    example: j['example_en'] as String,
    category: j['category'] as String,
  );
  final String id, word, pos, ipa, meaningVi, example, category;
}

class VocabRepository {
  VocabRepository(this.storage, {Random? random, this._loader})
    : random = random ?? Random.secure();
  final AlarmStorage storage;
  final Random random;
  final Future<List<Vocab>> Function()? _loader;
  Future<List<Vocab>>? _bank;
  Future<List<Vocab>> get bank => _bank ??= _loadBank();
  Future<List<Vocab>> _loadBank() async => _loader != null
      ? _loader()
      : (jsonDecode(await rootBundle.loadString('assets/data/vocab_bank.json'))
                as List)
            .map((e) => Vocab.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

  Future<Vocab> pickDailyVocab(String sessionId, {DateTime? now}) async {
    final words = await bank;
    final db = await storage.database;
    return db.transaction((txn) async {
      final session = await txn.query(
        'alarm_sessions',
        where: 'session_id = ?',
        whereArgs: [sessionId],
      );
      if (session.isNotEmpty) {
        return words.firstWhere(
          (w) => w.id == session.first['active_vocab_id'],
        );
      }
      final progress = {
        for (final p in await txn.query('vocab_progress'))
          p['vocab_id'] as String: p,
      };
      final timestamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
      int seen(Vocab w) => progress[w.id]?['last_seen_at'] as int? ?? 0;
      int count(Vocab w) => progress[w.id]?['used_count'] as int? ?? 0;
      final fresh = words.where((w) => count(w) == 0).toList();
      final review =
          words
              .where(
                (w) =>
                    count(w) >= 1 &&
                    count(w) <= 3 &&
                    timestamp - seen(w) >=
                        const Duration(days: 3).inMilliseconds,
              )
              .toList()
            ..sort((a, b) => seen(a).compareTo(seen(b)));
      final Vocab selected;
      if (fresh.isEmpty) {
        selected =
            (words.toList()..sort((a, b) => seen(a).compareTo(seen(b)))).first;
      } else if (review.isNotEmpty && random.nextDouble() < .3) {
        selected = review.first;
      } else {
        selected = fresh[random.nextInt(fresh.length)];
      }
      await txn.insert('alarm_sessions', {
        'session_id': sessionId,
        'active_vocab_id': selected.id,
      });
      return selected;
    });
  }

  Future<void> complete(
    String sessionId,
    Vocab word, {
    required String sentence,
    String corrected = '',
  }) async {
    final db = await storage.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'alarm_sessions',
        {'completed': 1, 'sentence': sentence, 'corrected': corrected},
        where: 'session_id = ? AND completed = 0',
        whereArgs: [sessionId],
      );
      if (changed == 0) return;
      await txn.insert('vocab_progress', {
        'vocab_id': word.id,
        'used_count': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.rawUpdate(
        'UPDATE vocab_progress SET used_count = used_count + 1, last_seen_at = ?, last_sentence = ?, last_corrected = ? WHERE vocab_id = ?',
        [DateTime.now().millisecondsSinceEpoch, sentence, corrected, word.id],
      );
    });
  }
}
