import 'package:flutter/material.dart';
import 'package:kazumi/bean/settings/settings_detail_scaffold.dart';
import 'package:kazumi/custom/features/danmaku/custom_danmaku_source_config.dart';
import 'package:kazumi/custom/motion/liquid_motion.dart';
import 'package:kazumi/custom/theme/liquid_glass_theme.dart';
import 'package:kazumi/custom/widgets/dawn_widgets.dart';
import 'package:kazumi/request/apis/danmaku_api.dart';

/// Porcelain & Ink configuration page (`/settings/danmaku/source`) for setting
/// a custom DanDanPlay v2 compatible danmaku server URL and optional API
/// credentials inside the app without rebuilding.
class CustomDanmakuSourcePage extends StatefulWidget {
  const CustomDanmakuSourcePage({
    super.key,
    this.config,
  });

  final CustomDanmakuSourceConfig? config;

  @override
  State<CustomDanmakuSourcePage> createState() =>
      _CustomDanmakuSourcePageState();
}

class _CustomDanmakuSourcePageState extends State<CustomDanmakuSourcePage> {
  late final CustomDanmakuSourceConfig _config =
      widget.config ?? CustomDanmakuSourceConfig.instance;

  late final TextEditingController _baseUrlController =
      TextEditingController(text: _config.customBaseUrl);
  late final TextEditingController _appIdController =
      TextEditingController(text: _config.customAppId);
  late final TextEditingController _appSecretController =
      TextEditingController(text: _config.customAppSecret);

  bool _obscureSecret = true;
  bool _saving = false;
  bool _testing = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void dispose() {
    _baseUrlController.dispose();
    _appIdController.dispose();
    _appSecretController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final baseUrl = _baseUrlController.text;
    final appId = _appIdController.text;
    final appSecret = _appSecretController.text;

    final urlError = CustomDanmakuSourceConfig.validateBaseUrl(baseUrl);
    if (urlError != null) {
      setState(() {
        _statusMessage = urlError;
        _statusIsError = true;
      });
      return;
    }
    final credError = CustomDanmakuSourceConfig.validateCredentials(
      appId: appId,
      appSecret: appSecret,
    );
    if (credError != null) {
      setState(() {
        _statusMessage = credError;
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _saving = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await _config.save(
        baseUrl: baseUrl,
        appId: appId,
        appSecret: appSecret,
      );
      if (!mounted) return;
      _baseUrlController.text = _config.customBaseUrl;
      _appIdController.text = _config.customAppId;
      _appSecretController.text = _config.customAppSecret;
      setState(() {
        _saving = false;
        _statusMessage = '已保存弹幕接口配置，后续播放与搜索立即生效。';
        _statusIsError = false;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = '保存失败：$e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _handleTest() async {
    final baseUrl = _baseUrlController.text;
    final appId = _appIdController.text;
    final appSecret = _appSecretController.text;

    final urlError = CustomDanmakuSourceConfig.validateBaseUrl(baseUrl);
    if (urlError != null) {
      setState(() {
        _statusMessage = urlError;
        _statusIsError = true;
      });
      return;
    }
    final credError = CustomDanmakuSourceConfig.validateCredentials(
      appId: appId,
      appSecret: appSecret,
    );
    if (credError != null) {
      setState(() {
        _statusMessage = credError;
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _testing = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      final res = await DanmakuApi.testSearchWithConfig(
        baseUrl: baseUrl,
        appId: appId,
        appSecret: appSecret,
      );
      if (!mounted) return;
      setState(() {
        _testing = false;
        _statusMessage = '连接成功 · 检索到 ${res.animes.length} 部番剧';
        _statusIsError = false;
      });
    } on DanmakuCredentialsMissingException catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _statusMessage = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _statusMessage = '连接测试失败：$e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _handleReset() async {
    await _config.reset();
    if (!mounted) return;
    _baseUrlController.clear();
    _appIdController.clear();
    _appSecretController.clear();
    setState(() {
      _statusMessage = '已恢复为默认官方弹幕接口配置。';
      _statusIsError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.current();
    final onPrimary = tokens.isDark ? const Color(0xFF111113) : Colors.white;
    final busy = _saving || _testing;

    return SettingsDetailScaffold(
      title: const Text('弹幕接口源与凭证'),
      body: ListenableBuilder(
        listenable: _config,
        builder: (context, _) {
          final isWarning = _config.isOfficialMissingCredentials;
          final badgeColor = isWarning
              ? tokens.warning
              : (_config.hasCustomServer || _config.hasCustomCredentials)
                  ? tokens.success
                  : tokens.textSecondary;
          final modeLabel = _config.hasCustomServer
              ? '自定义服务器'
              : _config.hasCustomCredentials
                  ? '官方 · 自定义凭证'
                  : _config.hasBuiltInCredentials
                      ? '官方 · 内置凭证'
                      : '未配置凭证';
          final authLabel = (_config.hasCustomCredentials ||
                  (!_config.hasCustomServer && _config.hasBuiltInCredentials))
              ? 'X-Auth 签名'
              : _config.hasCustomServer
                  ? '无签名直连'
                  : '缺少凭证';

          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
            children: <Widget>[
              // 1. Current Status Card
              StaggeredReveal(
                index: 0,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: tokens.quietSurface,
                              border: Border.all(color: tokens.hairlineBorder),
                            ),
                            child: Icon(
                              Icons.cloud_sync_rounded,
                              size: 20,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '当前弹幕接口状态',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _config.statusSummary,
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: badgeColor.withValues(alpha: 0.12),
                              border: Border.all(
                                color: badgeColor.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Text(
                              modeLabel,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: tokens.quietSurface,
                          border: Border.all(color: tokens.hairlineBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _InfoRow(
                              label: '生效接口地址',
                              value: _config.effectiveBaseUrl,
                              tokens: tokens,
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              label: '鉴权模式',
                              value: authLabel,
                              highlight: isWarning,
                              tokens: tokens,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Configuration Form Card
              StaggeredReveal(
                index: 1,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '自定义弹幕源配置',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _baseUrlController,
                        enabled: !busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: '自定义弹幕服务器地址（可选）',
                          hintText:
                              '留空使用官方 https://api.dandanplay.net，例如 https://danmu.example.com/token',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _appIdController,
                        enabled: !busy,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: '弹弹play AppId（可选）',
                          hintText: '官方弹弹play 开放平台 AppId，自建无鉴权服务可留空',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _appSecretController,
                        enabled: !busy,
                        obscureText: _obscureSecret,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: '弹弹play AppSecret（可选）',
                          hintText: '官方弹弹play 开放平台 AppSecret，自建无鉴权服务可留空',
                          suffixIcon: IconButton(
                            tooltip: _obscureSecret ? '显示密钥' : '隐藏密钥',
                            onPressed: () {
                              setState(() => _obscureSecret = !_obscureSecret);
                            },
                            icon: Icon(
                              _obscureSecret
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                      if (_statusMessage != null) ...<Widget>[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: (_statusIsError
                                    ? tokens.accentEditorial
                                    : tokens.success)
                                .withValues(alpha: 0.10),
                            border: Border.all(
                              color: (_statusIsError
                                      ? tokens.accentEditorial
                                      : tokens.success)
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              color: _statusIsError
                                  ? tokens.accentEditorial
                                  : tokens.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          _ActionPill(
                            icon: Icons.save_rounded,
                            label: _saving ? '保存中…' : '保存配置',
                            enabled: !busy,
                            primary: true,
                            loading: _saving,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: _handleSave,
                          ),
                          _ActionPill(
                            icon: Icons.wifi_tethering_rounded,
                            label: _testing ? '测试中…' : '测试连接',
                            enabled: !busy,
                            primary: false,
                            loading: _testing,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: _handleTest,
                          ),
                          _ActionPill(
                            icon: Icons.restart_alt_rounded,
                            label: '恢复默认',
                            enabled: !busy,
                            primary: false,
                            tokens: tokens,
                            onPrimary: onPrimary,
                            onTap: _handleReset,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 3. Help Card
              StaggeredReveal(
                index: 2,
                child: EditorialCard(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  padding: const EdgeInsets.all(20),
                  hoverLift: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '配置说明',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '1. 第三方 / 自建弹幕服务（如 danmu_api 等兼容弹弹play v2 接口的服务）：只需填写「自定义弹幕服务器地址」，AppId / AppSecret 可留空。支持带路径前缀（如 https://host/token），末尾的 / 或 /api/v2 会自动去除。\n'
                        '2. 官方弹弹play 开放平台：服务器地址留空，填入你个人申请的 AppId 与 AppSecret，保存后立即生效，无需重新打包应用。',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    required this.tokens,
    this.highlight = false,
  });

  final String label;
  final String value;
  final LiquidGlassTokens tokens;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: highlight ? tokens.warning : tokens.textPrimary,
              fontSize: 12.5,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.primary,
    required this.tokens,
    required this.onPrimary,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final bool primary;
  final bool loading;
  final LiquidGlassTokens tokens;
  final Color onPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = primary ? tokens.accentPrimary : tokens.quietSurface;
    final fg = primary ? onPrimary : tokens.textPrimary;

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: LiquidDroplet(
        enabled: enabled,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: bg,
            border: primary ? null : Border.all(color: tokens.hairlineBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (loading)
                DawnOrbitLoader(size: 15, color: fg)
              else
                Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
