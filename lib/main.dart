/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 * Modified 2026 for Simple TV by the Simple TV contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:ui';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'simple_tv/app.dart';
import 'simple_tv/data/fixture_repositories.dart';
import 'simple_tv/data/production_repositories.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Keep decoded artwork bounded for older TV hardware.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 48 * 1024 * 1024
    ..maximumSize = 72;

  FlutterError.onError = FlutterError.presentError;
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Platform error: $error');
    return true;
  };

  const useFixtures = bool.fromEnvironment('SIMPLE_TV_FIXTURES');
  final dependencies = Platform.isAndroid && !useFixtures
      ? await createProductionDependencies()
      : createFixtureDependencies();

  runApp(SimpleTvApp(dependencies: dependencies, warmUp: true));
}
