import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_branding.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const _slides = [
    (
      image: 'client_directory.webp',
      title: 'All your clients & agencies in one place',
      description: 'Manage multiple insurers, customer profiles, and active policies from one unified directory.',
    ),
    (
      image: 'upcoming_dues.webp',
      title: 'Track dues & notify instantly',
      description:
          'Track upcoming renewals and send instant WhatsApp reminders.',
    ),
    (
      image: 'policy_summary.webp',
      title: 'Instant client service & PDF sharing',
      description: 'Share concise policy summaries, claim helplines, and renewal PDFs instantly on the go.',
    ),
  ];

  late final AnimationController _timer;
  late final AppLifecycleListener _lifecycle;
  late final _pages = PageController(
    onAttach: (position) =>
        position.isScrollingNotifier.addListener(_updateTimer),
    onDetach: (position) =>
        position.isScrollingNotifier.removeListener(_updateTimer),
  );
  final _touches = <int>{};
  var _page = 0;
  var _autoAdvance = false;

  bool get _isLastPage => _page == _slides.length - 1;
  bool get _isScrolling =>
      _pages.hasClients && _pages.position.isScrollingNotifier.value;

  @override
  void initState() {
    super.initState();
    _timer =
        AnimationController(vsync: this, duration: const Duration(seconds: 8))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) _next();
          });
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _updateTimer());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _autoAdvance =
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    _updateTimer();
  }

  void _updateTimer() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (_autoAdvance &&
        _touches.isEmpty &&
        !_isScrolling &&
        (state == null || state == AppLifecycleState.resumed)) {
      if (!_timer.isAnimating && !_timer.isCompleted) _timer.forward();
    } else {
      _timer.stop();
    }
  }

  void _next() {
    if (!_pages.hasClients || _isScrolling) return;
    if (_isLastPage) {
      _finish();
      return;
    }
    _timer.reset();
    if (_autoAdvance) {
      unawaited(
        _pages.animateToPage(
          _page + 1,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOutCubic,
        ),
      );
    } else {
      _pages.jumpToPage(_page + 1);
    }
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    _timer.reset();
    _updateTimer();
  }

  void _releaseTouch(PointerEvent event) {
    _touches.remove(event.pointer);
    _updateTimer();
  }

  void _finish() {
    _timer.stop();
    widget.onComplete();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pages.dispose();
    _timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: appSurfaceColor,
      body: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        child: Center(
          child: SizedBox(
            width: 426,
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontFamily: 'Instrument Sans'),
              child: Column(
                children: [
                  _header(),
                  Expanded(
                    child: Listener(
                      onPointerDown: (event) {
                        _touches.add(event.pointer);
                        _updateTimer();
                      },
                      onPointerUp: _releaseTouch,
                      onPointerCancel: _releaseTouch,
                      child: PageView.builder(
                        controller: _pages,
                        allowImplicitScrolling: true,
                        onPageChanged: _onPageChanged,
                        itemCount: _slides.length,
                        itemBuilder: (_, page) => _content(page),
                      ),
                    ),
                  ),
                  _controls(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      spacing: 4,
      children: [
        SvgPicture.asset(
          'assets/icons/app_icon.svg',
          width: 36,
          height: 36,
          excludeFromSemantics: true,
        ),
        const Expanded(
          child: Text(
            appName,
            style: TextStyle(
              color: appThemeColor,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              fontVariations: [FontVariation.weight(700)],
            ),
          ),
        ),
        TextButton(
          onPressed: _finish,
          child: const Text(
            'Skip',
            style: TextStyle(fontFamily: 'Instrument Sans', fontSize: 16),
          ),
        ),
      ],
    );
  }

  Widget _content(int page) {
    final slide = _slides[page];
    return LayoutBuilder(
      builder: (context, constraints) {
        final copy = Column(
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(
                slide.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: const Color(0xFF122238),
                  fontSize: (constraints.maxWidth / 10).clamp(26, 32),
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation.weight(700)],
                  height: 1.13,
                ),
              ),
            ),
            Text(
              slide.description,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: appTextColor,
                fontSize: 17,
                height: 1.4,
              ),
            ),
          ],
        );

        return SingleChildScrollView(
          key: ValueKey(page),
          primary: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Image.asset(
                  'assets/onboarding/${slide.image}',
                  width: constraints.maxWidth,
                  height: (constraints.maxHeight * .62).clamp(0, 374),
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: copy,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _controls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(
          label: 'Page ${_page + 1} of ${_slides.length}',
          child: Row(
            spacing: 7,
            children: [
              for (var index = 0; index < _slides.length; index++)
                Container(
                  width: index == _page ? 25 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: index == _page ? appThemeColor : appSandColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 62,
                child: AnimatedBuilder(
                  animation: _timer,
                  builder: (context, _) => CircularProgressIndicator(
                    value: _timer.value,
                    color: appThemeColor,
                    backgroundColor: appSandColor,
                    strokeWidth: 2,
                    strokeCap: StrokeCap.round,
                    trackGap: 0,
                  ),
                ),
              ),
            ),
            SizedBox.square(
              dimension: 50,
              child: IconButton.filled(
                onPressed: _next,
                tooltip: _isLastPage ? 'Continue to sign in' : 'Next',
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
