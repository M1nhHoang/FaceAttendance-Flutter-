import 'package:flutter/widgets.dart';

/// The app's one route observer, and the reason it has to be shared.
///
/// A [RouteObserver] only hears about navigation if it is handed to the
/// `Navigator` through `MaterialApp.navigatorObservers`. Before this file there
/// were two of them -- one declared in `home_page.dart`, another in
/// `identification_page.dart` -- and `navigatorObservers` appeared nowhere in
/// the project at all. Both camera screens called `subscribe`, neither observer
/// was ever attached, and `RouteAware`'s callbacks are empty by default, so the
/// subscriptions did exactly nothing for as long as they had existed.
///
/// That is not a tidiness problem. Those screens use `didPopNext` to re-open the
/// camera when they come back to the front: three screens in this app take the
/// device, and whichever is pushed on top takes it away. Without the observer
/// attached, returning left a torn-down controller behind a preview that never
/// came back, and only killing the app fixed it.
///
/// One instance, registered once in `main.dart`. A second observer would be a
/// second silent failure, because whichever one is not in `navigatorObservers`
/// simply never fires.
final RouteObserver<ModalRoute<dynamic>> routeObserver =
    RouteObserver<ModalRoute<dynamic>>();
