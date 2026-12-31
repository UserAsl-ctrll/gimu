// Mapa estratégico suelto, para revisarlo: flutter run -t tool/demo_map.dart
import 'package:gimu/campaign/theater.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/theater_screen.dart';
import 'package:gimu/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final img = await GameImages.load((_) {});
  final theater = await Theater.load('ormuz');
  runApp(
    MaterialApp(
      theme: theme(),
      debugShowCheckedModeBanner: false,
      home: TheaterScreen(theater: theater, images: img),
    ),
  );
}
