import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:bazar_hisab/screens/home_screen.dart';
import 'package:bazar_hisab/screens/fare_screen.dart';
import 'package:bazar_hisab/screens/history_screen.dart';
import 'package:bazar_hisab/screens/insights_screen.dart';
import 'package:bazar_hisab/screens/budget_screen.dart';
import 'package:bazar_hisab/providers/theme_provider.dart';
import 'package:bazar_hisab/utils/app_translations.dart';
import 'package:bazar_hisab/services/tcb_background_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeTcbBackgroundRefresh();
  runApp(const BazarHisabApp());
}

class MyApp extends BazarHisabApp {
  const MyApp({super.key});
}

class BazarHisabApp extends StatelessWidget {
  const BazarHisabApp({super.key});

  @override
  Widget build(BuildContext context) {
    TextTheme dotMatrixTextTheme(Brightness brightness) {
      final base = TextTheme(
        displayLarge:
            const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
        titleLarge: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        bodyLarge: const TextStyle(fontSize: 16),
        bodyMedium: const TextStyle(fontSize: 14),
        labelLarge: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        labelMedium: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ).apply(
        fontFamily: GoogleFonts.dotGothic16().fontFamily,
        fontFamilyFallback: [
          GoogleFonts.notoSansBengali().fontFamily!,
        ],
      );
      return base.apply(
        bodyColor: brightness == Brightness.dark
            ? const Color(0xFFE4F1E6)
            : const Color(0xFF17351F),
        displayColor: brightness == Brightness.dark
            ? const Color(0xFFE4F1E6)
            : const Color(0xFF17351F),
      );
    }

    ThemeData buildTheme(Brightness brightness) {
      final isDark = brightness == Brightness.dark;
      final colorScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF176B3A),
        brightness: brightness,
      );
      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: colorScheme,
        scaffoldBackgroundColor:
            isDark ? const Color(0xFF0B1510) : const Color(0xFFF4F7E9),
        textTheme: dotMatrixTextTheme(brightness),
        appBarTheme: AppBarTheme(
          backgroundColor:
              isDark ? const Color(0xFF102016) : const Color(0xFFE5EFCF),
          foregroundColor:
              isDark ? const Color(0xFFBFE68C) : const Color(0xFF176B3A),
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          shape: const Border(
            bottom: BorderSide(color: Color(0xFF8FB36A), width: 1),
          ),
        ),
        cardTheme: CardThemeData(
          color: isDark ? const Color(0xFF15251B) : const Color(0xFFFDFEF7),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isDark ? const Color(0xFF58785F) : const Color(0xFF9DB57B),
            ),
          ),
        ),
        dividerTheme: DividerThemeData(
          color: isDark ? const Color(0xFF58785F) : const Color(0xFFC0CDA9),
          thickness: 1,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: isDark ? const Color(0xFF15251B) : const Color(0xFFFAFCF2),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: isDark ? const Color(0xFF58785F) : const Color(0xFF9DB57B),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: isDark ? const Color(0xFF58785F) : const Color(0xFF9DB57B),
            ),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color:
                    isDark ? const Color(0xFF87A96B) : const Color(0xFF176B3A),
              ),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: AppTranslations.getText('app_title', themeProvider.language),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode:
                themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
            home: const MainHome(),
          );
        },
      ),
    );
  }
}

class MainHome extends StatefulWidget {
  const MainHome({super.key});

  @override
  State<MainHome> createState() => _MainHomeState();
}

class _MainHomeState extends State<MainHome> {
  int _selectedIndex = 0;

  final List<Widget?> _pages = [
    const HomeScreen(),
    null,
    null,
    null,
    null,
  ];

  Widget _pageForIndex(int index) => switch (index) {
        1 => const FareScreen(),
        2 => const HistoryScreen(),
        3 => const InsightsScreen(),
        4 => const BudgetScreen(),
        _ => const HomeScreen(),
      };

  void _onItemTapped(int index) {
    if (index != _selectedIndex) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    setState(() {
      _pages[index] ??= _pageForIndex(index);
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<ThemeProvider>().language;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: DotMatrixPainter(
              dotColor:
                  isDark ? const Color(0xFF294132) : const Color(0xFFDCE7C4),
            ),
          ),
          IndexedStack(
            index: _selectedIndex,
            children:
                _pages.map((page) => page ?? const SizedBox.shrink()).toList(),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Icons.shopping_basket_outlined),
            activeIcon: Icon(Icons.shopping_basket),
            label: AppTranslations.getText('shop', language),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.directions_bus_outlined),
            activeIcon: Icon(Icons.directions_bus),
            label: AppTranslations.getText('fare', language),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_outlined),
            activeIcon: Icon(Icons.history),
            label: AppTranslations.getText('history', language),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.insights_outlined),
            activeIcon: Icon(Icons.insights),
            label: AppTranslations.getText('insights', language),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.money_outlined),
            activeIcon: Icon(Icons.money),
            label: AppTranslations.getText('budget', language),
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor:
            isDark ? const Color(0xFFBFE68C) : const Color(0xFF176B3A),
        unselectedItemColor:
            isDark ? const Color(0xFF809188) : const Color(0xFF73805F),
        backgroundColor:
            isDark ? const Color(0xFF102016) : const Color(0xFFF8FAED),
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}

class DotMatrixPainter extends CustomPainter {
  DotMatrixPainter({required this.dotColor});

  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = dotColor;
    const spacing = 12.0;
    const radius = 0.75;

    for (double y = 6; y < size.height; y += spacing) {
      for (double x = 6; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(DotMatrixPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}
