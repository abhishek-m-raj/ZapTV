import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:zaptv/app/home/data/models/channel.dart';
import 'package:zaptv/app/home/data/source/iptvorg_remote_datasource.dart';
import 'package:zaptv/app/home/data/source/jiotvgo_remote_datasource.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/app/home/domain/repository/home_repository.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/services/jiotvgo_process_service.dart';
import 'package:zaptv/core/services/talker_service.dart';
import 'package:zaptv/core/shared/failures.dart';

class HomeRepositoryImpl implements HomeRepository {
  final IptvorgRemoteDataSource iptvRemoteDataSource;
  final JiotvGoRemoteDataSource jiotvGoRemoteDataSource;
  final HiveDb? _hiveDb;

  HomeRepositoryImpl({
    required this.iptvRemoteDataSource,
    required this.jiotvGoRemoteDataSource,
    HiveDb? hiveDb,
  }) : _hiveDb = hiveDb;

  HiveDb get _db => _hiveDb ?? loc<HiveDb>();

  @override
  List<ChannelEntity> getCachedChannels() {
    try {
      final raw = _db.getCachedJioChannelsJson();
      if (raw == null) return const [];

      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final cached = decoded
          .whereType<Map>()
          .map((e) => Channel.fromJson(Map<String, dynamic>.from(e)))
          .where(_isValid)
          .toList();

      if (cached.isEmpty) return const [];

      final entities = cached.map(_toJioEntity).toList();
      return [
        for (int i = 0; i < entities.length; i++)
          entities[i].copyWith(number: i + 1),
      ];
    } catch (e, st) {
      talker.handle(e, st, '[Repository] Error reading cached JioTV channels');
      return const [];
    }
  }

  @override
  Future<Either<Failure, List<ChannelEntity>>> getChannels() async {
    talker.info('[Repository] Fetching channels from all sources in parallel...');

    final jioService = loc<JiotvGoProcessService>();

    Future<List<Channel>> fetchJio() async {
      // Always try to fetch JioTV channels if the server is reachable.
      // Don't gate on isLoggedIn() — it's unreliable after a fresh login
      // because the server may need a restart to pick up new credentials.
      // The datasource fails fast if the server returns an auth/error response.
      try {
        await jioService.ensureRunning();
        final channels = await jiotvGoRemoteDataSource.getAllChannels();
        talker.info('[Repository] Received ${channels.length} JioTV channels');
        return channels;
      } catch (e, st) {
        talker.handle(e, st, '[Repository] Error loading JioTV channels');
        return [];
      }
    }

    Future<List<Channel>> fetchIptv() async {
      try {
        final channels = await iptvRemoteDataSource.getAllPosts();
        talker.info('[Repository] Received ${channels.length} IPTV channels');
        return channels;
      } catch (e, st) {
        talker.handle(e, st, '[Repository] Error loading IPTV channels');
        return [];
      }
    }

    final results = await Future.wait([fetchJio(), fetchIptv()]);

    // Filter out any invalid/blank entries
    final jioChannels = results[0].where(_isValid).toList();
    final iptvChannels = results[1].where(_isValid).toList();

    if (jioChannels.isNotEmpty) {
      try {
        final payload = jsonEncode(jioChannels.map((c) => c.toJson()).toList());
        await _db.saveCachedJioChannelsJson(payload);
      } catch (e, st) {
        talker.handle(e, st, '[Repository] Error caching JioTV channels');
      }
    }

    if (jioChannels.isEmpty && iptvChannels.isEmpty) {
      talker.error('[Repository] Both sources returned zero valid channels!');
      return Left(Failure());
    }

    // Append "-jiotv" to JioTV channel IDs without deduplication/merging
    final List<ChannelEntity> jioEntities =
        jioChannels.map(_toJioEntity).toList();
    final List<ChannelEntity> iptvEntities =
        iptvChannels.map((ch) => ch.toEntity()).toList();

    final List<ChannelEntity> combined = [...jioEntities, ...iptvEntities];
    final List<ChannelEntity> result = [
      for (int i = 0; i < combined.length; i++)
        combined[i].copyWith(number: i + 1),
    ];

    talker.info(
      '[Repository] Combined channel list ready. Total: ${result.length} (JioTV: ${jioEntities.length}, IPTV: ${iptvEntities.length})',
    );

    return Right(result);
  }

  ChannelEntity _toJioEntity(Channel ch) {
    final entity = ch.toEntity();
    return ChannelEntity(
      id: '${entity.id}-jiotv',
      name: entity.name,
      image: entity.image,
      group: entity.group,
      streamUrl: entity.streamUrl,
      licenseType: entity.licenseType,
      licenseKey: entity.licenseKey,
    );
  }

  bool _isValid(Channel ch) {
    final name = ch.name.trim();
    final url = ch.streamUrl.trim();
    return name.isNotEmpty && url.isNotEmpty && !name.startsWith('#');
  }
}
