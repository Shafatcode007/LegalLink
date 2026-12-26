import 'package:flutter/material.dart';

import '../shared.dart';

class DashboardActions extends StatelessWidget {
  const DashboardActions({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 660 ? 2 : 1;
      final width = (box.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class DashboardAction extends StatelessWidget {
  const DashboardAction({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.highlight = false,
    super.key,
  });

  final IconData icon;
  final String title, description;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      color: highlight ? AppColors.brassWash : AppColors.parchmentElevated,
      child: ListTile(
        minTileHeight: 90,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: DecoratedBox(
          decoration: BoxDecoration(
            color: highlight
                ? AppColors.parchmentElevated
                : AppColors.brassWash,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: AppColors.brass),
          ),
        ),
        title: Text(
          title,
          style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
