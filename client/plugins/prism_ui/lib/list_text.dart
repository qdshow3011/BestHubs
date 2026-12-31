import 'package:flutter/widgets.dart';
import 'package:prism_ui/typography.dart';

enum ListTextScale {
  regular(
    title: AppTextStyle.body,
    subtitle: AppTextStyle.subheadline,
    header: AppTextStyle.headline,
  ),
  compact(
    title: AppTextStyle.subheadline,
    subtitle: AppTextStyle.footnote,
    header: AppTextStyle.subheadline,
  ),

  /// One point below [regular] on every row role (v0.2.41 我的 /
  /// 奖励中心）: title 17->16, subtitle 15->14, header 17->16.
  small(
    title: AppTextStyle.callout,
    subtitle: AppTextStyle.subheadlineSmall,
    header: AppTextStyle.headlineSmall,
  );

  const ListTextScale({
    required this.title,
    required this.subtitle,
    required this.header,
  });

  final AppTextStyle title;
  final AppTextStyle subtitle;
  final AppTextStyle header;
}

class ListTextScope extends InheritedWidget {
  const ListTextScope({super.key, required this.scale, required super.child});

  final ListTextScale scale;

  static ListTextScale of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListTextScope>()?.scale ??
      ListTextScale.regular;

  @override
  bool updateShouldNotify(ListTextScope oldWidget) => scale != oldWidget.scale;
}
