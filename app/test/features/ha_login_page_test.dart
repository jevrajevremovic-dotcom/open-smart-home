import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/localization/l10n.dart';
import 'package:open_smart_home/features/authentication/application/native_login.dart';
import 'package:open_smart_home/features/authentication/presentation/ha_login_page.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../widgets/app_widget_test.dart' show en;

/// A web view that only records what it is asked; the test plays the page.
class _FakeWeb extends WebViewPlatform {
  final loaded = <Uri>[];
  int cookiesCleared = 0;
  late _Delegate page;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _Controller(params, this);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => page = _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _View(params);

  @override
  PlatformWebViewCookieManager createPlatformCookieManager(
    PlatformWebViewCookieManagerCreationParams params,
  ) => _Cookies(params, this);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.web) : super.implementation();
  final _FakeWeb web;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      web.loaded.add(params.uri);
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  late NavigationRequestCallback request;
  late PageEventCallback started;
  late PageEventCallback finished;
  late WebResourceErrorCallback error;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback cb) async =>
      request = cb;

  @override
  Future<void> setOnPageStarted(PageEventCallback cb) async => started = cb;

  @override
  Future<void> setOnPageFinished(PageEventCallback cb) async => finished = cb;

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback cb) async =>
      error = cb;
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const Placeholder(key: Key('web'));
}

class _Cookies extends PlatformWebViewCookieManager {
  _Cookies(super.params, this.web) : super.implementation();
  final _FakeWeb web;

  @override
  Future<bool> clearCookies() async {
    web.cookiesCleared++;
    return true;
  }
}

void main() {
  final authorize = Uri.parse('http://homeassistant.local:8123/auth/authorize');
  const callback = 'http://open-smart-home.localhost/auth-callback';
  late _FakeWeb web;
  setUp(() => WebViewPlatform.instance = web = _FakeWeb());

  /// Opens the page; the list gets what it is closed with.
  Future<List<Uri?>> open(WidgetTester tester) async {
    final results = <Uri?>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await Navigator.of(context).push<Uri>(
                MaterialPageRoute(
                  builder: (_) => HaLoginPage(
                    authorizeUrl: authorize,
                    isCallback: NativeLoginService.isCallback,
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return results;
  }

  Future<NavigationDecision> go(String url) async =>
      web.page.request(NavigationRequest(url: url, isMainFrame: true));

  testWidgets('only the redirect ends the login, once, without cookies', (
    tester,
  ) async {
    final results = await open(tester);
    expect(web.loaded, [authorize]);
    expect(find.byKey(const Key('web')), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    web.page.finished('$authorize');
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);

    expect(await go('$authorize?step=2'), NavigationDecision.navigate);
    expect(
      await go('http://evil.example/auth-callback?code=x'),
      NavigationDecision.navigate,
    );
    expect(results, isEmpty);

    expect(await go('$callback?code=abc'), NavigationDecision.prevent);
    expect(await go('$callback?code=second'), NavigationDecision.prevent);
    await tester.pumpAndSettle();
    expect(results, [Uri.parse('$callback?code=abc')]);
    expect(web.cookiesCleared, 1, reason: 'no HA session stays behind');
  });

  testWidgets('a page that does not load can be tried again', (tester) async {
    await open(tester);
    web.page.error(
      const WebResourceError(
        errorCode: -1,
        description: 'an icon',
        isForMainFrame: false,
      ),
    );
    await tester.pump();
    expect(find.text(en.oauthPageFailed), findsNothing);

    web.page.error(
      const WebResourceError(
        errorCode: -2,
        description: 'no route',
        isForMainFrame: true,
      ),
    );
    await tester.pump();
    expect(find.text(en.oauthPageFailed), findsOneWidget);
    await tester.tap(find.text(en.retryNow));
    await tester.pump();
    expect(web.loaded, [authorize, authorize]);
    expect(find.byKey(const Key('web')), findsOneWidget);
  });

  testWidgets('closing gives nothing and clears the cookies', (tester) async {
    final results = await open(tester);
    web.page.finished('$authorize');
    await tester.tap(find.byKey(const Key('closeHaLogin')));
    await tester.pumpAndSettle();
    expect(results, [null]);
    expect(web.cookiesCleared, 1);
  });
}
