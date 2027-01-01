import 'package:material_ui/material_ui.dart';

import 'phrase_book.dart';

/// Xem và bỏ các cách nói Z đã học. Danh sách chỉ nằm trên điện thoại này.
class PhraseScreen extends StatefulWidget {
  const PhraseScreen({super.key});

  @override
  State<PhraseScreen> createState() => _PhraseScreenState();
}

class _PhraseScreenState extends State<PhraseScreen> {
  List<LearnedPhrase>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await PhraseBook.list();
    if (mounted) setState(() => _items = items);
  }

  // Chỗ trống trong mẫu hiện bằng dấu ba chấm cho dễ đọc.
  static String _shown(String command) {
    final text = command.replaceAll(RegExp(r'\{[^}]*\}'), '…');
    return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('Cách nói Z đã học')),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Chưa có câu nào. Khi AI đọc giúp một câu và bạn bấm Làm, Z sẽ nhớ cách nói đó.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                for (final item in items)
                  ListTile(
                    title: Text('“${item.heard}”'),
                    subtitle: Text(_shown(item.command)),
                    trailing: IconButton(
                      tooltip: 'Quên câu này',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await PhraseBook.forget(item);
                        await _load();
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}
