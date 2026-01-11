import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'core/services/go_bridge_service.dart';
import 'core/services/cloud_api_service.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/dashboard/dashboard_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Register services
  Get.put(GoBridgeService());
  Get.put(CloudApiService());

  runApp(const TrueSpecsApp());
}

class TrueSpecsApp extends StatelessWidget {
  const TrueSpecsApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Use ShadApp.custom to integrate with GetX
    return ShadApp.custom(
      themeMode: ThemeMode.dark,
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadSlateColorScheme.dark(),
      ),
      appBuilder: (context) {
        return GetMaterialApp(
          title: 'True-Specs',
          debugShowCheckedModeBanner: false,
          theme: Theme.of(context),
          builder: (context, child) {
            return ShadAppBuilder(child: child!);
          },
          initialBinding: BindingsBuilder(() {
            Get.lazyPut(() => DashboardController());
          }),
          home: const DashboardScreen(),
        );
      },
    );
  }
}
