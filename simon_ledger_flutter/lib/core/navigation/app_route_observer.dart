import 'package:flutter/widgets.dart';

/// App-wide route change notifier. Lightweight widgets such as coachmarks use
/// it to hide when a dialog or sheet covers their page without polling.
class AppRouteObserver extends NavigatorObserver {
  AppRouteObserver._();

  static final AppRouteObserver instance = AppRouteObserver._();

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  void _notify() => revision.value++;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _notify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _notify();
  }
}
