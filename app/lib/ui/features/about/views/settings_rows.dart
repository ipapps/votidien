import 'package:flutter/material.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

/// A card of settings, like the settings of the phone: a title above, rows
/// inside, a thin line between two rows.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({required this.rows, this.title, super.key});

  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (title case final title?) SectionTitle(title),
        Material(
          color: baroWhite,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: baroLine, width: 1.5),
          ),
          child: Column(
            children: [
              for (final (index, row) in rows.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, thickness: 1, color: baroLine),
                row,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One row that does something when touched.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon = Icons.chevron_right,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: _Words(title: title, subtitle: subtitle),
              ),
              Icon(icon, color: baroMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row with a switch.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: _Words(title: title, subtitle: subtitle),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({required this.title, required this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          title,
          style: bodyStyle(17, weight: FontWeight.w600, color: baroBlue),
        ),
        if (subtitle case final subtitle?)
          Text(subtitle, style: bodyStyle(15, color: baroMuted)),
      ],
    );
  }
}
