import 'package:z_def/core/chapters.dart';

// So sánh với JSON gốc sau khi chỉ giải nén trường waves.
// Giữ nguyên cả những khóa không được thawScenario sử dụng.
Map<String, dynamic> expandScenario(Map<String, dynamic> data) {
  final scenario = thawScenario(data);
  return {
    ...data,
    'waves': [
      for (final wave in scenario.waves)
        [
          for (final r in wave) [r.tick, r.column, r.type.name],
        ],
    ],
  };
}

Map<String, dynamic> expandSave(Map<String, dynamic> data) => {
  ...data,
  if (data['generated'] case final Map<String, dynamic> levels)
    'generated': {
      for (final e in levels.entries)
        e.key: expandScenario(e.value as Map<String, dynamic>),
    },
};
