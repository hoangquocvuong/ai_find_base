import 'dart:async';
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

class _IosSearchScreenState extends State<IosSearchScreen> with WidgetsBindingObserver {
  static final _home = Uri.https('search.basecoc.net', '/');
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
    WidgetsBinding.instance.addObserver(this);
    _web = WebViewController();
    _start();
  }

  Timer? _timer;
  int _generation = 0;
  bool _foreground = true, _configured = false, _loading = false;
  bool _retried = false, _recovering = true;
  int _storeCalls = 0;
  bool _uncertain = false;
  bool _openingSource = false;
  bool _channelReady = false;
  bool get _busy => _rewardBusy || _signingIn || _storeCalls > 0 || _openingSource;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _timer?.cancel();
    _generation++;
    if (!_foreground || !_configured) return;
    _retried = false;
    _uncertain = false;
    if (_failed) setState(() { _failed = false; _recovering = true; });
    _schedule(_loading ? 12 : 1);
  }

  void _schedule(int seconds) {
    if (!mounted || !_foreground) return;
    _timer?.cancel();
    final generation = ++_generation;
    _timer = Timer(Duration(seconds: seconds), () => _probe(generation));
  }

  Future<void> _probe(int generation) async {
    if (!mounted || generation != _generation || !_foreground) return;
    if (_busy) {
      _schedule(3);
      return;
    }
    bool alive = false;
    bool missing = false;
    try {
      final result = await _web.runJavaScriptReturningResult(
        "location.origin === 'https://search.basecoc.net' && location.pathname === '/' && document.getElementById('search') ? 1 : 0"
      ).timeout(const Duration(seconds: 3));
      alive = result.toString() == '1';
      missing = result.toString() == '0';
    } catch (_) {}
    if (!mounted || generation != _generation || !_foreground) return;
    if (_busy) { _schedule(3); return; }
    _loading = false;
    if (alive) {
      _uncertain = false;
      unawaited(_installSources());
      _retried = false;
      if (_failed || _recovering) setState(() { _failed = false; _recovering = false; });
      return;
    }
    if (!_retried) {
      if (!missing && !_uncertain) {
        _uncertain = true;
        _schedule(2);
        return;
      }
      _retried = true;
      await _reloadHome();
      return;
    }
    setState(() { _failed = true; _recovering = false; });
  }

  Future<void> _reloadHome() async {
    if (!mounted || !_foreground) return;
    setState(() { _failed = false; _recovering = true; _loading = true; });
    _schedule(18);
    try {
      await _web.loadRequest(_home);
    } catch (_) {
      _loading = false;
      _schedule(1);
    }
  }

  Future<void> _start() async {
    try {
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.setUserAgent('Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 BasecocIOS/1');
      if (!_channelReady) {
        await _web.addJavaScriptChannel('BasecocIOS', onMessageReceived: (message) {
          if (message.message == 'login') _signIn();
          if (message.message.startsWith('reward:')) {
            _showReward(message.message.substring('reward:'.length));
          }

          if (message.message.startsWith('storekit:') && message.message.length < 4096) {
            _storeCalls++;
            unawaited(_storeKit(message.message).whenComplete(() { _storeCalls--; }));
          }
        });
        _channelReady = true;
      }
      await _web.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) async {
          final uri = Uri.tryParse(request.url);
          if (_isHome(uri)) return NavigationDecision.navigate;
          if (request.isMainFrame && uri != null && isPostLink(uri)) {
            unawaited(_openPost(uri));
            return NavigationDecision.prevent;
          }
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
        onPageStarted: (_) {
          _loading = true;
          _schedule(15);
        },
        onPageFinished: (url) {
          if (!_isHome(Uri.tryParse(url))) return;
          _loading = false;
          _schedule(0);
          unawaited(_installSources());
          _loadBanner();
        },
        onWebResourceError: (error) {
          if (!mounted || error.errorCode == -999 ||
              (error.isForMainFrame == false && error.errorType != WebResourceErrorType.webContentProcessTerminated)) return;
          _loading = false;
          _schedule(1);
        },
      ));
      _configured = true;
      await _reloadHome();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  // V543 cancels the default action for Open Source. Only intercept a
  // trusted tap on a Facebook post. Preserve the Worker's other handlers.
  Future<void> _installSources() async {
    if (!mounted) return;
    try {
      await _web.runJavaScript(r'''
        (() => {
          if (location.origin !== 'https://search.basecoc.net' ||
              location.pathname !== '/' || window.__source11) return;
          document.addEventListener('click', e => {
            if (!e.isTrusted || e.defaultPrevented) return;
            const a = e.target.closest?.('a[href]');
            if (!a || !a.onclick || a.target !== '_blank') return;
            let u;
            try { u = new URL(a.href); } catch (_) { return; }
            if (u.protocol !== 'https:' || u.username || u.password || u.port ||
                !['facebook.com','www.facebook.com','m.facebook.com'].includes(u.hostname) ||
                !/^[/][a-z0-9._-]+[/]posts[/][^/]+/i.test(u.pathname)) return;
            e.preventDefault();
            e.stopImmediatePropagation();
            location.assign(u.href);
          }, true);
          window.__source11 = true;
        })();
      ''');
    } catch (_) {
      // The Worker retains its copy dialog if injection is unavailable.
    }
  }

  Future<void> _openPost(Uri uri) async {
    if (!mounted || _openingSource) return;
    _openingSource = true;
    try {
      if (!_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the existing result and offer the URL below.
    } finally {
      _openingSource = false;
    }
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Open in Safari'),
      content: SingleChildScrollView(child: SelectableText(uri.toString())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        TextButton(onPressed: () async {
          await Clipboard.setData(ClipboardData(text: uri.toString()));
          if (ctx.mounted) Navigator.pop(ctx);
          _notify('Link copied. Paste it into Safari.');
        }, child: const Text('Copy link')),
      ],
    ));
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
      if (location.origin === 'https://search.basecoc.net' && location.pathname === '/') {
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
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _generation++;
    _banner?.dispose();
    super.dispose();
  }

  Future<void> _rewardStatus(String status) async {
    if (!mounted || !_isHome(Uri.tryParse(await _web.currentUrl() ?? ''))) return;
    await _web.runJavaScript('''
      if (location.origin === 'https://search.basecoc.net' && location.pathname === '/') {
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
        if (location.origin === 'https://search.basecoc.net' && location.pathname === '/') {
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
        child: Stack(fit: StackFit.expand, children: [
          WebViewWidget(controller: _web),
          if (_recovering || _failed)
            ColoredBox(color: const Color(0xff101f28), child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('AI Base Finder', style: TextStyle(color: Color(0xfff2cb80), fontSize: 22)),
                const SizedBox(height: 20),
                if (_failed)
                  const Text('Unable to connect. Check your internet connection.',
                      textAlign: TextAlign.center),
                if (_failed)
                  ElevatedButton(
                    onPressed: () {
                      setState(() { _failed = false; _recovering = true; });
                      _retried = false;
                      _uncertain = false;
                      if (_configured) { _reloadHome(); } else { _start(); }
                    },
                    child: const Text('Try again'),
                  )
                else ...[
                  const CircularProgressIndicator(color: Color(0xfff2cb80)),
                  const SizedBox(height: 14),
                  const Text('Connecting…', style: TextStyle(color: Colors.white)),
                ],
              ]),
            )),
        ]),
      ),
    );
  }
}

bool isPostLink(Uri uri) =>
    uri.scheme == 'https' && uri.port == 443 && uri.userInfo.isEmpty &&
    const {'facebook.com', 'www.facebook.com', 'm.facebook.com'}.contains(uri.host) &&
    RegExp(r'^/[a-z0-9._-]+/posts/[^/]+', caseSensitive: false).hasMatch(uri.path);

extension on Uri {
  String? get originOrNull => scheme == 'https' && hasAuthority ? origin : null;
}
