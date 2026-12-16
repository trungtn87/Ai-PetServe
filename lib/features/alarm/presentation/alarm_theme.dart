import 'package:material_ui/material_ui.dart';

const alarmBackground = Color(0xFF111315);
const alarmSurface = Color(0xFF1C1F24);
const alarmAccent = Color(0xFFE6B800);
const alarmWarning = Color(0xFFEF4444);

ThemeData alarmTheme() => ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'BeVietnamPro',
  scaffoldBackgroundColor: alarmBackground,
  colorScheme: const ColorScheme.dark(
    primary: alarmAccent,
    onPrimary: alarmBackground,
    surface: alarmSurface,
    onSurface: Color(0xFFF3F4F6),
    error: alarmWarning,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: alarmBackground,
    foregroundColor: Color(0xFFF3F4F6),
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
    filled: true,
    fillColor: alarmSurface,
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      textStyle: const TextStyle(
        fontFamily: 'BeVietnamPro',
        fontWeight: FontWeight.w700,
      ),
    ),
  ),
);

class AlarmFeedback extends StatelessWidget {
  const AlarmFeedback(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => text.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFFFFB4AB), height: 1.5),
            ),
          ),
        );
}
