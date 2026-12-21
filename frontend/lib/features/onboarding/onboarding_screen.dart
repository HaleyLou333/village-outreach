import 'package:flutter/material.dart';

import '../../core/localization/app_language.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onFinished,
    this.allowRoutePop = false,
  });
  final VoidCallback onFinished;
  final bool allowRoutePop;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  static const _icons = [
    Icons.groups,
    Icons.volunteer_activism,
    Icons.location_on,
    Icons.menu_book,
    Icons.notifications_active,
    Icons.shield,
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _move(int page) {
    _controller.jumpToPage(page);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final pages = s.onboardingPages;
    return PopScope(
      canPop: widget.allowRoutePop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) widget.onFinished();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(s.onboardingTitle),
          actions: [
            TextButton(
              onPressed: widget.onFinished,
              child: Text(s.onboardingSkip),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        s.onboardingProgress(_page + 1, pages.length),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: (_page + 1) / pages.length,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: pages.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, index) => SingleChildScrollView(
                    key: PageStorageKey(index),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (index == 0)
                          Image.asset(
                            'assets/brand/logo.png',
                            height: 100,
                            semanticLabel: s.brandLogoLabel,
                          )
                        else
                          ExcludeSemantics(
                            child: Icon(
                              _icons[index],
                              size: 88,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        const SizedBox(height: 24),
                        Semantics(
                          header: true,
                          child: Text(
                            pages[index].$1,
                            style: theme.textTheme.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          pages[index].$2,
                          style: theme.textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton(
                      onPressed: _page == pages.length - 1
                          ? widget.onFinished
                          : () => _move(_page + 1),
                      child: Text(
                        _page == pages.length - 1
                            ? s.onboardingStart
                            : s.onboardingNext,
                      ),
                    ),
                    if (_page > 0)
                      OutlinedButton(
                        onPressed: () => _move(_page - 1),
                        child: Text(s.onboardingBack),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
