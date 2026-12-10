import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:warehouse_project/Pages/login_page.dart';
import 'package:warehouse_project/Pages/main_page.dart';
import 'core/supabase_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = supabase.auth.currentSession;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Inventa',
      builder: (context, child) {
        return _MobileDeviceFrame(
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7FE),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1D61E7),
          primary: const Color(0xFF1D61E7),
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF4F7FE),
          foregroundColor: Color(0xFF1B2559),
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1B2559),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE9EDF7)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF1D61E7), width: 1.5),
          ),
        ),
      ),
      home: session != null ? const MainPage() : const LoginPage(),
    );
  }
}

class _MobileDeviceFrame extends StatelessWidget {
  final Widget child;

  const _MobileDeviceFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isWideScreen = kIsWeb && mq.size.width > 540;

    // Jika dibuka langsung dari HP, tampilkan full-screen normal
    if (!isWideScreen) return child;

    const double phoneWidth = 402;
    const double phoneHeight = 844;
    const double bezel = 12;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Lapisan dasar dengan pendaran warna lembut di kiri & kanan
        Container(
          color: const Color(0xFF0F172A),
          child: Stack(
            children: [
              Positioned(
                left: -120,
                top: -80,
                child: _glowOrb(
                  size: 520,
                  color: const Color(0xFF1D61E7).withValues(alpha: 0.35),
                ),
              ),
              Positioned(
                right: -100,
                bottom: -100,
                child: _glowOrb(
                  size: 560,
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.24),
                ),
              ),
              Positioned(
                right: 140,
                top: 90,
                child: _glowOrb(
                  size: 360,
                  color: const Color(0xFF6366F1).withValues(alpha: 0.22),
                ),
              ),
              Positioned(
                left: 160,
                bottom: 80,
                child: _glowOrb(
                  size: 380,
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.18),
                ),
              ),
            ],
          ),
        ),

        // 2. Efek Frosted Blur di seluruh latar belakang kiri-kanan
        BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
          child: Container(
            color: const Color(0xFF0B1120).withValues(alpha: 0.45),
          ),
        ),

        // 3. Bingkai HP di tengah layar
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: phoneWidth + (bezel * 2) + 8,
                height: phoneHeight + (bezel * 2),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Tombol fisik samping
                    Positioned(
                      left: 0,
                      top: 155,
                      child: _sideButton(height: 36),
                    ),
                    Positioned(
                      left: 0,
                      top: 205,
                      child: _sideButton(height: 54),
                    ),
                    Positioned(
                      left: 0,
                      top: 270,
                      child: _sideButton(height: 54),
                    ),
                    Positioned(
                      right: 0,
                      top: 215,
                      child: _sideButton(height: 76),
                    ),

                    // Bodi & Bezel Ponsel
                    Container(
                      width: phoneWidth + (bezel * 2),
                      height: phoneHeight + (bezel * 2),
                      padding: const EdgeInsets.all(bezel),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(52),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.65),
                            blurRadius: 50,
                            offset: const Offset(0, 26),
                          ),
                          BoxShadow(
                            color:
                                const Color(0xFF38BDF8).withValues(alpha: 0.18),
                            blurRadius: 72,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(40),
                        child: Stack(
                          children: [
                            // Layar Aplikasi Flutter
                            MediaQuery(
                              data: mq.copyWith(
                                size: const Size(phoneWidth, phoneHeight),
                                padding:
                                    const EdgeInsets.only(top: 42, bottom: 18),
                                viewPadding:
                                    const EdgeInsets.only(top: 42, bottom: 18),
                              ),
                              child: child,
                            ),

                            // Status Bar & Dynamic Island
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: 40,
                              child: IgnorePointer(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        '09:41',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F172A),
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      Container(
                                        width: 104,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: Colors.black,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        alignment: Alignment.centerRight,
                                        padding:
                                            const EdgeInsets.only(right: 10),
                                        child: Container(
                                          width: 9,
                                          height: 9,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1E293B),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: const Color(0xFF334155),
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Row(
                                        children: [
                                          Icon(
                                              Icons.signal_cellular_alt_rounded,
                                              size: 14,
                                              color: Color(0xFF0F172A)),
                                          SizedBox(width: 4),
                                          Icon(Icons.wifi_rounded,
                                              size: 14,
                                              color: Color(0xFF0F172A)),
                                          SizedBox(width: 4),
                                          Icon(Icons.battery_full_rounded,
                                              size: 15,
                                              color: Color(0xFF0F172A)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Home Indicator Bawah
                            Positioned(
                              bottom: 7,
                              left: 0,
                              right: 0,
                              child: IgnorePointer(
                                child: Center(
                                  child: Container(
                                    width: 124,
                                    height: 4.5,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _glowOrb({required double size, required Color color}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }

  Widget _sideButton({required double height}) {
    return Container(
      width: 4,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF475569),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
