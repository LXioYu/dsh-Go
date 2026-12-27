// Update sources without a beta channel token: compare our release feed and
// GitHub, with accelerators as a last resort. Never use go.chimneys.ai here.
// The copy can be moved or dropped at build time
// (DSH_UPDATE_MIRROR).

import 'dart:convert';

import 'package:dsh_app/update/checker.dart';
import 'package:dsh_app/update/release.dart';
import 'package:dsh_app/update/update_config.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _api = 'https://api.github.com/repos/LXioYu/dsh-Go/releases/latest';
const _apk = 'dsh-go-0.9.0-arm64.apk';
const _githubApk = 'https://github.com/LXioYu/dsh-Go/releases/download/v0.9.0/$_apk';
const _manifest = 'https://github.com/LXioYu/dsh-Go/releases/latest/download/update.json';
const _mirror = 'https://dl.example.com';
const _mirrorFeed = '$_mirror/update.json';
const _mirrorApk = '$_mirror/download/0.9.0/$_apk';

void main() {
  group('defaults', () {
    // This fork ships chroot builds, so the update check reads its own releases:
    // upstream's APKs and dl.chimneys.ai's copies cannot install over them.
    final sources = defaultUpdateSources();

    test("the fork's release files only; no dl.chimneys.ai copy, nothing on go.chimneys.ai", () {
      expect(sources.channel, isNull);
      expect(sources.feed, isNull);
      expect(sources.mirrors.map((m) => m.id), ['github', 'ghfast', 'gh-proxy']);
      final endpoints = sources.metadataEndpoints();
      expect(endpoints.map((e) => e.id), ['manifest:github', 'api', 'manifest:ghfast', 'manifest:gh-proxy']);
      expect(endpoints.map((e) => e.url.toString()).take(2), [_manifest, _api]);
      expect(endpoints.every((e) => e.headers.isEmpty), isTrue);
      final urls = sources.downloadUrls([Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [
        _githubApk,
        'https://ghfast.top/$_githubApk',
        'https://gh-proxy.com/$_githubApk',
      ]);
      expect(urls.first.label, 'GitHub');
      expect(urls.every((u) => u.headers.isEmpty), isTrue);
      expect([for (final e in endpoints) e.url.host], isNot(contains('go.chimneys.ai')));
      expect([for (final e in endpoints) e.url.host], isNot(contains('dl.chimneys.ai')));
    });

    test('the shipped configuration (no token in tests) is the same', () {
      final shipped = defaultUpdateSources();
      expect(shipped.channel, isNull);
      expect(shipped.feed, isNull);
      expect(shipped.metadataEndpoints().map((e) => e.id), sources.metadataEndpoints().map((e) => e.id));
      expect(shipped.mirrors.map((m) => m.id), sources.mirrors.map((m) => m.id));
    });

    test('preference cannot move an accelerator ahead of official sources', () {
      expect(sources.metadataEndpoints(preferred: 'api').map((e) => e.id).first, 'manifest:github');
      expect(sources.metadataEndpoints(preferred: 'api')[1].id, 'api');
      expect(sources.metadataEndpoints(preferred: 'manifest:gh-proxy').map((e) => e.id), [
        'manifest:github',
        'api',
        'manifest:gh-proxy',
        'manifest:ghfast',
      ]);
    });

    test("the fork's releases/latest names the chroot build: tag, assets and digest", () async {
      const release = '{"tag_name": "chroot-v2.3.3-12271624", "draft": false, ' 
          '"prerelease": false, "name": "DSH Go chroot 2.3.3 (build 12271624)", ' 
          '"body": "Chroot-enabled arm64 release", "published_at": "2026-12-27T08:23:55Z", ' 
          '"html_url": "https://github.com/LXioYu/dsh-Go/releases/tag/chroot-v2.3.3-12271624", ' 
          '"assets": [{"name": "dsh-go-2.3.3-chroot-arm64.apk", ' 
          '"browser_download_url": "https://github.com/LXioYu/dsh-Go/releases/download/chroot-v2.3.3-12271624/dsh-go-2.3.3-chroot-arm64.apk", ' 
          '"size": 287953261, ' 
          '"digest": "sha256:24d3cbcadf4310de467708038cfc3a3a8cabe6210f0f05da2a331df1068f5704"}, ' 
          '{"name": "SHA256SUMS", ' 
          '"browser_download_url": "https://github.com/LXioYu/dsh-Go/releases/download/chroot-v2.3.3-12271624/SHA256SUMS", ' 
          '"size": 96}]}';
      final http = FakeHttp({_api: (_, _) => textResponse(release)});
      final result = await UpdateChecker(http: http, sources: sources).check();
      final found = result as CheckFound;
      expect(found.endpoint.id, 'api');
      expect(found.release.version.toString(), '2.3.3+12271624');
      expect(found.release.tag, 'chroot-v2.3.3-12271624');
      final arm = found.release.apkFor(ApkFlavor.arm64)!;
      expect(arm.name, 'dsh-go-2.3.3-chroot-arm64.apk');
      expect(arm.size, 287953261);
      expect(arm.sha256, '24d3cbcadf4310de467708038cfc3a3a8cabe6210f0f05da2a331df1068f5704');
      expect(arm.url.toString(), endsWith('/chroot-v2.3.3-12271624/dsh-go-2.3.3-chroot-arm64.apk'));
      // No update.json on the fork's releases: the API is the answer.
      expect(found.release.apks, hasLength(1));
    });
  });

  group('another copy of the release files (DSH_UPDATE_MIRROR)', () {
    final sources = buildUpdateSources(mirror: '$_mirror/');

    test('its update.json comes first, then GitHub; downloads try it first', () {
      expect(sources.feed.toString(), _mirrorFeed);
      expect(sources.mirrors.map((m) => m.id), ['dshgo', 'github', 'ghfast', 'gh-proxy']);
      final urls = sources.downloadUrls([Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [
        _mirrorApk,
        _githubApk,
        'https://ghfast.top/$_githubApk',
        'https://gh-proxy.com/$_githubApk',
      ]);
      expect(urls.first.label, 'dl.example.com');
    });

    test('a manifest from the mirror: its URL first, no duplicate', () {
      final urls = sources.downloadUrls([Uri.parse(_mirrorApk), Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [
        _mirrorApk,
        _githubApk,
        'https://ghfast.top/$_githubApk',
        'https://gh-proxy.com/$_githubApk',
      ]);
    });

    test('whatever worked last still moves to the front', () {
      final urls = sources.downloadUrls([Uri.parse(_githubApk)], preferredMirror: 'github');
      expect(urls.first.url.toString(), _githubApk);
      expect(urls[1].url.toString(), _mirrorApk);
    });

    test('checksums go through the mirror too', () {
      final sums = githubReleaseAsset('v0.9.0', checksumsName);
      expect(sources.downloadUrls([sums]).first.url.toString(), '$_mirror/download/0.9.0/SHA256SUMS');
    });

    test('the configured feed answers when GitHub is down', () async {
      final manifest = jsonEncode({
        'schema': 1,
        'version': '0.9.0+10251518',
        'tag': 'v0.9.0',
        'assets': {
          'arm64': {'name': _apk, 'size': 185254217, 'sha256': '1c' * 32, 'url': _mirrorApk},
        },
      });
      final http = FakeHttp({_mirrorFeed: (_, _) => textResponse(manifest)});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [_mirrorFeed, _manifest, _api]);
      final found = result as CheckFound;
      expect(found.endpoint.id, 'feed');
      expect(found.release.apks[ApkFlavor.arm64]!.url.toString(), _mirrorApk);
    });

    test('the mirror is down or answers with an error page: GitHub answers', () async {
      var http = FakeHttp({_manifest: (_, _) => textResponse(fixture('update.json'))});
      var result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [_mirrorFeed, _manifest]);
      expect((result as CheckFound).endpoint.id, 'manifest:github');

      http = FakeHttp({
        _mirrorFeed: (_, _) => textResponse('<html>502</html>', status: 502),
        _manifest: (_, _) => textResponse(fixture('update.json')),
      });
      result = await UpdateChecker(http: http, sources: sources).check();
      expect((result as CheckFound).endpoint.id, 'manifest:github');
    });
  });

  group('the mirror only maps tagged release files', () {
    final mirror = UpdateMirror.selfHosted(_mirror);

    test('tag → version directory', () {
      expect(
        mirror.rewrite(githubReleaseAsset('v1.3.0-beta.1', 'dsh-go-1.3.0-beta.1-x64.apk')).toString(),
        '$_mirror/download/1.3.0-beta.1/dsh-go-1.3.0-beta.1-x64.apk',
      );
    });

    test('nothing else', () {
      expect(mirror.rewrite(githubLatestAsset(updateManifestName)), isNull);
      expect(mirror.rewrite(githubReleaseAsset('0.9.0', _apk)), isNull);
      expect(mirror.rewrite(Uri.parse('https://github.com/someone/else/releases/download/v1.0.0/a.apk')), isNull);
      expect(mirror.rewrite(Uri.parse(_mirrorApk)), isNull);
    });
  });

  group('overrides', () {
    test('another feed; downloads still try our copy first', () {
      final sources = buildUpdateSources(feed: 'https://update.example.com/dsh/update.json');
      expect(sources.feed.toString(), 'https://update.example.com/dsh/update.json');
      expect(sources.metadataEndpoints().first.id, 'feed');
      expect(sources.mirrors.first.id, 'dshgo');
      expect(buildUpdateSources(feed: '').feed, isNull);
      expect(buildUpdateSources(mirror: _mirror, feed: '').feed, isNull);
    });

    test('no copy at all: GitHub and its fallbacks', () {
      final sources = buildUpdateSources(mirror: '');
      expect(sources.feed, isNull);
      expect(sources.mirrors.map((m) => m.id), ['github', 'ghfast', 'gh-proxy']);
      expect(sources.metadataEndpoints().map((e) => e.id), [
        'manifest:github',
        'api',
        'manifest:ghfast',
        'manifest:gh-proxy',
      ]);
    });

    test('accelerators replaced or dropped', () {
      expect(buildUpdateSources(accelerators: 'https://a.example/').mirrors.map((m) => m.id), [
        'dshgo',
        'github',
        'custom0',
      ]);
      expect(buildUpdateSources(accelerators: '').mirrors.map((m) => m.id), ['dshgo', 'github']);
    });
  });

  group('DSH Run preview track (DSH_UPDATE_CHANNEL=run)', () {
    const runFeed = 'https://dl.chimneys.ai/run/update.json';
    const runApk = 'https://dl.chimneys.ai/run/1.6.2-run.1/dsh-run-1.6.2-run.1-arm64.apk';
    final sources = buildUpdateSources(updateChannel: 'run', channelToken: 'dshc_should_be_ignored');

    test('asks only dl.chimneys.ai/run/update.json; never GitHub, mirrors, or beta channel', () {
      expect(sources.channel, isNull);
      expect(sources.feed.toString(), runFeed);
      expect(sources.useGithubApi, isFalse);
      expect(sources.mirrors, isEmpty);
      final endpoints = sources.metadataEndpoints();
      expect(endpoints.map((e) => e.id), ['feed']);
      expect(endpoints.single.url.toString(), runFeed);
      expect(endpoints.single.headers, isEmpty);
    });

    test('downloads only the run APK URL and drops any GitHub fallback URL', () {
      final urls = sources.downloadUrls([Uri.parse(runApk), Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [runApk]);
      expect(urls.single.label, 'dl.chimneys.ai');
      expect(urls.single.headers, isEmpty);
    });

    test('checker reads the run feed only and fails cleanly without falling back to GitHub', () async {
      final manifest = jsonEncode({
        'schema': 1,
        'channel': 'run',
        'version': '1.6.2-run.1+12052130',
        'tag': 'v1.6.2-run.1',
        'title': 'DSH Run 1.6.2-run.1',
        'assets': {
          'arm64': {
            'name': 'dsh-run-1.6.2-run.1-arm64.apk',
            'size': 220000000,
            'sha256': '2a' * 32,
            'url': runApk,
          },
        },
      });
      final http = FakeHttp({runFeed: (_, _) => textResponse(manifest), _manifest: (_, _) => textResponse(fixture('update.json'))});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [runFeed]);
      final found = result as CheckFound;
      expect(found.endpoint.id, 'feed');
      expect(found.release.version.toString(), '1.6.2-run.1+12052130');
      expect(found.release.apks[ApkFlavor.arm64]!.url.toString(), runApk);

      final down = FakeHttp({runFeed: (_, _) => textResponse('nope', status: 404), _manifest: (_, _) => textResponse(fixture('update.json'))});
      final failed = await UpdateChecker(http: down, sources: sources).check();
      expect(down.urls, [runFeed]);
      expect((failed as CheckFailed).failure, CheckFailure.noRelease);
    });

    test('honors mirror and feed overrides', () {
      expect(buildUpdateSources(updateChannel: 'run', mirror: '$_mirror/').feed.toString(), '$_mirror/run/update.json');
      expect(
        buildUpdateSources(updateChannel: 'run', feed: 'https://custom.example/run.json').feed.toString(),
        'https://custom.example/run.json',
      );
    });
  });
}
