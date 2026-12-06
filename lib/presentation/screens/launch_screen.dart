import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';

class LaunchScreen extends StatefulWidget {
  const LaunchScreen({super.key, required this.showOnboarding});
  final bool showOnboarding;
  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<Offset> _translation;
  bool _didProceed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = Tween<double>(begin: 0, end: 1).animate(curve);
    _scale = Tween<double>(begin: .96, end: 1).animate(curve);
    _translation = Tween<Offset>(
      begin: const Offset(0, .08),
      end: Offset.zero,
    ).animate(curve);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _proceed();
        return;
      }
      _controller.forward().whenComplete(_proceed);
    });
  }

  void _proceed() {
    if (!mounted || _didProceed) return;
    _didProceed = true;
    context.go(widget.showOnboarding ? '/onboarding' : '/');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final shortestSide = MediaQuery.sizeOf(context).shortestSide;
                final logoSize = shortestSide.clamp(96.0, 168.0).toDouble();
                return RepaintBoundary(
                  child: FadeTransition(
                    opacity: _opacity,
                    child: SlideTransition(
                      position: _translation,
                      child: ScaleTransition(
                        scale: _scale,
                        child: Image.asset(
                          'assets/images/appicon.png',
                          width: logoSize,
                          height: logoSize,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          semanticLabel: 'Future Times Events',
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
}
