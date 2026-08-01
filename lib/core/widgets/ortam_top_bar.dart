import 'package:flutter/material.dart';
import 'package:ortam_app/core/widgets/notification_button.dart';
import 'package:ortam_app/core/widgets/ortam_logo.dart';

class OrtamTopBar extends StatelessWidget {
  const OrtamTopBar({this.trailing, super.key});

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const OrtamLogo(),
        const Spacer(),
        if (trailing != null) trailing!,
        if (trailing != null) const SizedBox(width: 4),
        const NotificationButton(),
      ],
    );
  }
}
