import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'screens/home_screen.dart';
import 'screens/ios_search_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await MobileAds.instance.initialize();
  }

  runApp(const AIFindBaseApp());
}

class AIFindBaseApp extends StatelessWidget {
  const AIFindBaseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Find Base',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? const IosSearchScreen()
          : const HomeScreen(),
    );
  }
}