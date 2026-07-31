import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:Lexora/providers.dart';
import 'package:Lexora/chat_screen.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AssetsManager {
  static const String imagePath = "assets/images";
  static const String userImage = "$imagePath/lawyer_icon.png";
  static const String appImage = "$imagePath/law_app_logo.png";
  static const String botImage = "$imagePath/justincase_logo.png";
}

Color scaffoldBackgroundColor = const Color(0xFF343541);
Color cardColor = const Color(0xFF444654);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  runApp(const LexoraApp());
}

class LexoraApp extends StatelessWidget {
  const LexoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: "Lexora",
        theme: ThemeData(
          scaffoldBackgroundColor: const Color(0xFF292A37),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF454C5A),
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}

/* ────────────────────────────────────────────────
   SPLASH SCREEN
   ──────────────────────────────────────────────── */
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  // Scale + fade for the logo
  late final AnimationController _logoCtrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;

  // Fade for title text
  late final AnimationController _textCtrl;
  late final Animation<double> _textOpacity;
  late final Animation<Offset> _textSlide;

  // Fade for tagline
  late final AnimationController _tagCtrl;
  late final Animation<double> _tagOpacity;

  // Shimmer pulse on the gavel ring
  late final AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();

    // Logo pop
    _logoCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _logoScale = CurvedAnimation(parent: _logoCtrl, curve: Curves.elasticOut)
        .drive(Tween(begin: 0.0, end: 1.0));
    _logoOpacity = CurvedAnimation(parent: _logoCtrl, curve: Curves.easeIn)
        .drive(Tween(begin: 0.0, end: 1.0));

    // Title slide-up
    _textCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _textOpacity = CurvedAnimation(parent: _textCtrl, curve: Curves.easeIn)
        .drive(Tween(begin: 0.0, end: 1.0));
    _textSlide = CurvedAnimation(parent: _textCtrl, curve: Curves.easeOut)
        .drive(Tween(begin: const Offset(0, 0.3), end: Offset.zero));

    // Tagline fade
    _tagCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _tagOpacity = CurvedAnimation(parent: _tagCtrl, curve: Curves.easeIn)
        .drive(Tween(begin: 0.0, end: 1.0));

    // Continuous shimmer
    _shimmerCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1800))
      ..repeat(reverse: true);

    _runSequence();
  }

  Future<void> _runSequence() async {
    await Future.delayed(const Duration(milliseconds: 200));
    _logoCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 500));
    _textCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 350));
    _tagCtrl.forward();
    // Navigate after full intro
    await Future.delayed(const Duration(milliseconds: 1600));
    if (mounted) {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (_, __, ___) => const ChatScreen(),
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );
    }
  }

  @override
  void dispose() {
    _logoCtrl.dispose();
    _textCtrl.dispose();
    _tagCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF292A37),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Animated logo ring ──
            AnimatedBuilder(
              animation: Listenable.merge([_logoCtrl, _shimmerCtrl]),
              builder: (_, __) {
                final shimmerAlpha =
                ((_shimmerCtrl.value * 0.35) + 0.15).clamp(0.0, 1.0);
                return Opacity(
                  opacity: _logoOpacity.value,
                  child: Transform.scale(
                    scale: _logoScale.value,
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF444654),
                        border: Border.all(
                          color: Color.fromRGBO(
                              193, 214, 252, shimmerAlpha),
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color.fromRGBO(
                                193, 214, 252, shimmerAlpha * 0.6),
                            blurRadius: 28,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Image.asset(
                          AssetsManager.appImage,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 28),

            // ── App name ──
            FadeTransition(
              opacity: _textOpacity,
              child: SlideTransition(
                position: _textSlide,
                child: const Text(
                  "LEXORA",
                  style: TextStyle(
                    color: Color.fromARGB(255, 193, 214, 252),
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 10,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // ── Tagline ──
            FadeTransition(
              opacity: _tagOpacity,
              child: const Text(
                "Your AI Legal Companion",
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 14,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
