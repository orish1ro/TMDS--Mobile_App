import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/theme/text_scale_controller.dart';
import 'core/theme/theme_mode_controller.dart';
import 'services/app_data.dart';

export 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeModeController.instance.load();
  await TextScaleController.instance.load();
  await Supabase.initialize(
    url: 'https://noqwotpvucakvksjlrpv.supabase.co',
    publishableKey: 'sb_publishable_oJJutDFPi-YYvgPgU5Zsvg_mTpc3iiW',
  );
  await AppData.instance.initializeFromSupabase();
  runApp(const TmdsApp());
}
