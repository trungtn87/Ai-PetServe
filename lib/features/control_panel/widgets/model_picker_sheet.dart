import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../ai_brain/model_catalog.dart';

/// Opens a bottom sheet listing the models the Owner's key can call and
/// returns the picked model id, or null when closed without a pick.
Future<String?> showModelPickerSheet({
  required BuildContext context,
  required ModelCatalog catalog,
  required ModelVendor vendor,
  required Future<String?> Function() apiKeyLoader,
  required String current,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.8,
      child: _ModelPickerSheet(
        catalog: catalog,
        vendor: vendor,
        apiKeyLoader: apiKeyLoader,
        current: current,
      ),
    ),
  );
}

class _ModelPickerSheet extends StatefulWidget {
  const _ModelPickerSheet({
    required this.catalog,
    required this.vendor,
    required this.apiKeyLoader,
    required this.current,
  });

  final ModelCatalog catalog;
  final ModelVendor vendor;
  final Future<String?> Function() apiKeyLoader;
  final String current;

  @override
  State<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<_ModelPickerSheet> {
  List<CatalogModel> _models = const <CatalogModel>[];
  bool _loading = false;
  String? _error;
  final Set<String> _trying = <String>{};

  String get _vendorName =>
      widget.vendor == ModelVendor.gemini ? 'Gemini' : 'Claude';

  @override
  void initState() {
    super.initState();
    unawaited(_loadSaved());
  }

  Future<void> _loadSaved() async {
    final saved = await ModelCatalog.saved(widget.vendor);
    if (!mounted) return;
    setState(() => _models = saved);
    if (saved.isEmpty) unawaited(_refresh());
  }

  Future<String?> _key() async {
    try {
      final key = (await widget.apiKeyLoader())?.trim();
      return key == null || key.isEmpty ? null : key;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async {
    if (_loading) return;
    final key = await _key();
    if (!mounted) return;
    if (key == null) {
      setState(() => _error = 'Lưu API Key $_vendorName trước để lấy danh sách.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.catalog.refresh(widget.vendor, key);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.ok) {
        _models = result.value!;
      } else {
        _error = 'Chưa lấy được danh sách (${result.error}).';
      }
    });
  }

  Future<void> _try(String id) async {
    final key = await _key();
    if (key == null || !mounted) return;
    setState(() => _trying.add(id));
    final result = await widget.catalog.tryModel(widget.vendor, key, id);
    final saved = await ModelCatalog.saved(widget.vendor);
    if (!mounted) return;
    setState(() {
      _trying.remove(id);
      _models = saved;
      if (!result.ok) _error = 'Thử $id chưa được (${result.error}).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PetServeSpace.lg,
        0,
        PetServeSpace.lg,
        PetServeSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Chọn model $_vendorName',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _loading ? null : _refresh,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Lấy danh sách model'),
              ),
            ],
          ),
          Text(
            widget.vendor == ModelVendor.gemini
                ? 'Danh sách lấy bằng key của bạn. Bấm "Thử" để biết model có '
                      'gọi được với gói hiện tại không.'
                : 'Danh sách lấy bằng key Claude của bạn. Bấm "Thử" để gửi '
                      'một câu rất ngắn.',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: PetServeSpace.sm),
            Text(
              _error!,
              style: TextStyle(fontSize: 12.5, color: tokens.danger),
            ),
          ],
          const SizedBox(height: PetServeSpace.sm),
          Expanded(
            child: _models.isEmpty
                ? Center(
                    child: Text(
                      _loading ? 'Đang lấy danh sách...' : 'Chưa có danh sách.',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  )
                : ListView.separated(
                    itemCount: _models.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final model = _models[index];
                      final selected = model.id == widget.current;
                      final trying = _trying.contains(model.id);
                      return ListTile(
                        dense: true,
                        selected: selected,
                        leading: Icon(
                          model.usable == true
                              ? Icons.check_circle_rounded
                              : model.usable == false
                              ? Icons.block_rounded
                              : Icons.help_outline_rounded,
                          size: 20,
                          color: model.usable == true
                              ? tokens.success
                              : model.usable == false
                              ? tokens.danger
                              : tokens.textSecondary,
                        ),
                        title: Text(model.id),
                        subtitle:
                            model.displayName == null ||
                                model.displayName == model.id
                            ? null
                            : Text(model.displayName!),
                        trailing: TextButton(
                          onPressed: trying ? null : () => _try(model.id),
                          child: trying
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Thử'),
                        ),
                        onTap: () => Navigator.of(context).pop(model.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
