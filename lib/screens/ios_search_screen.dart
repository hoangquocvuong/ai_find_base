import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

class IosSearchScreen extends StatefulWidget {
  const IosSearchScreen({super.key});

  @override
  State<IosSearchScreen> createState() => _IosSearchScreenState();
}

class _IosSearchScreenState extends State<IosSearchScreen> {
  static const _configuredOrigin =
      String.fromEnvironment('BASECOC_IOS_SEARCH_ORIGIN', defaultValue: 'https://ios-sandbox.basecoc.net');
  static final _home = _searchHome();

  static Uri _searchHome() {
    final uri = Uri.parse(_configuredOrigin);
    if (uri.scheme != 'https' || !uri.host.endsWith('.basecoc.net') ||
        uri.userInfo.isNotEmpty || uri.hasPort || uri.hasQuery || uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw StateError('Invalid BASECOC Search origin');
    }
    return uri.replace(path: '/');
  }
  static const _clientId = String.fromEnvironment('BASECOC_IOS_GOOGLE_CLIENT_ID');
  static const _serverId = String.fromEnvironment('BASECOC_GOOGLE_SERVER_CLIENT_ID');
  static const _store = MethodChannel('basecoc/storekit');
  late final WebViewController _web;
  static const _rewardUnit = String.fromEnvironment('BASECOC_IOS_REWARDED_AD_UNIT');
  bool _rewardBusy = false;
  static const _bannerUnit = String.fromEnvironment('BASECOC_IOS_BANNER_AD_UNIT');
  BannerAd? _banner;
  bool _bannerLoading = false;


  Future<void>? _googleSetup;
  bool _signingIn = false;
  bool _failed = false;

  bool _isHome(Uri? uri) =>
      uri != null && uri.originOrNull == _home.origin &&
      uri.userInfo.isEmpty && uri.path == '/';

  @override
  void initState() {
    super.initState();
    _web = WebViewController();
    _start();
  }

  Future<void> _start() async {
    try {
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.setUserAgent('Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 BasecocIOS/1');
      await _web.addJavaScriptChannel('BasecocIOS', onMessageReceived: (message) {
        if (message.message == 'login') _signIn();
        if (message.message.startsWith('reward:')) {
          _showReward(message.message.substring('reward:'.length));
        }

        if (message.message.startsWith('storekit:') && message.message.length < 4096) {
          _storeKit(message.message);
        }
      });
      await _web.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) async {
          final uri = Uri.tryParse(request.url);
          if (_isHome(uri)) return NavigationDecision.navigate;
          if (request.isMainFrame && uri != null && uri.userInfo.isEmpty &&
              ((uri.scheme == 'clashofclans' && uri.host == 'openlayout') ||
               (uri.scheme == 'https' && uri.host == 'link.clashofclans.com'))) {
            try {
              if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                _notify('Could not open the layout link.');
              }
            } catch (_) {
              _notify('Could not open the layout link.');
            }
          }
          return NavigationDecision.prevent;
        },
        onPageFinished: (url) {
          if (_isHome(Uri.tryParse(url))) _loadBanner();
        },
        onWebResourceError: (error) {
          if (mounted && error.isForMainFrame == true) {
            setState(() => _failed = true);
          }
        },
      ));
      await _web.loadRequest(_home);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _notify(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _storeKit(String raw) async {
    if (!mounted || !_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
    final request = jsonDecode(raw.substring('storekit:'.length));
    if (request is! Map<String, dynamic>) return;
    final id = request['id'];
    final method = request['method'];
    if (id is! int || !const ['products', 'buy', 'unfinished', 'finish'].contains(method)) return;
    Object? value;
    var success = false;
    try {
      final args = request['args'];
      final values = args is Map<String, dynamic>
          ? args.map((key, value) => MapEntry(key, value as String))
          : <String, String>{};
      value = await _store.invokeMethod<Object?>(method as String, values);
      success = true;
    } catch (_) {
      value = 'The App Store request could not complete.';
    }
    if (!mounted || !_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
    await _web.runJavaScript('''
      if (location.origin === ${jsonEncode(_home.origin)} && location.pathname === '/') {
        window.basecocStoreKitResult?.($id, $success, ${jsonEncode(value)});
      }
    ''');
  }

  Future<void> _loadBanner() async {
    if (_bannerUnit.isEmpty || _bannerLoading || _banner != null || !mounted) return;
    _bannerLoading = true;
    BannerAd? pending;
    try {
      await MobileAds.instance.initialize();
      if (!mounted) return;
      final ad = BannerAd(
        adUnitId: _bannerUnit,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            _bannerLoading = false;
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() => _banner = ad as BannerAd);
          },
          onAdFailedToLoad: (ad, _) {
            _bannerLoading = false;
            ad.dispose();
          },
        ),
      );
      pending = ad;
      await ad.load();
    } catch (_) {
      _bannerLoading = false;
      pending?.dispose();
    }
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  Future<void> _rewardStatus(String status) async {
    if (!mounted || !_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
    await _web.runJavaScript('''
      if (location.origin === ${jsonEncode(_home.origin)} && location.pathname === '/') {
        window.basecocNativeEvent?.(${jsonEncode({'type': 'reward', 'status': status})});
      }
    ''');
  }

  Future<void> _showReward(String challenge) async {
    if (_rewardBusy || !RegExp(r'^[a-f0-9]{64}$').hasMatch(challenge)) return;
    if (_rewardUnit.isEmpty) {
      await _rewardStatus('unavailable');
      return;
    }
    _rewardBusy = true;
    try {
      await MobileAds.instance.initialize();
      await RewardedAd.load(
        adUnitId: _rewardUnit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) async {
            if (!mounted) {
              ad.dispose();
              _rewardBusy = false;
              return;
            }
            var earned = false;
            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                _rewardBusy = false;
                _rewardStatus(earned ? 'earned' : 'closed');
              },
              onAdFailedToShowFullScreenContent: (ad, _) {
                ad.dispose();
                _rewardBusy = false;
                _rewardStatus('unavailable');
              },
            );
            try {
              await ad.setServerSideOptions(
                ServerSideVerificationOptions(customData: challenge),
              );
              await ad.show(onUserEarnedReward: (_, __) => earned = true);
            } catch (_) {
              ad.dispose();
              _rewardBusy = false;
              await _rewardStatus('unavailable');
            }
          },
          onAdFailedToLoad: (_) {
            _rewardBusy = false;
            _rewardStatus('unavailable');
          },
        ),
      );
    } catch (_) {
      _rewardBusy = false;
      await _rewardStatus('unavailable');
    }
  }

  Future<void> _signIn() async {
    if (_signingIn || !mounted) return;
    if (_clientId.isEmpty || _serverId.isEmpty) {
      _notify('Google sign-in is unavailable in this build.');
      return;
    }
    _signingIn = true;
    try {
      if (!_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
      final google = GoogleSignIn.instance;
      await (_googleSetup ??= google.initialize(clientId: _clientId, serverClientId: _serverId));
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw StateError('Missing ID token');
      if (!mounted || !_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
      await _web.runJavaScript('''
        if (location.origin === ${jsonEncode(_home.origin)} && location.pathname === '/') {
          window.basecocIOSCompleteSignIn?.(${jsonEncode(token)});
        }
      ''');
    } catch (_) {
      _notify('Google sign-in could not complete. Please try again.');
    } finally {
      _signingIn = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    return Scaffold(
      bottomNavigationBar: _failed || banner == null
          ? null
          : ColoredBox(
              color: Colors.white,
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: SizedBox(
                    width: banner.size.width.toDouble(),
                    height: banner.size.height.toDouble(),
                    child: AdWidget(ad: banner),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: _failed
            ? Center(child: TextButton(
                onPressed: () {
                  setState(() => _failed = false);
                  _web.loadRequest(_home);
                },
                child: const Text('Could not load AI Base Finder. Try again.'),
              ))
            : WebViewWidget(controller: _web),
      ),
    );
  }
}

extension on Uri {
  String? get originOrNull => scheme == 'https' && hasAuthority ? origin : null;
}
