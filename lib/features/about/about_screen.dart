import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../core/app_splash_mark.dart';
import '../../l10n/strings.dart';
import '../../core/m3_surface.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static final _repositoryUrl = Uri.parse(
    'https://github.com/ardevdevts/ascbook',
  );
  static final _licenseUrl = Uri.parse(
    'https://www.gnu.org/licenses/gpl-3.0.html',
  );

  Future<void> _openLink(BuildContext context, Uri url) async {
    final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.aboutOpenLinkFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text(AppStrings.about),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              _Panel(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    const ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(16)),
                      child: AppSplashMark(size: 64),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.appTitle,
                            style: theme.textTheme.titleLargeEmphasized,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.aboutTagline,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _section(
                context,
                title: AppStrings.aboutOverviewSection,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(AppStrings.aboutOverviewDescription),
                    const SizedBox(height: 8),
                    _linkTile(
                      context,
                      icon: AppIcons.code,
                      title: AppStrings.aboutSourceCode,
                      url: _repositoryUrl,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _section(
                context,
                title: AppStrings.aboutStackSection,
                child: const Column(
                  children: [
                    _InfoTile(
                      icon: AppIcons.tune,
                      title: AppStrings.aboutStackFlutter,
                    ),
                    _InfoTile(
                      icon: AppIcons.book,
                      title: AppStrings.aboutStackEpub,
                    ),
                    _InfoTile(
                      icon: AppIcons.book,
                      title: AppStrings.aboutStackPdf,
                    ),
                    _InfoTile(
                      icon: AppIcons.archive,
                      title: AppStrings.aboutStackStorage,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _section(
                context,
                title: AppStrings.aboutLicenseSection,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(AppStrings.aboutProjectLicense),
                    _linkTile(
                      context,
                      icon: AppIcons.info,
                      title: AppStrings.aboutLicenseLink,
                      url: _licenseUrl,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppStrings.aboutThirdPartyLicensesDescription,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: AppStrings.appTitle,
                      ),
                      icon: const AppIcon(AppIcons.info, size: 18),
                      label: const Text(AppStrings.aboutThirdPartyLicenses),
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

  Widget _section(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 4),
          child: Text(title, style: theme.textTheme.titleMediumEmphasized),
        ),
        _Panel(padding: const EdgeInsets.all(16), child: child),
      ],
    );
  }

  Widget _linkTile(
    BuildContext context, {
    required AppIconData icon,
    required String title,
    required Uri url,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: AppIcon(icon, size: 20),
      title: Text(title),
      trailing: AppIcon(AppIcons.chevronRight, size: 18, color: scheme.outline),
      onTap: () => _openLink(context, url),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title});

  final AppIconData icon;
  final String title;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: AppIcon(icon, size: 20), title: Text(title));
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AppCard(padding: padding, child: child);
  }
}
