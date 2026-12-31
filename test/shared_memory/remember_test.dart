import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/shared_memory/model.dart';
import 'package:petserve/features/shared_memory/remember.dart';
import 'package:petserve/features/shared_memory/talk.dart';

final v =
    jsonDecode(
          File('test/fixtures/auto_memory_vectors.json')
              .readAsStringSync()
              .replaceAll('{A35}', 'a' * 35),
        )
        as Map<String, dynamic>;

TalkExchange exchange(Map<String, dynamic> e) => (
  question: e['question'] as String,
  answer: e['answer'] as String,
  at: e['at'] as int,
  private: e['private'] == true,
);

List<Map<String, Object>> turnsJson(List<TalkTurn> turns) => [
  for (final t in turns) {'role': t.user ? 'user' : 'model', 'text': t.text},
];

void main() {
  test('bộ mẫu chung với Z Desk: tách đề xuất, xét lại, lời dặn', () {
    for (final c in v['extract'] as List) {
      final r = extractProposal(c['raw'] as String);
      expect(r.text, c['text'], reason: c['name'] as String);
      final p = r.proposal;
      expect(
        p == null ? null : {'kind': p.kind.name, 'text': p.text, 'ask': p.ask},
        c['proposal'],
        reason: c['name'] as String,
      );
    }
    for (final c in v['judge'] as List) {
      final r = judgeProposal(
        MemoryProposal.parse(c['proposal']),
        c['question'] as String,
        parseMemoryItems(c['items']),
      );
      expect(r.verdict.name, c['do'], reason: c['name'] as String);
      if (r.verdict != MemoryVerdict.drop) {
        expect(r.text, c['proposal']['text']);
      }
    }
    for (final c in v['rules'] as List) {
      expect(memoryRules(c[0] as String), c[1]);
    }
  });

  test('nghiệm thu: 20 cuộc chat có bí mật giả, không chuỗi nào lọt', () {
    final chats = v['chats'] as List;
    expect(chats, hasLength(20));
    for (final c in chats) {
      final question = c['question'] as String;
      final (:text, :proposal) = extractProposal(c['answer'] as String);
      expect(proposal, isNotNull);
      // AI còn không được nhờ ghi nhớ từ các câu này.
      expect(mayRemember(question), isFalse, reason: question);
      expect(
        judgeProposal(proposal, question, const []).verdict,
        MemoryVerdict.drop,
        reason: question,
      );
      expect(text, isNot(contains(c['secret'])));
      final at = v['now'] as int;
      for (final e in [
        (question: question, answer: text, at: at, private: false),
        (question: 'Xem giúp', answer: question, at: at, private: false),
      ]) {
        expect(pickTalk([e], at), isEmpty, reason: question);
      }
    }
  });

  test('bộ mẫu chung với Z Desk: chọn lượt tiếp chuyện, bỏ gói sai dạng', () {
    for (final c in v['talk'] as List) {
      final turns = pickTalk([
        for (final e in c['exchanges'] as List)
          exchange(e as Map<String, dynamic>),
      ], v['now'] as int);
      expect(turnsJson(turns), c['turns'], reason: c['name'] as String);
    }
    expect(Talk.parse(v['talkGood'])!.toJson(), v['talkGood']);
    for (final bad in v['talkBad'] as List) {
      expect(Talk.parse(bad), isNull, reason: '$bad');
    }
  });
}
