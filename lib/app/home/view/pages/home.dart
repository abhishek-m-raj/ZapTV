import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/app/home/view/bloc/home_bloc.dart';
import 'package:zaptv/app/home/view/widgets/channel_info.dart';
import 'package:zaptv/app/home/view/widgets/premium_channel_overlay.dart';
import 'package:zaptv/app/menu/view/pages/menu.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/zap_video_controller.dart';
import 'package:zaptv/core/widgets/zap_video_view.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/theme/app_theme.dart';
import 'package:zaptv/app/menu/view/widgets/jiotv_login_dialog.dart';
import 'package:zaptv/core/widgets/channel_number_dialer.dart';
import 'package:zaptv/core/widgets/tv_focusable_button.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<HomePage> {
  late final HomeBloc bloc;
  late bool isMenuOpened;
  bool _isExitDialogOpen = false;
  Timer? channelInfoTimer;
  late final ChannelNumberController _dialController;

  @override
  void initState() {
    bloc = HomeBloc(videoController: ZapVideoController(), getChannels: loc());
    _dialController = ChannelNumberController(
      getChannels: () => bloc.state is HomeLoadedState
          ? bloc.currentState.allChannels
          : const [],
      onChannelMatched: (channel) {
        bloc.add(HomeSelectChannelByNumberEvent(channel.number));
        showChannelInfo();
      },
    );
    bloc.add(HomeInitialEvent());
    showChannelInfo();
    ServicesBinding.instance.keyboard.addHandler(onKeyEvent);
    isMenuOpened = false;
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkFirstTimeLogin();
    });
  }

  @override
  void dispose() {
    ServicesBinding.instance.keyboard.removeHandler(onKeyEvent);
    channelInfoTimer?.cancel();
    _dialController.dispose();
    bloc.close();
    super.dispose();
  }

  Future<void> _checkFirstTimeLogin() async {
    try {
      final hiveDb = loc<HiveDb>();
      final hasSeenLogin = hiveDb.getData('has_seen_jio_login') ?? false;
      if (!hasSeenLogin) {
        final loggedIn = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => const JiotvLoginDialog(),
        );

        await hiveDb.putData('has_seen_jio_login', true);

        if (loggedIn == true) {
          bloc.add(HomeInitialEvent(useCache: false));
        }
      }
    } catch (_) {}
  }

  void showChannelInfo() {
    channelInfoTimer?.cancel();
    bloc.add(HomeShowChannelInfoEvent());
    channelInfoTimer = Timer(const Duration(seconds: 5), () async {
      bloc.add(HomeShowChannelInfoEvent(false));
    });
  }

  bool onKeyEvent(KeyEvent event) {
    // Ignore key events if the HomePage is not the top-most active route (e.g. dialog or menu is open)
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    final LogicalKeyboardKey key = event.logicalKey;
    final bool isKeyUp = event is KeyUpEvent;
    if (isMenuOpened) return false;
    if (_dialController.handleKeyEvent(event)) return true;
    if (isKeyUp) return false;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowRight) {
      bloc.add(HomeNextChannelEvent());
      showChannelInfo();
      return true;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft) {
      bloc.add(HomePreviousChannelEvent());
      showChannelInfo();
      return true;
    } else if (key == LogicalKeyboardKey.info ||
        key == LogicalKeyboardKey.keyI) {
      showChannelInfo();
      return true;
    } else if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA ||
        key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.contextMenu) {
      return openMenu();
    } else if (key == LogicalKeyboardKey.escape) {
      unawaited(_confirmExit());
      return true;
    } else {
      return false;
    }
  }

  Future<void> _confirmExit() async {
    if (_isExitDialogOpen || !mounted) return;
    _isExitDialogOpen = true;
    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceDialog,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: AppColors.claySoil.withValues(alpha: 0.5),
              width: 1.2,
            ),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.exit_to_app_rounded,
                color: AppColors.lightBronze,
                size: 24,
              ),
              SizedBox(width: 10),
              Text(
                "Exit ZapTV?",
                style: TextStyle(
                  color: AppColors.almondSilk,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Text(
            "Are you sure you want to exit the app?",
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
          actions: [
            TvFocusableButton(
              autofocus: true,
              onPressed: () => Navigator.of(ctx).pop(false),
              label: const Text("Cancel"),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            const SizedBox(width: 8),
            TvFocusableButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              label: const Text("Exit"),
              unfocusedBackgroundColor: AppColors.richMahogany.withValues(
                alpha: 0.5,
              ),
              unfocusedTextColor: AppColors.almondSilk,
              unfocusedBorderColor: AppColors.claySoil.withValues(alpha: 0.5),
              focusedBackgroundColor: AppColors.richMahogany,
              focusedBorderColor: AppColors.lightBronze,
              focusedTextColor: AppColors.almondSilk,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ],
        ),
      );

      if (shouldExit == true) {
        await SystemNavigator.pop();
      }
    } finally {
      _isExitDialogOpen = false;
    }
  }

  bool openMenu() {
    if (bloc.state is! HomeLoadedState) return false;
    setState(() {
      isMenuOpened = true;
    });
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MenuPage(
          currentChannel: bloc.currentState.currentChannel,
          channels: bloc.currentState.allChannels,
          initialCategoryIndex: bloc.currentState.categoryIndex,
          onChannelSelected:
              (
                ChannelEntity channel,
                List<ChannelEntity> activePlaylist,
                int categoryIndex,
              ) {
                bloc.add(
                  HomeSelectChannelEvent(
                    channel,
                    activePlaylist: activePlaylist,
                    categoryIndex: categoryIndex,
                  ),
                );
              },
          onJioLoginSuccess: () {
            bloc.add(HomeInitialEvent(useCache: false));
          },
          onPop: () async {
            await Future.delayed(const Duration(milliseconds: 500));
            setState(() {
              isMenuOpened = false;
            });
          },
        ),
      ),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_confirmExit());
      },
      child: Scaffold(
      body: BlocBuilder<HomeBloc, HomeState>(
        bloc: bloc,
        builder: (context, state) {
          return GestureDetector(
            onLongPress: () {
              openMenu();
            },
            onSecondaryTap: () {
              openMenu();
            },
            onTap: () {
              showChannelInfo();
            },
            onHorizontalDragStart: onHorizontalDragStartEvent,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ZapVideoView(
                  controller: bloc.videoController,
                  fit: BoxFit.contain,
                ),
                if (state is HomeLoadedState && state.isPremiumError)
                  PremiumChannelOverlay(
                    channel: state.currentChannel,
                    onOpenMenu: openMenu,
                  ),
                if (state is HomeLoadedState && state.showChannelInfo)
                  ChannelInfo(
                    currentChannel: state.currentChannel,
                    isPremiumError: state.isPremiumError,
                    onOpenMenu: openMenu,
                  ),
                ChannelNumberOsd(controller: _dialController),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  void onHorizontalDragStartEvent(DragStartDetails details) {
    final double screenWidth = MediaQuery.sizeOf(context).width;
    if (details.globalPosition.dx < (screenWidth / 2)) {
      bloc.add(HomePreviousChannelEvent());
      showChannelInfo();
    } else {
      bloc.add(HomeNextChannelEvent());
      showChannelInfo();
    }
  }
}
