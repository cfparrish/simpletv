/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import '../tv_design.dart';
import '../widgets/tv_action_button.dart';

/// The loading, error and honest empty states of a page.
class StatePanel extends StatelessWidget {
  const StatePanel({
    super.key,
    required this.metrics,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final TvMetrics metrics;
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: metrics.px(860),
          height: metrics.px(258),
          padding: EdgeInsets.all(metrics.px(28)),
          decoration: BoxDecoration(
            color: const Color(0x8A0C1016),
            border: Border.all(color: TvColors.hairline),
            borderRadius: BorderRadius.circular(metrics.px(24)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: TvColors.muted, size: metrics.px(38)),
              SizedBox(height: metrics.px(14)),
              Text(
                title,
                textAlign: TextAlign.center,
                style: tvText(size: metrics.px(28), weight: FontWeight.w700),
              ),
              SizedBox(height: metrics.px(8)),
              Text(
                message,
                textAlign: TextAlign.center,
                style: tvText(
                  size: metrics.px(20),
                  weight: FontWeight.w500,
                  color: TvColors.muted,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                SizedBox(height: metrics.px(18)),
                TvActionButton(
                  label: actionLabel!,
                  metrics: metrics,
                  onPressed: onAction!,
                ),
              ],
            ],
          ),
        ),
      );
}
