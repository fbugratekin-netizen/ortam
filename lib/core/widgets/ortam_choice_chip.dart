import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class OrtamChoiceChip extends StatelessWidget {
  const OrtamChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    required this.accentColor,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Color accentColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onSelected != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.52,
        duration: const Duration(milliseconds: 160),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? () => onSelected!(!selected) : null,
            borderRadius: BorderRadius.circular(15),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 42),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                gradient: selected
                    ? LinearGradient(
                        colors: [
                          accentColor.withValues(alpha: 0.28),
                          accentColor.withValues(alpha: 0.11),
                        ],
                      )
                    : null,
                color: selected ? null : OrtamColors.surfaceRaised,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: selected
                      ? accentColor.withValues(alpha: 0.72)
                      : OrtamColors.border,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.16),
                          blurRadius: 13,
                          spreadRadius: -7,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected)
                    Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: accentColor,
                    )
                  else if (icon != null)
                    Icon(
                      icon,
                      size: 17,
                      color: OrtamColors.textSecondary,
                    ),
                  if (selected || icon != null) const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? OrtamColors.textPrimary
                          : OrtamColors.textSecondary,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
