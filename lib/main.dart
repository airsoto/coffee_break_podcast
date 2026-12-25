import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:audio_service/audio_service.dart';
import 'package:provider/provider.dart';
import 'src/app_state.dart';
import 'src/audio_controller.dart';
import 'src/background_audio_handler.dart';
import 'src/screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final handler = await AudioService.init(
    builder: () => CoffeeBackgroundAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.airsoto.coffeebreak.audio',
      androidNotificationChannelName: 'Reproducción de Coffee Break',
      // Una notificación permanente requiere detener el servicio en pausa.
      // Mantener la sesión de audio sin detener el primer plano es incompatible
      // con androidNotificationOngoing=true en audio_service 0.18.19.
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      fastForwardInterval: Duration(seconds: 20),
      rewindInterval: Duration(seconds: 5),
    ),
  );
  final state = AppState();
  await state.initialize();
  runApp(CoffeeBreakApp(state: state, handler: handler));
}

class CoffeeBreakApp extends StatelessWidget {
  const CoffeeBreakApp({super.key, required this.state, required this.handler});
  final AppState state;
  final CoffeeBackgroundAudioHandler handler;
  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider(create: (_) => AudioController(state, handler.player)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Coffee Break: Señal y Ruido',
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFD89B52), brightness: Brightness.dark, surface: const Color(0xFF151311)),
        scaffoldBackgroundColor: const Color(0xFF0D0C0B),
        useMaterial3: true,
        cardTheme: const CardThemeData(color: Color(0xFF191714)),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF151311), indicatorColor: Color(0x554ECDC4)),
      ),
      home: const RootScreen(),
    ),
  );
}
