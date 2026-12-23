import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../l10n/strings.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static final _profileUrl = Uri.parse('https://github.com/ardevdevts');
  static final _repositoryUrl = Uri.parse(
    'https://github.com/ardevdevts/ascbook',
  );
  static final _contributionsUrl = Uri.parse(
    'https://github.com/ardevdevts/ascbook/graphs/contributors',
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
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
          style: IconButton.styleFrom(
            backgroundColor: scheme.surfaceContainerHighest,
            foregroundColor: scheme.onSurface,
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
          ),
          iconSize: 20,
          icon: const Icon(AppIcons.back),
        ),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipOval(
                      child: Image.network(
                        'https://avatars.githubusercontent.com/u/178658346?v=4',
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 64,
                          height: 64,
                          color: scheme.primaryContainer,
                          alignment: Alignment.center,
                          child: Text(
                            AppStrings.aboutInitials,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.aboutTitle,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppStrings.aboutHandle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppStrings.aboutBio,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _linkButton(
                            context,
                            label: AppStrings.aboutGitHubProfile,
                            url: _profileUrl,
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
                title: AppStrings.aboutProjectsSection,
                child: const Text(AppStrings.aboutProjectsDescription),
              ),
              const SizedBox(height: 24),
              _section(
                context,
                title: AppStrings.aboutContributionsSection,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(AppStrings.aboutContributionsSummary),
                    const SizedBox(height: 8),
                    _linkTile(
                      context,
                      icon: AppIcons.graph,
                      title: AppStrings.aboutContributionGraph,
                      url: _contributionsUrl,
                    ),
                    _linkTile(
                      context,
                      icon: AppIcons.library,
                      title: AppStrings.aboutMestioraSource,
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
                      icon: const Icon(AppIcons.info, size: 18),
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
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _Panel(padding: const EdgeInsets.all(16), child: child),
      ],
    );
  }

  Widget _linkButton(
    BuildContext context, {
    required String label,
    required Uri url,
  }) => OutlinedButton.icon(
    onPressed: () => _openLink(context, url),
    icon: const Icon(AppIcons.externalLink, size: 18),
    label: Text(label),
  );

  Widget _linkTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Uri url,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, size: 20),
      title: Text(title),
      trailing: Icon(AppIcons.chevronRight, size: 18, color: scheme.outline),
      onTap: () => _openLink(context, url),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: Icon(icon, size: 20), title: Text(title));
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final surfaces = AppSurfaces.of(context);
    return Material(
      color: surfaces.surface2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: surfaces.hairline, width: 0.6),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
