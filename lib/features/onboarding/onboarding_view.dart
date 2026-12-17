import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';

class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key});

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  static const int _pageCount = 3;

  final PageController _pageController = PageController();
  final TextEditingController _nameController = TextEditingController();
  int _currentPage = 0;
  bool _hasEditedName = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(preferencesStateProvider);
    if (prefs.userName.trim().isNotEmpty && prefs.userName != 'User') {
      _nameController.text = prefs.userName;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Duration _motionDuration(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
  }

  Future<void> _goToPage(int page) async {
    final target = page.clamp(0, _pageCount - 1);
    final duration = _motionDuration(context);
    if (duration == Duration.zero) {
      _pageController.jumpToPage(target);
    } else {
      await _pageController.animateToPage(
        target,
        duration: duration,
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _acknowledgePermissionAndContinue() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(preferencesStateProvider.notifier)
          .setStoragePermissionAcknowledged(true);
      if (mounted) {
        await _goToPage(2);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _complete({bool openAddFriend = false}) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final wasCompleted = ref
          .read(preferencesStateProvider)
          .hasCompletedOnboarding;
      final enteredName = _nameController.text.trim();
      await ref
          .read(preferencesStateProvider.notifier)
          .completeOnboarding(
            userName: enteredName.isNotEmpty ? enteredName : null,
          );

      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router == null) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
        return;
      }

      if (openAddFriend) {
        if (wasCompleted && router.canPop()) {
          router.pop();
          router.push('/friends/new');
        } else {
          router.go('/dashboard');
          router.push('/friends/new');
        }
      } else {
        if (wasCompleted && router.canPop()) {
          router.pop();
        } else {
          router.go('/dashboard');
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(preferencesStateProvider, (prev, next) {
      if (!_hasEditedName &&
          next.userName.trim().isNotEmpty &&
          next.userName != 'User' &&
          _nameController.text.isEmpty) {
        _nameController.text = next.userName;
      }
    });

    final prefs = ref.watch(preferencesStateProvider);
    final isDark = AppColors.isDark(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_currentPage > 0)
                    IconButton(
                      tooltip: 'Previous step',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: _isSubmitting
                          ? null
                          : () => _goToPage(_currentPage - 1),
                    )
                  else
                    const SizedBox(width: 48, height: 48),
                  Flexible(
                    child: Text(
                      'Step ${_currentPage + 1} of $_pageCount',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isSubmitting ? null : () => _complete(),
                    child: Text(
                      'Skip',
                      style: TextStyle(
                        color: AppColors.textSecondary(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (index) =>
                      setState(() => _currentPage = index),
                  children: [
                    _buildHighlightsPage(context, isDark),
                    _buildPrivacyPage(
                      context,
                      isDark,
                      acknowledged: prefs.localStoragePermissionAcknowledged,
                    ),
                    _buildSetupPage(context, isDark),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pageCount,
                  (index) => AnimatedContainer(
                    duration: _motionDuration(context),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _currentPage == index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _currentPage == index
                          ? AppColors.primary
                          : AppColors.cardBorder(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _buildFooterActions(context),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepFrame({
    required BuildContext context,
    required Widget child,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [child],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIconHalo(
    BuildContext context, {
    required IconData icon,
    required bool isDark,
  }) {
    return ExcludeSemantics(
      child: Container(
        width: 112,
        height: 112,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.12),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 56,
          color: isDark ? AppColors.primaryLight : AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildHighlightsPage(BuildContext context, bool isDark) {
    return _buildStepFrame(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildIconHalo(context, icon: Icons.payments_rounded, isDark: isDark),
          const SizedBox(height: 28),
          Text(
            'Track Debts & Credits Easily',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary(context),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Quickly add and manage money owed between you and your friends.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 24),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _HighlightRow(
                  icon: Icons.arrow_upward_rounded,
                  iconColor: AppColors.creditForeground(context),
                  badgeColor: AppColors.creditSurface(context),
                  title: AppStrings.owedToYou,
                  subtitle: 'Track money friends owe back to you.',
                ),
                const SizedBox(height: 12),
                _HighlightRow(
                  icon: Icons.arrow_downward_rounded,
                  iconColor: AppColors.debtForeground(context),
                  badgeColor: AppColors.debtSurface(context),
                  title: AppStrings.youOwe,
                  subtitle: 'Stay on top of shared bills you owe.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyPage(
    BuildContext context,
    bool isDark, {
    required bool acknowledged,
  }) {
    return _buildStepFrame(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildIconHalo(context, icon: Icons.lock_rounded, isDark: isDark),
          const SizedBox(height: 28),
          Text(
            'Your Privacy Comes First',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary(context),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'This app is designed for privacy. All your financial data is stored securely and exclusively on your device. No data is ever sent to our servers.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'To save your debts and credits locally, acknowledge device storage access. This is optional and you can continue either way.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary(context),
            ),
          ),
          if (acknowledged) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.creditSurface(context),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: AppColors.creditForeground(context),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Local storage acknowledged',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.creditForeground(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSetupPage(BuildContext context, bool isDark) {
    return _buildStepFrame(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildIconHalo(
            context,
            icon: Icons.person_add_rounded,
            isDark: isDark,
          ),
          const SizedBox(height: 24),
          Text(
            "Let's Get Started!",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary(context),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Track your shared expenses by adding a friend. It's the first step to keeping your finances balanced.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => _hasEditedName = true,
            decoration: const InputDecoration(
              labelText: 'Your Name (Optional)',
              hintText: 'e.g. Alex',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterActions(BuildContext context) {
    if (_currentPage == 0) {
      return AppButton(
        label: 'Continue',
        onPressed: _isSubmitting ? null : () => _goToPage(1),
      );
    }

    if (_currentPage == 1) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppButton(
            label: 'Acknowledge & Continue',
            icon: Icons.verified_user_outlined,
            isLoading: _isSubmitting,
            onPressed: _acknowledgePermissionAndContinue,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: _isSubmitting ? null : () => _goToPage(2),
              child: const Text('Maybe Later'),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          label: 'Add Your First Friend',
          icon: Icons.group_add_rounded,
          isLoading: _isSubmitting,
          onPressed: () => _complete(openAddFriend: true),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: _isSubmitting ? null : () => _complete(),
            child: const Text('Skip for now'),
          ),
        ),
      ],
    );
  }
}

class _HighlightRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color badgeColor;
  final String title;
  final String subtitle;

  const _HighlightRow({
    required this.icon,
    required this.iconColor,
    required this.badgeColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(24),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary(context),
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
