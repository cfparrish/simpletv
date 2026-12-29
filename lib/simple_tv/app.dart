/* Simple TV - GPL-3.0-or-later */

import 'package:flutter/material.dart';

import 'domain/models.dart';
import 'domain/repositories.dart';
import 'presentation/app_tiles.dart';
import 'presentation/home_screen.dart';
import 'presentation/tv_design.dart';

class SimpleTvApp extends StatelessWidget {
  const SimpleTvApp({
    super.key,
    required this.dependencies,
    this.initialDestination = HomeDestination.forYou,
    this.fixedNow,
    this.warmUp = false,
  });

  final SimpleTvDependencies dependencies;
  final HomeDestination initialDestination;
  final DateTime? fixedNow;

  /// See [SimpleTvScreen.warmUp].
  final bool warmUp;

  @override
  Widget build(BuildContext context) => AppIconScope(
        source: dependencies.appIcons,
        child: MaterialApp(
          title: 'Simple TV',
          debugShowCheckedModeBanner: false,
          theme: buildTvTheme(),
          home: SimpleTvScreen(
            dependencies: dependencies,
            initialDestination: initialDestination,
            fixedNow: fixedNow,
            warmUp: warmUp,
          ),
        ),
      );
}
