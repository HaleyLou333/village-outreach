import 'package:flutter/material.dart';

/// Tracks the root navigator so an authentication boundary can remove private
/// routes, including dialogs and routes with a back-navigation guard, without
/// animating their content back onto the screen.
class AuthRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> _routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = _routes.indexWhere((route) => route == oldRoute);
    if (index >= 0) {
      if (newRoute == null) {
        _routes.removeAt(index);
      } else {
        _routes[index] = newRoute;
      }
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
  }

  void clearAboveRoot() {
    final nav = navigator;
    if (nav == null) return;
    // Copy before removal: didRemove mutates the tracked list.
    for (final route in _routes.reversed.toList()) {
      if (route.navigator == nav && route.isActive && !route.isFirst) {
        nav.removeRoute(route);
      }
    }
  }
}
