import 'package:flutter/material.dart';

import '../../ui/redesign/rd_widgets.dart';

/// Settings section: surface-2 card with a 15/600 heading.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    required this.compact,
    required this.title,
    required this.children,
    super.key,
  });

  final bool compact;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return RdCard(
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: RdText.sectionTitle),
          ),
          SizedBox(height: compact ? 10 : 12),
          ...children,
        ],
      ),
    );
  }
}
