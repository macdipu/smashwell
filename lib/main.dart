import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/app.dart';
import 'package:smashwell/app/orientation.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  runApp(const App());
}
