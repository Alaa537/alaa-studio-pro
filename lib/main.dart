import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/app_state.dart';
import 'core/jobs/job_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait is the default orientation, not a hard lock: the PDF reader
  // and ProPlayer may temporarily allow landscape via
  // SystemChrome.setPreferredOrientations and must restore portrait
  // when they close.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF12172B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await AppState.instance.load();
  // Reconcile background jobs interrupted by a previous process death.
  await JobManager.instance.init();
  runApp(const AlaaStudioApp());
}
