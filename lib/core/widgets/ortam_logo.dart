import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class OrtamLogo extends StatelessWidget {
  const OrtamLogo({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 24 : 30,
          height: compact ? 20 : 25,
          decoration: BoxDecoration(
            border: Border.all(color: OrtamColors.brand, width: 2.4),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Transform.translate(
              offset: const Offset(-1, 4),
              child: Container(
                width: 8,
                height: 7,
                decoration: const BoxDecoration(
                  color: OrtamColors.brand,
                  borderRadius: BorderRadius.only(
                    bottomRight: Radius.circular(7),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          'ORTAM',
          style: TextStyle(
            color: OrtamColors.textPrimary,
            fontSize: compact ? 19 : 23,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.8,
          ),
        ),
      ],
    );
  }
}
