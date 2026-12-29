import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/remote_desktop/desk_assistants.dart';

void main() {
  testWidgets(
    'Chỉ gửi đúng bản đã xem, giữ requestId sau mất mạng, duyệt đúng bản trong Máy tính',
    (tester) async {
      const profile = {
        'name': 'An',
        'id': 'an',
        'provider': 'antigravity',
        'version': 3,
        'available': true,
        'model': 'gemini-test',
        'instructions': 'Gọn',
      };
      final draft = <String, dynamic>{
        'id': 'B8',
        'agentId': 'an',
        'version': 1,
        'agentVersion': 3,
        'provider': 'antigravity',
        'name': 'An',
        'state': 'done',
        'source': 'Ghi chú thử',
        'review': 'pending',
        'result': 'Đã xong [1]',
      };
      final submits = <DeskData>[];
      final actions = <String>[];
      Future<DeskData> call(String op, DeskData p) async {
        actions.add(op);
        switch (op) {
          case 'assistant.capabilities':
            return {'enabled': true, 'version': 1};
          case 'assistant.list':
            return {
              'revision': 5,
              'profiles': [profile],
              'proposals': [],
            };
          case 'draft.list':
            return {'drafts': []};
          case 'draft.submit':
            submits.add(p);
            if (submits.length == 1) throw const FormatException('Mất mạng');
            return {'draft': draft};
          case 'draft.get':
            return {'draft': draft};
          case 'draft.review':
            expect(p, {'id': 'B8', 'version': 1, 'decision': 'approved'});
            draft['review'] = 'approved';
            return {'draft': draft};
          default:
            fail(op);
        }
      }

      final pending = DeskDraft();
      Future<void> mount() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 332,
                height: 430,
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.35),
                  ),
                  child: DeskAssistants(call: call, draft: pending),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await mount();
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField), 'Ghi chú thử');
      await tap('Xem trước');
      expect(submits, isEmpty);
      await tap('Giao việc');
      expect(find.text('Mất mạng'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await mount();
      expect(submits, hasLength(1));
      expect(find.text('Ghi chú thử'), findsOneWidget);
      await tap('Xem trước');
      await tap('Giao việc');
      expect(submits[0]['requestId'], submits[1]['requestId']);
      expect(submits[1]['provider'], 'antigravity');
      expect(submits[1]['agentVersion'], 3);
      expect(submits[1]['revision'], 5);
      expect(submits[1]['source'], 'Ghi chú thử');
      await tap('Duyệt bản này');
      expect(find.textContaining('Đã duyệt'), findsOneWidget);
      expect(actions.where((a) => a.startsWith('job.')), isEmpty);
    },
  );

  testWidgets('PC cũ hoặc đã tắt không nhận ghi chú qua job.submit', (
    tester,
  ) async {
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeskAssistants(
            call: (op, params) async {
              actions.add(op);
              return {'enabled': false};
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(actions, ['assistant.capabilities']);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Bật Trợ lý'), findsOneWidget);
  });
}
