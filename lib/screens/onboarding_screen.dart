import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../widgets/price_tag_icon.dart';
import 'home_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  static const _pages = <_PageData>[
    _PageData(
      title: 'PriceSphere',
      description: 'Compare prices, track your own purchases, share deals with others and save more.',
    ),
    _PageData(
      title: 'Compare Prices',
      description: 'Find the best price across stores before you buy and never overpay again.',
    ),
    _PageData(
      title: 'Share Deals',
      description: 'Track what you spend and share great deals with friends and the community.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onGetStarted() {
    // Replace so the user can't go back to onboarding from Home.
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width, 560.0);
    // The design was measured on a 342 px wide mockup; sizes scale from it.
    final s = (width / 342).clamp(0.9, 1.4);

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF055C55), Color(0xFF004640)],
            ),
          ),
          child: Stack(
            children: [
              // Big circle, bottom left.
              Positioned(
                left: -152 * s,
                bottom: -126 * s,
                child: _circle(330 * s, const [
                  Color(0xFF5DBC82),
                  Color(0xFF42B07B),
                  Color(0xFF138865),
                ]),
              ),
              // Small lime circle, bottom right.
              Positioned(
                right: -83 * s,
                bottom: -95 * s,
                child: _circle(164 * s, const [
                  Color(0xFFC8F39C),
                  Color(0xFFA6EA70),
                ]),
              ),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        SizedBox(
                          height: 162 * s,
                          child: Image.asset(
                            'assets/logos/logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                PriceTagIcon(size: 162 * s),
                          ),
                        ),
                        SizedBox(height: 17 * s),
                        Expanded(
                          flex: 5,
                          child: PageView.builder(
                            controller: _controller,
                            itemCount: _pages.length,
                            onPageChanged: (i) =>
                                setState(() => _currentPage = i),
                            itemBuilder: (_, i) =>
                                _OnboardPage(data: _pages[i], scale: s),
                          ),
                        ),
                        _dots(s),
                        SizedBox(height: 48 * s),
                        FractionallySizedBox(
                          widthFactor: 0.75,
                          child: SizedBox(
                            height: 60 * s,
                            child: ElevatedButton(
                              onPressed: _onGetStarted,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFEFDFC),
                                foregroundColor: const Color(0xFF152A2A),
                                elevation: 4,
                                shadowColor: Colors.black38,
                                padding: EdgeInsets.zero,
                                shape: const StadiumBorder(),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Get Started',
                                      style: TextStyle(
                                        fontSize: 20 * s,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 10 * s),
                                    Icon(Icons.arrow_forward, size: 24 * s),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 46 * s),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dots(double s) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_pages.length, (i) {
        final active = i == _currentPage;
        final size = (active ? 12 : 10) * s;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: EdgeInsets.symmetric(horizontal: 7 * s),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.35),
          ),
        );
      }),
    );
  }

  Widget _circle(double size, List<Color> colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
    );
  }
}

class _PageData {
  const _PageData({required this.title, required this.description});

  final String title;
  final String description;
}

class _OnboardPage extends StatelessWidget {
  const _OnboardPage({required this.data, required this.scale});

  final _PageData data;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        return Align(
          alignment: Alignment.topCenter,
          // Shrinks the text a little on very short screens instead of
          // overflowing.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: box.maxWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 42 * scale,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5 * scale,
                    ),
                  ),
                  SizedBox(height: 34 * scale),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: box.maxWidth * 0.16,
                    ),
                    child: Text(
                      data.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20.5 * scale,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
