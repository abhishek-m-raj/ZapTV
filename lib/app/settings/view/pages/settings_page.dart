import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/app/menu/view/widgets/jiotv_login_dialog.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/jiotvgo_process_service.dart';
import 'package:zaptv/core/services/settings_service.dart';
import 'package:zaptv/core/services/upgrader/export.dart';
import 'package:zaptv/core/theme/app_theme.dart';
import 'package:zaptv/core/widgets/channel_number_dialer.dart';
import 'package:zaptv/core/widgets/tv_focusable_button.dart';

class SettingsPage extends StatefulWidget {
  final VoidCallback? onJioLoginSuccess;
  final List<ChannelEntity> allChannels;
  final ValueChanged<ChannelEntity>? onJumpToChannel;

  const SettingsPage({
    super.key,
    this.onJioLoginSuccess,
    this.allChannels = const [],
    this.onJumpToChannel,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final SettingsService _settingsService = loc<SettingsService>();
  final JiotvGoProcessService _jiotvService = loc<JiotvGoProcessService>();
  final UpgraderService _upgraderService = loc<UpgraderService>();

  late bool _loadLastSeenChannel;
  late bool _loadLastChannelList;
  bool _isJioLoggedIn = false;
  bool _checkingJio = true;
  int _selectedTabIndex = 0; // 0: Playback, 1: JioTV, 2: About
  String _appVersion = '';
  ChannelNumberController? _dialController;

  @override
  void initState() {
    super.initState();
    _loadLastSeenChannel = _settingsService.loadLastSeenChannelOnStart;
    _loadLastChannelList = _settingsService.loadLastChannelListOnStart;
    if (widget.allChannels.isNotEmpty && widget.onJumpToChannel != null) {
      _dialController = ChannelNumberController(
        getChannels: () => widget.allChannels,
        onChannelMatched: (channel) => widget.onJumpToChannel?.call(channel),
      );
    }
    ServicesBinding.instance.keyboard.addHandler(_onKeyEvent);
    _checkJioStatus();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() => _appVersion = info.version);
    }
  }

  @override
  void dispose() {
    ServicesBinding.instance.keyboard.removeHandler(_onKeyEvent);
    _dialController?.dispose();
    super.dispose();
  }

  bool _onKeyEvent(KeyEvent event) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    if (_dialController?.handleKeyEvent(event) == true) return true;
    // Let platform back navigation (Android TV remote / system back) handle
    // goBack/browserBack via Navigator/PopScope to avoid double-popping.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return true;
    }
    return false;
  }

  Future<void> _checkJioStatus() async {
    try {
      final loggedIn = await _jiotvService.isLoggedIn();
      if (mounted) {
        setState(() {
          _isJioLoggedIn = loggedIn;
          _checkingJio = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checkingJio = false;
        });
      }
    }
  }

  Future<void> _handleJioLogin() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => const JiotvLoginDialog(),
    );
    if (result == true) {
      await _checkJioStatus();
      widget.onJioLoginSuccess?.call();
    }
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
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
            Icon(Icons.logout_rounded, color: AppColors.lightBronze, size: 24),
            SizedBox(width: 10),
            Text(
              "Log Out of JioTV?",
              style: TextStyle(
                color: AppColors.almondSilk,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          "Are you sure you want to log out? JioTV live channels will be disabled until you log in again.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TvFocusableButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            label: const Text("Cancel"),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          const SizedBox(width: 8),
          TvFocusableButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            label: const Text("Log Out"),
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

    if (confirm == true) {
      setState(() => _checkingJio = true);
      await _jiotvService.logout();
      await _checkJioStatus();
      widget.onJioLoginSuccess?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 800;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Row(
              children: [
                // LEFT NAVIGATION RAIL
                Container(
                  width: isCompact ? 220 : 270,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSidebar,
                    border: Border(
                      right: BorderSide(
                        color: const Color(0xFF161822),
                        width: 1,
                      ),
                    ),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: isCompact ? 20 : 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Nav Tabs & Back Button
                      TvFocusableButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        label: const Text("Back"),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SettingsNavItem(
                        icon: Icons.play_circle_outline,
                        label: "Playback & Startup",
                        isSelected: _selectedTabIndex == 0,
                        onSelect: () => setState(() => _selectedTabIndex = 0),
                      ),
                      const SizedBox(height: 8),
                      _SettingsNavItem(
                        icon: Icons.cell_tower,
                        label: "JioTV Account",
                        isSelected: _selectedTabIndex == 1,
                        badgeText: _isJioLoggedIn ? "ACTIVE" : null,
                        badgeColor: AppColors.lightBronze,
                        onSelect: () => setState(() => _selectedTabIndex = 1),
                      ),
                      const SizedBox(height: 8),
                      _SettingsNavItem(
                        icon: Icons.info_outline,
                        label: "About ZapTV",
                        isSelected: _selectedTabIndex == 2,
                        onSelect: () => setState(() => _selectedTabIndex = 2),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: Text(
                          _appVersion.isNotEmpty
                              ? "ZapTV v$_appVersion"
                              : "ZapTV",
                          style: TextStyle(
                            color: AppColors.claySoil.withValues(alpha: 0.8),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // RIGHT CONTENT PANE
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: _buildSelectedTabContent(isCompact: isCompact),
                  ),
                ),
              ],
            ),
            if (_dialController != null)
              ChannelNumberOsd(controller: _dialController!),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedTabContent({required bool isCompact}) {
    switch (_selectedTabIndex) {
      case 0:
        return _buildPlaybackTab(isCompact: isCompact);
      case 1:
        return _buildJioTab(isCompact: isCompact);
      case 2:
      default:
        return _buildAboutTab(isCompact: isCompact);
    }
  }

  // TAB 0: Playback & Startup
  Widget _buildPlaybackTab({required bool isCompact}) {
    return ListView(
      key: const ValueKey('tab_playback'),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 20 : 48,
        vertical: isCompact ? 24 : 36,
      ),
      children: [
        const _SectionHeader(
          title: "Startup & Playback",
          subtitle:
              "Configure how ZapTV initializes channels and playlists upon opening the app.",
        ),
        const SizedBox(height: 28),
        TvSettingsSwitchTile(
          autofocus: true,
          icon: Icons.tv,
          title: "Load last seen channel on app start",
          subtitle:
              "Automatically resume playing the channel you were watching before exiting ZapTV.",
          value: _loadLastSeenChannel,
          onChanged: (val) {
            setState(() {
              _loadLastSeenChannel = val;
              _settingsService.loadLastSeenChannelOnStart = val;
            });
          },
        ),
        const SizedBox(height: 14),
        TvSettingsSwitchTile(
          icon: Icons.format_list_bulleted,
          title: "Load last channel list on start",
          subtitle:
              "Automatically restore your last active playlist category (All Channels, Favorites, JioTV, or IPTV).",
          value: _loadLastChannelList,
          onChanged: (val) {
            setState(() {
              _loadLastChannelList = val;
              _settingsService.loadLastChannelListOnStart = val;
            });
          },
        ),
      ],
    );
  }

  // TAB 1: JioTV Integration
  Widget _buildJioTab({required bool isCompact}) {
    return ListView(
      key: const ValueKey('tab_jiotv'),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 20 : 48,
        vertical: isCompact ? 24 : 36,
      ),
      children: [
        const _SectionHeader(
          title: "JioTV Integration",
          subtitle:
              "Connect your Jio mobile account to unlock live TV channels.",
        ),
        const SizedBox(height: 28),
        if (_checkingJio)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.claySoil.withValues(alpha: 0.3),
              ),
            ),
            child: const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.lightBronze,
                ),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isJioLoggedIn
                    ? AppColors.lightBronze.withValues(alpha: 0.6)
                    : AppColors.claySoil.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10121A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF1E212D),
                        ),
                      ),
                      child: Icon(
                        _isJioLoggedIn
                            ? Icons.verified_rounded
                            : Icons.cell_tower_rounded,
                        color: AppColors.lightBronze,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                "JioTV Mobile Account",
                                style: TextStyle(
                                  color: AppColors.almondSilk,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10121A),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _isJioLoggedIn
                                        ? AppColors.lightBronze.withValues(alpha: 0.5)
                                        : const Color(0xFF1E212D),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  _isJioLoggedIn
                                      ? "CONNECTED"
                                      : "NOT CONNECTED",
                                  style: TextStyle(
                                    color: _isJioLoggedIn
                                        ? AppColors.lightBronze
                                        : AppColors.almondSilk.withValues(
                                            alpha: 0.7,
                                          ),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _isJioLoggedIn
                                ? "Authenticated successfully. JioTV live channels are active in your playlist."
                                : "Log in using your Jio phone number to access full live channels, sports broadcasts, and regional networks.",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Divider(
                  color: AppColors.claySoil.withValues(alpha: 0.25),
                  height: 1,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    if (!_isJioLoggedIn) ...[
                      TvFocusableButton(
                        autofocus: true,
                        onPressed: _handleJioLogin,
                        icon: const Icon(Icons.login),
                        label: const Text("Log In to JioTV"),
                      ),
                    ] else ...[
                      TvFocusableButton(
                        autofocus: true,
                        onPressed: _handleJioLogin,
                        icon: const Icon(Icons.refresh),
                        label: const Text("Re-authenticate / Change Number"),
                      ),
                      TvFocusableButton(
                        onPressed: _handleLogout,
                        icon: const Icon(Icons.logout),
                        label: const Text("Log Out"),
                        unfocusedBackgroundColor: AppColors.richMahogany
                            .withValues(alpha: 0.5),
                        unfocusedTextColor: AppColors.almondSilk,
                        unfocusedBorderColor: AppColors.claySoil.withValues(
                          alpha: 0.5,
                        ),
                        focusedBackgroundColor: AppColors.richMahogany,
                        focusedBorderColor: AppColors.lightBronze,
                        focusedTextColor: AppColors.almondSilk,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // TAB 2: About ZapTV
  Widget _buildAboutTab({required bool isCompact}) {
    return ListView(
      key: const ValueKey('tab_about'),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 20 : 48,
        vertical: isCompact ? 24 : 40,
      ),
      children: [
        // App Header Card
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.claySoil.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10121A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF1E212D),
                    width: 1.0,
                  ),
                ),
                child: const Icon(
                  Icons.tv,
                  color: AppColors.lightBronze,
                  size: 36,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "ZapTV",
                      style: TextStyle(
                        color: AppColors.almondSilk,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.claySoil.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _appVersion.isNotEmpty ? "v$_appVersion" : "v...",
                        style: const TextStyle(
                          color: AppColors.lightBronze,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              TvFocusableButton(
                autofocus: true,
                onPressed: () => _upgraderService.check4updates(true),
                icon: const Icon(Icons.system_update_rounded, size: 18),
                label: const Text("Check for Updates"),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Developer & Links Info Tiles
        const _AboutInfoTile(
          icon: Icons.person_outline,
          title: "Developer",
          value: "Abhishek M Raj",
        ),
        const SizedBox(height: 10),
        const _AboutInfoTile(
          icon: Icons.code,
          title: "GitHub Repository",
          value: "https://github.com/abhishek-m-raj/ZapTV",
        ),
        const SizedBox(height: 10),
        const _AboutInfoTile(
          icon: Icons.language,
          title: "Portfolio",
          value: "https://www.abhishekmraj.me/",
        ),
      ],
    );
  }
}

class _AboutInfoTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String value;

  const _AboutInfoTile({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  State<_AboutInfoTile> createState() => _AboutInfoTileState();
}

class _AboutInfoTileState extends State<_AboutInfoTile> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onFocusChange: (val) => setState(() => _isFocused = val),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: _isFocused
              ? const Color(0xFF141622)
              : AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isFocused
                ? AppColors.lightBronze
                : const Color(0xFF1A1C26),
            width: _isFocused ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _isFocused
                    ? AppColors.lightBronze
                    : const Color(0xFF141620),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isFocused
                      ? AppColors.almondSilk
                      : const Color(0xFF1E212D),
                ),
              ),
              child: Icon(
                widget.icon,
                color: _isFocused ? AppColors.black : AppColors.lightBronze,
                size: 20,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: TextStyle(
                      color: _isFocused
                          ? AppColors.lightBronze
                          : AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.value,
                    style: TextStyle(
                      color: _isFocused
                          ? AppColors.almondSilk
                          : AppColors.almondSilk.withValues(alpha: 0.85),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.almondSilk,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 14,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

class _SettingsNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final String? badgeText;
  final Color? badgeColor;
  final VoidCallback onSelect;

  const _SettingsNavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    this.badgeText,
    this.badgeColor,
    required this.onSelect,
  });

  @override
  State<_SettingsNavItem> createState() => _SettingsNavItemState();
}

class _SettingsNavItemState extends State<_SettingsNavItem> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Color iconColor;
    Border? border;

    if (_isFocused) {
      bg = AppColors.lightBronze;
      fg = AppColors.black;
      iconColor = AppColors.black;
      border = Border.all(color: AppColors.almondSilk, width: 1.5);
    } else if (widget.isSelected) {
      bg = const Color(0xFF141620);
      fg = AppColors.almondSilk;
      iconColor = AppColors.lightBronze;
      border = Border.all(
        color: AppColors.lightBronze.withValues(alpha: 0.4),
        width: 1,
      );
    } else {
      bg = Colors.transparent;
      fg = AppColors.almondSilk.withValues(alpha: 0.65);
      iconColor = AppColors.lightBronze.withValues(alpha: 0.45);
      border = null;
    }

    return InkWell(
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
        if (focused) widget.onSelect();
      },
      onTap: widget.onSelect,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: border,
        ),
        child: Row(
          children: [
            Icon(widget.icon, color: iconColor, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 14,
                  fontWeight: _isFocused || widget.isSelected
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
            ),
            if (widget.badgeText != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _isFocused
                      ? AppColors.black.withValues(alpha: 0.15)
                      : const Color(0xFF181B26),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _isFocused
                        ? AppColors.black.withValues(alpha: 0.3)
                        : AppColors.lightBronze.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  widget.badgeText!,
                  style: TextStyle(
                    color: _isFocused
                        ? AppColors.black
                        : (widget.badgeColor ?? AppColors.lightBronze),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Custom TV-friendly switch tile with seamless remote focus and no native Switch trap
class TvSettingsSwitchTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool autofocus;

  const TvSettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.autofocus = false,
  });

  @override
  State<TvSettingsSwitchTile> createState() => _TvSettingsSwitchTileState();
}

class _TvSettingsSwitchTileState extends State<TvSettingsSwitchTile> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      autofocus: widget.autofocus,
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
      },
      onTap: () {
        widget.onChanged(!widget.value);
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        transform: Matrix4.diagonal3Values(
          _isFocused ? 1.015 : 1.0,
          _isFocused ? 1.015 : 1.0,
          1.0,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        decoration: BoxDecoration(
          color: _isFocused
              ? const Color(0xFF141622)
              : AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isFocused
                ? AppColors.lightBronze
                : const Color(0xFF1A1C26),
            width: _isFocused ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Icon in rounded container
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _isFocused
                    ? AppColors.lightBronze
                    : const Color(0xFF141620),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _isFocused
                      ? AppColors.almondSilk
                      : const Color(0xFF1E212D),
                ),
              ),
              child: Icon(
                widget.icon,
                color: _isFocused ? AppColors.black : AppColors.lightBronze,
                size: 22,
              ),
            ),
            const SizedBox(width: 20),

            // Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: TextStyle(
                      color: AppColors.almondSilk,
                      fontSize: 16,
                      fontWeight: _isFocused
                          ? FontWeight.bold
                          : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      color: _isFocused
                          ? AppColors.almondSilk.withValues(alpha: 0.8)
                          : AppColors.textMuted,
                      fontSize: 13,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 24),

            // Custom TV Toggle Switch
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: 52,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                color: widget.value
                    ? (_isFocused ? AppColors.lightBronze : AppColors.claySoil)
                    : AppColors.black,
                border: Border.all(
                  color: widget.value
                      ? (_isFocused
                            ? AppColors.almondSilk
                            : AppColors.lightBronze)
                      : AppColors.claySoil.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: widget.value
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.value && _isFocused
                        ? AppColors.black
                        : AppColors.almondSilk,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
