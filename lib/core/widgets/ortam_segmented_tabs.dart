import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class OrtamTabItem {
  const OrtamTabItem({
    required this.label,
    this.icon,
  });

  final String label;
  final IconData? icon;
}

class OrtamSegmentedTabs extends StatelessWidget {
  const OrtamSegmentedTabs({
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    required this.accentColor,
    this.compact = false,
    super.key,
  })  : assert(items.length > 1),
        assert(selectedIndex >= 0),
        assert(selectedIndex < items.length);

  final List<OrtamTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Sekme seçimi',
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: OrtamColors.surfaceRaised.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OrtamColors.borderSoft),
        ),
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++)
              Expanded(
                child: _OrtamTabButton(
                  item: items[index],
                  selected: index == selectedIndex,
                  accentColor: accentColor,
                  compact: compact,
                  onTap: () => onChanged(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrtamTabButton extends StatelessWidget {
  const _OrtamTabButton({
    required this.item,
    required this.selected,
    required this.accentColor,
    required this.compact,
    required this.onTap,
  });

  final OrtamTabItem item;
  final bool selected;
  final Color accentColor;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              constraints: BoxConstraints(minHeight: compact ? 42 : 48),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 10,
                vertical: compact ? 8 : 10,
              ),
              decoration: BoxDecoration(
                gradient: selected
                    ? LinearGradient(
                        colors: [
                          accentColor.withValues(alpha: 0.34),
                          accentColor.withValues(alpha: 0.14),
                        ],
                      )
                    : null,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? accentColor.withValues(alpha: 0.72)
                      : Colors.transparent,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.18),
                          blurRadius: 16,
                          spreadRadius: -6,
                        ),
                      ]
                    : null,
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  color: selected
                      ? OrtamColors.textPrimary
                      : OrtamColors.textSecondary,
                  fontSize: compact ? 12 : 13,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.icon != null) ...[
                      Icon(
                        item.icon,
                        size: compact ? 16 : 18,
                        color:
                            selected ? accentColor : OrtamColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
