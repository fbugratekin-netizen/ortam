import 'package:flutter/material.dart';

class OrtamPage extends StatelessWidget {
  const OrtamPage({
    required this.slivers,
    this.scrollKey,
    this.topPadding = 16,
    super.key,
  });

  final List<Widget> slivers;
  final Key? scrollKey;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 96;
    return CustomScrollView(
      key: scrollKey,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: topPadding),
          sliver: SliverList.list(children: slivers),
        ),
        SliverToBoxAdapter(child: SizedBox(height: bottom)),
      ],
    );
  }
}
