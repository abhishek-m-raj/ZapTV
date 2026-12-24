import 'dart:async';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:talker_flutter/talker_flutter.dart';
import 'package:zaptv/app/home/data/repository/home_repository_impl.dart';
import 'package:zaptv/app/home/data/source/iptvorg_remote_datasource.dart';
import 'package:zaptv/app/home/data/source/jiotvgo_remote_datasource.dart';
import 'package:zaptv/app/home/domain/repository/home_repository.dart';
import 'package:zaptv/app/home/domain/usecase/get_channels.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/services/jiotvgo_process_service.dart';
import 'package:zaptv/core/services/settings_service.dart';
import 'package:zaptv/core/services/talker_service.dart';
import 'package:zaptv/core/services/upgrader/export.dart';

final GetIt loc = GetIt.instance;

Future<void> setupLocator() async {
  loc.registerSingleton<Talker>(talker);
  loc.registerLazySingleton<Dio>(() => Dio());

  loc.registerSingletonAsync<HiveDb>(() async {
    final instance = HiveDb();
    await instance.init();
    return instance;
  });

  loc.registerLazySingleton<SettingsService>(
    () => SettingsService(hiveDb: loc<HiveDb>()),
  );
  loc.registerLazySingleton<UpgraderService>(
    () => UpgraderService(
      dio: loc<Dio>(),
      hiveDb: loc<HiveDb>(),
      talker: loc<Talker>(),
    ),
  );

  final jiotvService = JiotvGoProcessService();
  loc.registerSingleton<JiotvGoProcessService>(jiotvService);
  // Auto-start JioTV-Go background process asynchronously
  unawaited(jiotvService.initAndStart());

  loc.registerFactory(() => IptvorgRemoteDataSource());
  loc.registerLazySingleton(() => JiotvGoRemoteDataSource());
  loc.registerFactory<HomeRepository>(
    () => HomeRepositoryImpl(
      iptvRemoteDataSource: loc(),
      jiotvGoRemoteDataSource: loc(),
    ),
  );
  loc.registerFactory(() => GetChannels(homeRepository: loc()));
}
