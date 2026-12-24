import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Một ô chức năng trên Trang chủ.
class HomeFeature {
  const HomeFeature({
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.longPressHint,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// Thao tác phụ khi giữ ô.
  final VoidCallback? onLongPress;

  /// Trình đọc màn hình đọc sau câu "Nhấn đúp và giữ để…".
  final String? longPressHint;
}

/// Lưới chức năng, 4 ô một hàng.
class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key, required this.features, this.columns = 4});

  final List<HomeFeature> features;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < features.length; start += columns) {
      final end = (start + columns).clamp(0, features.length);
      final slice = features.sublist(start, end);
      if (rows.isNotEmpty) rows.add(const SizedBox(height: PetServeSpace.sm));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var i = 0; i < columns; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: PetServeSpace.sm),
              Expanded(
                child: i < slice.length
                    ? _FeatureTile(feature: slice[i])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature});

  final HomeFeature feature;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Semantics(
      button: true,
      label: feature.label,
      excludeSemantics: true,
      onTap: feature.onTap,
      onLongPress: feature.onLongPress,
      onLongPressHint: feature.longPressHint,
      child: Material(
        color: tokens.surfaceMuted,
        borderRadius: BorderRadius.circular(PetServeRadius.md),
        child: InkWell(
          key: Key('feature-${feature.id}'),
          borderRadius: BorderRadius.circular(PetServeRadius.md),
          onTap: feature.onTap,
          onLongPress: feature.onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(feature.icon, size: 21, color: tokens.accentText),
                ),
                const SizedBox(height: 6),
                Text(
                  feature.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
