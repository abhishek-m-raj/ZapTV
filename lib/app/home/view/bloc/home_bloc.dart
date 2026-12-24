import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/app/home/domain/usecase/get_channels.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/services/jiotvgo_process_service.dart';
import 'package:zaptv/core/services/settings_service.dart';
import 'package:zaptv/core/services/talker_service.dart';
import 'package:zaptv/core/services/zap_video_controller.dart';
part 'home_event.dart';
part 'home_state.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  final ZapVideoController videoController;
  final GetChannels getChannels;
  final SettingsService settingsService;
  final HiveDb hiveDb;
  final JiotvGoProcessService? _jioService;

  HomeBloc({
    required this.videoController,
    required this.getChannels,
    SettingsService? settingsService,
    HiveDb? hiveDb,
    JiotvGoProcessService? jioService,
  }) : settingsService = settingsService ?? loc<SettingsService>(),
       hiveDb = hiveDb ?? loc<HiveDb>(),
       _jioService = jioService,
       super(HomeInitial()) {
    on<HomeInitialEvent>(homeInitialEvent);
    on<HomePreviousChannelEvent>(homePreviousChannelEvent);
    on<HomeNextChannelEvent>(homeNextChannelEvent);
    on<HomeShowChannelInfoEvent>(homeShowChannelInfoEvent);
    on<HomeSelectChannelEvent>(homeSelectChannelEvent);
    on<HomeSelectChannelByNumberEvent>(_homeSelectChannelByNumberEvent);
    on<HomeChannelErrorEvent>(_homeChannelErrorEvent);

    videoController.onPlaybackError = (error) {
      if (state is! HomeLoadedState) return;
      final ch = currentState.currentChannel;
      final isJio = ch.id.endsWith('-jiotv') || ch.streamUrl.contains('5050');
      if (isJio &&
          (error.contains('500') ||
              error.toLowerCase().contains('server returned 500') ||
              error.contains('InvalidResponseCodeException'))) {
        talker.warning(
          '[JioTV] Playback error 500 detected for ${ch.name} (${ch.id})',
        );
        add(
          HomeChannelErrorEvent(
            channelId: ch.id,
            isPremium: true,
            message:
                'This channel requires a Jio premium subscription (Error 500)',
          ),
        );
      }
    };
  }

  @override
  Future<void> close() {
    videoController.dispose();
    return super.close();
  }

  HomeLoadedState get currentState => state as HomeLoadedState;

  void _playChannel(ChannelEntity channel) {
    if (!channel.streamUrl.startsWith("http")) return;
    try {
      videoController.open(
        channel.streamUrl,
        licenseType: channel.licenseType,
        licenseKey: channel.licenseKey,
      );
    } catch (_) {}
  }

  (int, List<ChannelEntity>, ChannelEntity) _resolveInitialSelection(
    List<ChannelEntity> allChannels, {
    int? preferredCategoryIndex,
    String? preferredChannelId,
  }) {
    int categoryIndex = preferredCategoryIndex ?? 0;
    List<ChannelEntity> activePlaylist = allChannels;

    final shouldApplyCategory =
        preferredCategoryIndex != null ||
        settingsService.loadLastChannelListOnStart;
    if (shouldApplyCategory) {
      final savedCategory =
          preferredCategoryIndex ?? settingsService.lastChannelListCategory;
      if (savedCategory >= 0 && savedCategory <= 3) {
        categoryIndex = savedCategory;
        if (categoryIndex == 1) {
          final favs = allChannels
              .where((c) => hiveDb.getData(c.id, 'fav') == true)
              .toList();
          if (favs.isNotEmpty) {
            activePlaylist = favs;
          } else {
            categoryIndex = 0;
          }
        } else if (categoryIndex == 2) {
          final jios = allChannels
              .where((c) => c.id.endsWith('-jiotv'))
              .toList();
          if (jios.isNotEmpty) {
            activePlaylist = jios;
          } else {
            categoryIndex = 0;
          }
        } else if (categoryIndex == 3) {
          final iptvs = allChannels
              .where((c) => !c.id.endsWith('-jiotv'))
              .toList();
          if (iptvs.isNotEmpty) {
            activePlaylist = iptvs;
          } else {
            categoryIndex = 0;
          }
        }
      }
    }

    ChannelEntity initialChannel = activePlaylist.first;
    final targetId =
        preferredChannelId ??
        (settingsService.loadLastSeenChannelOnStart
            ? settingsService.lastSeenChannelId
            : null);

    if (targetId != null && targetId.isNotEmpty) {
      final inPlaylist = activePlaylist
          .where((c) => c.id == targetId)
          .firstOrNull;
      if (inPlaylist != null) {
        initialChannel = inPlaylist;
      } else {
        final inAll = allChannels.where((c) => c.id == targetId).firstOrNull;
        if (inAll != null) {
          initialChannel = inAll;
          activePlaylist = allChannels;
          categoryIndex = 0;
        }
      }
    }

    return (categoryIndex, activePlaylist, initialChannel);
  }

  void _homeChannelErrorEvent(
    HomeChannelErrorEvent event,
    Emitter<HomeState> emit,
  ) {
    if (state is! HomeLoadedState) return;
    if (currentState.currentChannel.id != event.channelId) return;

    emit(
      currentState.copyWith(
        isPremiumError: event.isPremium,
        errorMessage: event.message,
        showChannelInfo: true,
      ),
    );
  }

  FutureOr<void> homeInitialEvent(
    HomeInitialEvent event,
    Emitter<HomeState> emit,
  ) async {
    // Emit cached JioTV channels immediately on cold start for instant startup.
    bool showedCache = false;
    if (event.useCache && state is HomeInitial) {
      final cached = getChannels.getCached();
      if (cached.isNotEmpty) {
        final (categoryIndex, activePlaylist, initialChannel) =
            _resolveInitialSelection(cached);
        showedCache = true;
        emit(
          HomeLoadedState(
            currentChannel: initialChannel,
            channels: activePlaylist,
            allChannels: cached,
            categoryIndex: categoryIndex,
            isPremiumError: false,
          ),
        );

        final jioService = _jioService ?? loc<JiotvGoProcessService>();
        final isLocalJio =
            initialChannel.id.endsWith('-jiotv') ||
            initialChannel.streamUrl.contains('5050');
        if (isLocalJio && !jioService.isRunning) {
          unawaited(
            jioService.ensureRunning().then((_) {
              if (isClosed || state is! HomeLoadedState) return;
              if (currentState.currentChannel.id == initialChannel.id) {
                _playChannel(currentState.currentChannel);
              }
            }),
          );
        } else {
          _playChannel(initialChannel);
        }
      }
    }

    final result = await getChannels.execute();
    result.fold((_) {}, (r) {
      if (r.isEmpty) return;

      if (showedCache && event.useCache && state is HomeLoadedState) {
        final previous = currentState;
        final (categoryIndex, activePlaylist, initialChannel) =
            _resolveInitialSelection(
              r,
              preferredCategoryIndex: previous.categoryIndex,
              preferredChannelId: previous.currentChannel.id,
            );

        final streamChanged =
            initialChannel.streamUrl != previous.currentChannel.streamUrl ||
            initialChannel.licenseType != previous.currentChannel.licenseType ||
            initialChannel.licenseKey != previous.currentChannel.licenseKey;

        settingsService.lastSeenChannelId = initialChannel.id;
        if (settingsService.loadLastChannelListOnStart) {
          settingsService.lastChannelListCategory = categoryIndex;
        }

        emit(
          previous.copyWith(
            currentChannel: initialChannel,
            channels: activePlaylist,
            allChannels: r,
            categoryIndex: categoryIndex,
            isPremiumError: streamChanged ? false : previous.isPremiumError,
            errorMessage: streamChanged ? null : previous.errorMessage,
          ),
        );

        if (streamChanged) {
          _playChannel(initialChannel);
        }
        return;
      }

      final (categoryIndex, activePlaylist, initialChannel) =
          _resolveInitialSelection(r);

      settingsService.lastSeenChannelId = initialChannel.id;
      if (settingsService.loadLastChannelListOnStart) {
        settingsService.lastChannelListCategory = categoryIndex;
      }

      emit(
        HomeLoadedState(
          currentChannel: initialChannel,
          channels: activePlaylist,
          allChannels: r,
          categoryIndex: categoryIndex,
          isPremiumError: false,
        ),
      );
      _playChannel(initialChannel);
    });
  }

  FutureOr<void> homePreviousChannelEvent(
    HomePreviousChannelEvent event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoadedState) return;
    final currentIndex = currentState.channels.indexOf(
      currentState.currentChannel,
    );
    if (currentIndex > 0) {
      final targetChannel = currentState.channels[currentIndex - 1];
      settingsService.lastSeenChannelId = targetChannel.id;
      emit(
        currentState.copyWith(
          currentChannel: targetChannel,
          isPremiumError: false,
          errorMessage: null,
        ),
      );
      _playChannel(targetChannel);
    }
  }

  FutureOr<void> homeNextChannelEvent(
    HomeNextChannelEvent event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoadedState) return;
    final currentIndex = currentState.channels.indexOf(
      currentState.currentChannel,
    );
    if (currentIndex >= 0 && currentIndex < currentState.channels.length - 1) {
      final targetChannel = currentState.channels[currentIndex + 1];
      settingsService.lastSeenChannelId = targetChannel.id;
      emit(
        currentState.copyWith(
          currentChannel: targetChannel,
          isPremiumError: false,
          errorMessage: null,
        ),
      );
      _playChannel(targetChannel);
    }
  }

  FutureOr<void> homeShowChannelInfoEvent(
    HomeShowChannelInfoEvent event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoadedState) return;
    emit(currentState.copyWith(showChannelInfo: event.shouldShow));
  }

  FutureOr<void> homeSelectChannelEvent(
    HomeSelectChannelEvent event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoadedState) return;
    final targetChannel = event.channel;
    settingsService.lastSeenChannelId = targetChannel.id;
    if (event.categoryIndex != null) {
      settingsService.lastChannelListCategory = event.categoryIndex!;
    }
    emit(
      currentState.copyWith(
        currentChannel: targetChannel,
        channels: event.activePlaylist ?? currentState.channels,
        categoryIndex: event.categoryIndex ?? currentState.categoryIndex,
        isPremiumError: false,
        errorMessage: null,
      ),
    );
    _playChannel(targetChannel);
  }

  FutureOr<void> _homeSelectChannelByNumberEvent(
    HomeSelectChannelByNumberEvent event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoadedState) return;
    final targetChannel = currentState.allChannels
        .where((c) => c.number == event.number)
        .firstOrNull;
    if (targetChannel == null) return;

    final inCurrentPlaylist = currentState.channels.any(
      (c) => c.id == targetChannel.id,
    );
    final nextPlaylist =
        inCurrentPlaylist ? currentState.channels : currentState.allChannels;
    final nextCategoryIndex =
        inCurrentPlaylist ? currentState.categoryIndex : 0;

    settingsService.lastSeenChannelId = targetChannel.id;
    if (settingsService.loadLastChannelListOnStart) {
      settingsService.lastChannelListCategory = nextCategoryIndex;
    }

    emit(
      currentState.copyWith(
        currentChannel: targetChannel,
        channels: nextPlaylist,
        categoryIndex: nextCategoryIndex,
        isPremiumError: false,
        errorMessage: null,
        showChannelInfo: true,
      ),
    );
    _playChannel(targetChannel);
  }
}
