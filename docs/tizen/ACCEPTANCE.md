# Tizen acceptance checklist

**Status: Jellyfin video playback is confirmed working on UE55AU7022KXXH /
Tizen 6.0 under the real `com.edde746.plezy` identity: picture, audio, seek and
the Flutter controls together. Startup, login, database and in-place signed
upgrade are also verified. Decoder counters, physical remote, long-run stability
and the remaining device-matrix rows are still unverified.**
Use the exact TPK SHA, TV model/firmware, source-input fingerprint and signing
category in every record. Do not substitute editor diagnostics or mocked
channels for device evidence.

## Current device evidence

- The earlier Apps2Samsung deployment opened and then closed, as observed by
  the operator. No exception or root cause was captured; deployment was not
  established as the cause.
- After the operator removed that installation, the unchanged runtime sources
  were rebuilt through `scripts/tizen/build.sh --test-signing`.
- Original failing package: version 2.20.0, API 6.0 / TV / ARM32, disposable
  test-only signing. Its output path was subsequently replaced by the corrected
  build; identify it by the hash below.
- TPK SHA-256: `3a3a274a0ade699ecb1111a136e301119126fe5c6d2ca90d45fa7b62c2cd7bdd`.
- Source-input SHA-256: `25c676937b0993ef879c479112a9a3c5a9bb396337b490dba2000f8db5c8b1cb`
  (matches the previous build; disposable signing changes the package hash).
- Structural inspection and checksum verification passed. SDK SDB 4.2.36
  reported `install completed`; SDK `tizen run` accepted launch with PID 444.
- Installation did not use Apps2Samsung. No agent-issued uninstall was run.
  The operator confirmed that this directly installed package also closes
  immediately. The failure therefore reproduces without Apps2Samsung.
- Bounded SDK-forwarded logging accepted a handshake and captured EGL startup
  on the Novatek / Mali-G52 r23p0 driver, then disconnected. The default launch
  logged selection of Impeller; one temporary `--enable-impeller=false` launch
  omitted that message but also disconnected immediately. Both probes restored
  the previous SDK launch arguments. A renderer switch alone did not resolve
  the exit.
- With operator approval, a separate `com.edde746.plezy.startupprobe` application
  (label **Plezy Startup**) was installed without replacing Plezy. Its TPK
  SHA-256 is `866e43a2d834a3e69d0c8f95740a5e2f81cd67c4d22a90c467dcd4604ac4a4e7`.
  Sanitized native stage tracing captured `create.after-base`, followed by
  `System.EntryPointNotFoundException` at
  `GeneratedPluginRegistrant.IntegrationTestPluginRegisterWithRegistrar`.
  Plugin registration failed before media-player construction.
- The release `.so` omits development-only plugins, but the pinned SDK's
  pre-build `pub get` generated a host registration call for the development
  integration-test plugin; `--no-pub` did not regenerate it for release.
  A compiled-host import/export regression check reproduced the missing
  symbol on the original production TPK.
- After removing the native test plugin from the production dependency graph,
  the release rebuild succeeded. All five compiled native plugin imports now
  match packaged exports; inspection and checksum verification passed.
  Corrected TPK SHA-256:
  `5edf2e14830128a5f185d2be86c2cc920d74f899422467337e467ad1ad58a526`.
  Source-input SHA-256:
  `82b88ecd4a6dffd087a251c270f2629ade035fff02aa353468e3c315c71935c2`.
  This corrected production package has **not** been installed on the TV.
- To avoid replacing an app signed by a different disposable author, a separate
  `com.edde746.plezy.startupfixed` / **Plezy Startup Fixed** diagnostic host was
  compiled with the SDK's public `tz` commands. Its `lib/` and `res/` contents
  are byte-identical to the corrected release; only the C# diagnostic host and
  identity differ. Native compilation had zero warnings/errors, and all five
  plugin imports plus structural inspection passed. Its TPK SHA-256 is
  `8a1dcd1a6be31f0ddbc7a248631699a07c29c29bdaa42e50ee9e729aa7a52780`.
- The fixed diagnostic installation reached 86%, then SDB reported
  `error: target not found`; the initial reconnect failed. The operator later
  confirmed that the TV had been switched off. After power was restored, SDB
  reconnected and listed the original app and both separate diagnostics.
  The installed fixed diagnostic's author-signature XML matches the inspected
  TPK byte-for-byte. No reinstall, uninstall or data deletion was needed.
- The fixed diagnostic launch accepted PID 1262. The bounded logger accepted
  its handshake and showed Dart startup, the first Flutter frame, database-ready
  and credentials-loaded stages without an early disconnect. Native tracing
  reached `create.after-plugins`, captured `TizenSynchronizationContext`, and
  completed player/window creation, focus-skip, channel binding and
  `create.after-player`, followed by `resume`.
- The operator confirmed that the app stayed open on the login page. Their
  subsequent closure was explicitly accidental, not an application crash.
  The same diagnostic was relaunched through the SDK, accepting PID 1940.
  Temporary launch arguments were restored after capture. This verifies a
  startup smoke test of the diagnostic, not playback or upgrade persistence.
- The operator's Jellyfin playback attempt failed with the generic
  `Tizen could not open this stream` message. A native-only trace update was
  compiled with zero warnings/errors and five matching plugin imports, using
  the same diagnostic author and byte-identical production `lib/` and `res/`.
  Its TPK SHA-256 is
  `b66fbf0a0ddf1f0313d3f1261c2e566addfd1f70498d817eb6f3be5dd56e24f3`.
  The first update attempt failed before transfer because SDB had disconnected;
  that transport failure is separate from the playback failure. After reconnect,
  the SDK reported installation completed, the installed signature XML matched
  this update, and its launch accepted PID 2055. No app data was cleared.
  Two retries reached `open.prepared`, audio tracks and `open.subtitle-tracks`,
  then failed with `System.InvalidOperationException` from
  `Tizen.Multimedia.PlayerErrorCodeExtensions.GetException`. Cleanup separately
  raised `AggregateException` with `Player.ValidatePlayerState`: API 6 retains
  the preparation cancellation callback, which is valid only while Preparing.
- The native bridge now discards unavailable optional subtitle metadata only
  while Ready, without publishing a partial subtitle list, and stops cancelling
  completed preparation. Cleanup still disposes native resources if cancellation
  fails. Codecs, authentication, Dart payload and renderer settings are unchanged.
  The linked-source host tests reproduced four failures before the fixes, then
  passed all five checks; geometry passed all 11 checks. These use host-only
  native API doubles and do not prove device playback. CI runs both suites.
  The new diagnostic compiled with zero warnings/errors and five matching imports:
  TPK `9e960ec5ea2a39868d7f282cef92655ced27050642c0c6bf9c6fb5f25d20e38d`,
  host inputs `3e857e42738619fd7321c931277fa45f3f620170a1cd4254e53bb8ed4d13a287`.
  It retains the diagnostic author and identical historical production `lib/`
  and `res/`. Once the TV was reachable again, the SDK reported `install completed`
  as an in-place update (no uninstall, no app data cleared), the installed
  signature XML matched this TPK byte-for-byte, and `tizen run` accepted launch
  with PID 1076. The historical production TPK does not contain these host fixes.
- With that build the operator retried Jellyfin playback. The subtitle-metadata
  failure did not recur: the sanitized trace reached `open.subtitle-unavailable`,
  `open.ready`, `open.play` and `open.complete` on both attempts, and the operator
  confirmed audible playback and working seek. The video plane, however, was not
  visible; the transparent Flutter window showed the TV's own screen behind it.
- Root cause: the bridge set `Display` and the ROI but never
  `DisplaySettings.IsVisible`. The Tizen default is not visible, so the overlay
  plane stayed hidden while audio decoded normally. All three flutter-tizen video
  plugins (`video_player`, `video_player_avplay`, `video_player_videohole`) call
  `player_set_display_visible(player, true)` immediately after setting the display
  and treat failure as fatal; the Plezy reference host sets `IsVisible = true`.
  The fix adds that one call, before preparation, matching the plugin order.
  A linked-source host check now asserts it: three of five native bridge checks
  failed before the fix and all five pass after, with geometry still 11 of 11.
  Host API doubles do not prove the TV composites the plane; that is the open item.
- The disposable author used for every package installed so far was lost with its
  session keyring, so none of those apps can be updated in place. Per BUILD.md the
  resolution is a preserved author key, now held outside the repository, plus the
  operator removing the never-working original `com.edde746.plezy` installation.
  No agent-issued uninstall was performed.
- The overlay never appeared with the visibility fix alone. The operator confirmed
  the TV's own screen still showed through the transparent window, which excludes a
  missing Flutter hole and a failed decode, leaving window stacking. `window.Lower()`
  had placed the separate `plezy-video` window below the whole application, including
  the TV launcher. Lowering was removed and the embedding's public `IsTopLevel` now
  raises the Flutter window above the video window, with the `window.priority.set`
  privilege declared in the manifest; the packaged manifest was checked for it.
  Stack order is launcher, video plane, then Flutter controls.
- TPK `625a5b0746eadb0709cad8ae460227611432bace38f0e464b8d6469455a34bb6` installed
  as an in-place signed upgrade over the previous build: no uninstall, no data
  cleared, installed signature byte-identical to the package, launch PID 530.
  The operator then confirmed working video with audio, seek and visible controls.
  This is a functional confirmation by observation, not a measured A/V benchmark.
- Signing now uses a preserved author key held outside the repository, so upgrades
  install in place. Losing it would again force a reinstall; it is the operator's
  to back up. The per-session disposable authors are no longer used for the TV.
- The first CI-built signed package was installed from the published
  pre-release `tizen-v2.20.1-rc2`, rather than from a local build. Release
  asset TPK SHA-256
  `a76d6153c85c5c82b1d8997a91c8841c3af39df79fd8eca6a25130a89ff8c61e`,
  source-input SHA-256
  `5f2d240394068e19ce13d94b9c29969d3cb1df79bd2e14047af91aa80e2dff82`,
  source revision `16b0ae89c604648b566a4345b3baace35b402d17`, clean tree.
  The hash was checked against `SHA256SUMS` at every hop, including inside the
  deploy container immediately before installation. SDK SDB 4.2.36 reported
  `install completed` as an in-place signed upgrade over the previous build:
  no uninstall, no app data cleared. Launch was accepted.
- With that build the operator confirmed both that the sidebar no longer offers
  a fullscreen toggle and that playback works. Retail `sdbd` refuses arbitrary
  shell verbs, so process liveness was not confirmed from the CLI; only
  `applist` and `was_execute` are available, and the observation is the
  operator's. This is functional confirmation by observation, not a measured
  benchmark, and it does not close the device-matrix rows.
- `inspection.json` remains the build-time report; its installation flag is
  not retroactively changed. Independent cryptographic verification is pending.
- The operator then reported that Home played the launcher's sound but showed
  nothing while Plezy was open; leaving required pressing Back twice. `IsTopLevel`
  makes Flutter's window a notification window at `TIZEN_POLICY_LEVEL_TOP`, above
  every normal window including the launcher, so it is removed together with its
  `window.priority.set` privilege. Mapping the video window now emits `shown`, and
  Dart raises Flutter's window back over it through the embedder's
  `tizen/internal/window` `raiseWindow` (the channel flutter-tizen's
  `tizen_window_manager` wraps), except while the app is hidden or paused. Both
  windows stay in the normal stack, so the launcher opens above them. Host checks
  cover the event and the background guard.
- The signed artifact of `workflow_dispatch` run 37152856101 (source revision
  `ac7c2022`, clean tree, TPK SHA-256
  `5cee44d0336e1a9f8d3169f35473f8a157b46a6ca5afc5870c065c3518419a10`) matched
  `SHA256SUMS` locally and again inside the deploy container. SDK SDB 4.2.36
  reported `install completed` as an in-place signed upgrade: no uninstall, no
  app data cleared, and the installed `author-signature.xml` matches the package
  byte-for-byte. The operator launched it and reported that it "works perfect"
  against the requested checks: Home opens the launcher while browsing and during
  playback, and the controls stay visible over video after playback starts and
  after returning from Home. This is functional confirmation by observation.
- The signed artifact of `workflow_dispatch` run 43928364476 (source revision
  `37820f16`, TPK SHA-256
  `be2d10ada634b3db0a2a05286ce4d3a4354b31ab9cab67152f81319ebf738766`) matched
  `SHA256SUMS` locally. It is the first build with downloads on, and the
  operator reported from the TV that a download to the external drive "works
  perfectly". The drive can only be chosen in the new picker, so the TV lists
  it, lets the app write to it and runs the downloader to completion. This is
  functional confirmation by observation; the installation was not observed
  here.
- A second signed artifact followed the review (run 43956116805, source
  revision `8413d4f4`, TPK SHA-256
  `ac0944a5e7a3d3701e9a9e70fb8ee21b6aca982bef152c4f429f42363ec03069`, matched
  `SHA256SUMS` locally). The operator then reported that the downloaded copy
  plays and that its subtitles work, without saying on which of the two builds
  or whether the subtitles were in the file or a downloaded sidecar. Every
  download's file name ends in a space and a bracketed tag, so the native
  player opens such a `file://` path. An original the server would transcode
  for the TV is untried: the operator streams originals from Jellyfin, which
  is the file a download fetches. In the operator's one standby test with a
  download running, the TV came back to its home screen with Plezy 16 closed,
  so the download stopped with the app. What it does when the app is opened
  again is not reported yet. With the drive unplugged the operator got the
  picker's message for no drive, so the TV takes an unplugged drive out of its
  mount table, which is what the enqueue check reads. The message said folder
  selection is not available on this device; it now says no folders were
  found. Not reported: a download started or restarted with the drive
  unplugged, and a drive mounted under another name.

## Current host regression evidence

- The pinned SDK omitted both native-assets builder registration and test-command
  wiring. Restoring those exposes the host SQLite library; Focal then rejects it
  because it requires glibc 2.33 or newer. The same database test passes on
  glibc 2.35 without changing the application database.
- The SDK backport is now hash-pinned in `tizen/toolchain.json`, applied by
  bootstrap and checked by the wrappers. Three isolated SDK-fixture tests pass,
  covering rejection of the unpatched SDK, idempotence/cache invalidation, and
  preservation of conflicting edits. Both package-inspector tests also pass.
- On the modern Linux host, the selected database/focus/Jellyfin/platform/player
  regression run passed **287 tests, with 3 skipped**. The separate invocation
  with `TIZEN_BUILD=true` passed **all 10 tests**.
- The Back fixtures now use the Flutter binding's key-message dispatcher;
  direct `HardwareKeyboard.handleKeyEvent` had bypassed FocusManager. Their
  physical Escape surrogate tests logical GoBack propagation, not TV key mapping.
  No production focus behavior was changed for this fixture correction.
- The full Linux check formatted 1512 files with no changes, but stopped at the
  analyzer's three-minute deadline under x86 emulation. That Linux invocation
  is not a passing full-check result.
- The complete `scripts/tizen/check.sh` subsequently passed on native macOS ARM64:
  1512 files formatted with no changes, analyzer with zero diagnostics, isolated
  code-generation verification, both Python suites, 287 regression tests with
  3 skips, and all 10 Tizen-defined tests. The analyzer deadline and diagnostic
  allowances were not weakened.
- CI now separates Ubuntu 22.04 host checks from the pinned Focal API-6 package
  build. Actionlint passes. The four guarded upstream workflows have no added
  yamllint findings relative to the baseline; inherited formatting is preserved.
- The workflow has since run on GitHub. Run
  <https://github.com/balcsida/plezy/actions/runs/35648745086> (tag
  `tizen-v2.20.1-rc2`) completed both `tv-arm-release` and
  `tv-arm-signed-release` successfully and attached the package to a
  pre-release. For a pull-request event `tv-arm-signed-release` is skipped, as
  the fork-safety guard intends.
- The port was rebased from upstream `fb763148` (between 2.20.0 and 2.21.0)
  onto the 2.22.0 tag (`1c2381f0`), 217 upstream commits. Upstream 2.22.0 still
  builds with Flutter 3.47.1 and adds no plugins, so the toolchain pins are
  unchanged; the manifest version is now 2.22.0. Eight of the 58 port commits
  conflicted. Upstream's new behaviour is kept with the Tizen gating
  re-applied: external players (now offered on tvOS, still not on Tizen),
  codec acceptance (`accepts()` refuses HEVC and AV1 on Tizen), the audio
  channel limit that replaced downmix (hidden on Tizen with the other mpv-only
  controls), HTTP 403 handling (outranks a reconnect) and the failure view for
  a failed TV-suspend restore (Tizen retries first).
- Upstream's check that skips a restore whose released item changed also
  skipped every Tizen rebuild that no suspend preceded, which records no item.
  `player_resume_screen_test` and `player_wake_screen_test` failed on it; the
  check now applies only to a released player. `check.sh` passes, the full
  suite passes 7,802 tests (9 skipped) with no failures, and the native host
  checks pass 6/6 and 11/11. Device confirmation of the 2.22.0 build is
  pending.
- The operator then reported two faults after powering the TV off and on.
  Plezy covered the TV launcher, which kept the remote, so selecting a video
  opened a launcher tile instead. Home progress also stayed stale through
  refreshes until Plezy was restarted. Two paths raise Plezy's window from the
  background. The standby rebuild re-mapped the video window and Dart raised
  the controls over it, because the lifecycle still read resumed. And after a
  pause, the embedder had marked the view unfocused, so the next focus change
  in Plezy made it activate the window. The host now keeps the video window
  mapped across a reopen. A gap the wake watch sees holds that raise until a
  remote key or a resume shows Plezy is in front. The host's pause sends the
  lifecycle message without unfocusing the view. The stale progress was not
  reproduced on the host; the reporting path is correct there. The likely
  cause is that no resume follows a standby on this TV. A report that fails
  with Wi-Fi down during a brief wake then marks the server offline, and only
  a resume re-probes it. The app now treats an unreported wake as that resume.
  `check.sh` passes (302 tests, 3 skipped; 19 Tizen-defined) and the native
  host checks pass 7/7 and 11/11. Device confirmation is pending.
- The port was rebased from the 2.22.0 tag (`1c2381f0`) onto the 2.26.0 tag
  (`671a0d7b`), 254 upstream commits. Upstream 2.26.0 still builds with
  Flutter 3.47.1, so the toolchain pins are unchanged; the manifest version is
  now 2.26.0. Its new plugins are the store purchase ones, which only
  `SUPPORTER_MODE=iap` builds reach, so no Tizen plugin was added. Six of the
  66 port commits conflicted. Upstream's new behaviour is kept with the Tizen
  gating re-applied: the player screen's mpv configuration block, audio
  passthrough (now offered on iOS and macOS, still not on Tizen), the new
  `isTVDevice` (true on Tizen), the in-player audio filter items, and the
  fork guards on upstream's workflows. The relay generator no longer writes
  Dart, so its Python 3.8 workaround went; it runs under 3.8 as upstream has
  it. Upstream now plays a Plex movie split across part files as one item and
  gives `Player.open` the part's place on the timeline; the Tizen player takes
  it and opens and seeks a part in its own time. `check.sh` passes (324 tests,
  3 skipped; 20 Tizen-defined), the full suite passes 8,462 tests (10
  skipped), and the native host checks pass 7/7 and 11/11. Device
  confirmation of the 2.26.0 build is pending.
- Before that rebase the operator had reported periodic hiccups that interrupt
  playback with loading. No device session was run for it, so the cause below
  is inferred, not measured. The host forwarded every
  `BufferingProgressChanged` under 100 % as buffering. Samsung's own
  flutter-tizen video plugins start a wait only at 5 %, and pley, another
  Samsung TV client, measured that the TV's player reports how full its buffer
  is and plays on under 100 %. Taken as buffering, that raised the loading
  spinner over a playing video. Worse, a server that dropped out and returned
  while the buffer was under 100 % had the screen seek in place to reconnect
  the stream, which throws the TV's buffer away: a hiccup the buffer had
  bridged still ended in a reload. The host test reproduces that seek with the
  old mapping. The percentage is no longer forwarded. A stall is now a position
  that stood still for 1.5 s while playing, and is logged with its position.
  Channels are not watched until a trace shows their position runs.
  The Playback Buffer setting is offered on the TV as well. Large and Extra
  Large have the TV gather 10 s and 20 s of media before it plays on
  (`Player.BufferingTime`), which pley measured the TV to wait for after a
  stall and after every seek too. Auto leaves the TV's own buffering. Both
  times are guesses. On the 2.26.0 base `check.sh` passes (328 tests, 4
  skipped; 25 Tizen-defined), the full suite passes 8,466 tests (11 skipped),
  the native host checks pass 9/9 and 11/11, and the bridge compiles against
  the API-6 reference assemblies. Device confirmation is pending: whether the
  reloads stop, how a stall reads in the log, and what a tier costs on a seek.
- The operator then asked whether downloads work on the TV. They do not: the
  download service has been off on Tizen since the port, as on Apple TV, but
  the controls were hidden with an Apple TV check alone. The TV showed a
  Downloads tab, download buttons, sync entries and a Downloads settings
  section, and a download reported "Download queued" while queuing nothing.
  Those controls now ask `PlatformDetector.supportsDownloads()`, false on Tizen
  and on Apple TV; offline, the TV lands on Settings as Apple TV does. A USB
  drive would not have helped: the package holds no storage privilege and the
  app has no way to pick a drive. `check.sh` passes (329 tests, 5 skipped; 26
  Tizen-defined, 1 skipped) and the full suite passes 8,467 tests (12 skipped).
  Device confirmation is pending.
- Downloads are then switched on for the TV as an experiment, to a USB drive
  only. The service gate is upstream's again (off on Apple TV alone) and
  `supportsDownloads()` follows it. The manifest gains the `externalstorage`
  privilege, which the Flutter-Tizen plugin READMEs say a TV grants without a
  prompt. The TV has no folder picker, so Settings > Downloads lists the mounts
  under `/opt/media` from `/proc/mounts` and stores `<drive>/Plezy/downloads`.
  The TV's own storage is never used: `background_downloader` skips its
  free-space floor on 32-bit ARM, so a download whose folder is not on a
  mounted drive fails instead, after three retries 30 s apart for a drive that
  is slow to mount. A downloaded item's sidecar subtitle is read from its file,
  and a file's path reaches the native player as written: `Uri.ToString()`
  turned a lone `%` in a title into `%25`. Read from source, not run: on Linux
  targets the downloader is pure Dart (isolates, `dart:io`), and its isolates
  reach `path_provider_tizen` through the generated plugin registrant.
  The device evidence above has the operator's confirmation of a download.
  An independent review then moved the refusal from the storage service to the
  enqueue, where it asks the mount table: thrown from the service, it also
  stopped a delete from finding its files. `check.sh` passes (332 tests, 4
  skipped; 29 Tizen-defined), the full suite passes 8,470 tests (11 skipped)
  and the native player checks pass 9/9. Known limits: a stored path names the
  mount (`USBDriveA1`), so a drive mounted under another name reads as
  missing; artwork is kept on the TV while the drive is away; and a download
  deleted while the drive is away leaves its files on the drive. The operator
  has since confirmed that a downloaded copy plays, with subtitles. A standby
  closed the app. Read from source, not run: when the app next opens, the
  downloader deletes the partial file and re-enqueues the task from the start,
  and that restart, like the resume of a paused download, does not pass the
  mount check; it creates its folder itself, so with the drive away it writes
  wherever the path leads if an app may create a folder under `/opt/media`,
  which is unknown. Still unknown: whether that restart completes on the TV,
  and whether the player decodes an original the server would have transcoded.
- `TRADEMARKS.md` asks a distributed fork not to use upstream's server
  (`ice.plezy.app`: the MyAnimeList and AniList sign-in proxy, log upload) or
  its tracker registrations, and the TV build used both. The operator wants
  the fork on its own, with log upload kept. The server URL and the Trakt,
  Simkl, MDBList and MyAnimeList client values are now build-time values with
  upstream's as the defaults, set for the TV build in
  `scripts/tizen/defines.env`. No value is set yet, because the fork has no
  server instance and no registrations of its own: this build still talks to
  upstream's. With a value in the file the constant takes it, and a misspelled
  key fails `test/tizen/defines_test.dart`; both were tried on the host.
  `check.sh` passes (332 tests, 5 skipped; 30 Tizen-defined) and the full suite
  passes 8,470 tests (12 skipped). Log upload has never been tried from the TV.
- The operator chose Cloudflare's free plan over a hosted copy of `server/`,
  and the log upload first. `worker/` is a rewrite of that part as a Worker
  with one SQLite-backed Durable Object, keeping the server's limits and
  answers; its three tests run in the Workers runtime and fail when a limit is
  loosened. It is deployed as `tizenhat` on the operator's account, at
  `https://tizenhat.d-vid-balatoni.workers.dev`, and `PLEZY_SERVER_URL` in
  `scripts/tizen/defines.env` names it. Against the deployed Worker, from a
  workstation: an upload returned a six-character ID, the log read back under
  an upper-case spelling of it, a second upload within the minute got 429 and
  an unknown ID 404. The Worker has no sign-in proxy, so with this value the
  MyAnimeList and AniList sign-in fail on the TV; Trakt, Simkl and MDBList
  still use upstream's registrations. `check.sh` passes (332 tests, 5 skipped;
  30 Tizen-defined). Not tried: an upload from the TV, which is also the first
  HTTPS request from this app to a public host that anyone has watched.
- `d-vid-balatoni` is what Cloudflare made of the account's name. The operator
  asked for `balcsida` in its place, so `PLEZY_SERVER_URL` is now
  `https://tizenhat.balcsida.workers.dev`. The account's `workers.dev`
  subdomain can only be changed in the dashboard, which the operator did. The
  account then listed the Worker at the new address and the earlier one
  stopped answering at once. The new name took some minutes to resolve, and a
  resolver that had been asked for it too early kept answering that it does
  not exist for up to 30 minutes more (the zone's negative TTL). Through the
  address the public resolvers return, from a workstation: an upload returned
  an ID, the log read back, and a log uploaded under the earlier address was
  still there. The signed artifact of run 44830549295 (source revision
  `73af2a17`, TPK SHA-256
  `d6acbf6980d720922bed4d9868ee60713a24673c64f3c9c15f4f4e088f3f4e33`) matched
  `SHA256SUMS`, and its `libapp.so` holds the new address and neither the
  earlier one nor `ice.plezy.app`. An upload from the TV is still untried.
- The operator then asked for the MyAnimeList and AniList sign-in.
  `worker/src/sign-in.ts` is a rewrite of `server/oauth.go` as a second
  Durable Object that, like the original, holds sessions and tokens in memory
  only. Its tests run in the Workers runtime against a stand-in provider (9
  with the log tests), and seven deliberate breakages each fail one: a return
  that is not single-use, a result handed out twice, junk sessions charged to
  an address, sessions that never expire, the secret sent to MyAnimeList, a
  state accepted on the other provider's path, and a result taken by a poll
  the device gave up on. An independent review against `oauth.go` found no way
  for anyone but the holder of the device's secret to get the tokens, nor to
  get them twice. It found one place weaker than the original, that given-up
  poll, which now loses to the device's latest poll. It also named two
  weaknesses the original shares and that are left as they are: whoever sees
  the QR code can sign the TV in to an account of their own, and a person
  talked into scanning someone else's code signs that someone in; and a few
  addresses can fill the session table. A flood can use up the free plan's
  daily requests whatever the Worker does. Deployed with both providers off,
  because the fork has no registrations yet: on the live Worker a start
  answers 400 for either, an unknown session 410, and the logs still read
  back. The TV build is unchanged by this. Not tried: a real sign-in.
- The operator registered a MyAnimeList app for the fork. Its client ID is in
  `worker/cloudflare.config.ts`, which switches that provider on, and in
  `scripts/tizen/defines.env` as `MAL_CLIENT_ID`, because the app refreshes
  its tokens with MyAnimeList directly. On the live Worker, from a
  workstation: a start returned a session and a link; the link redirected to
  MyAnimeList's authorize address with this client ID, the callback
  `https://tizenhat.balcsida.workers.dev/auth/mal/callback` and a 64-character
  plain challenge; MyAnimeList answered that address by sending the browser on
  to its login page rather than refusing the client; and a poll with no result
  was held 50.1 s and answered 204. The Tizen-defined tests pass with the new
  value (30). AniList is still off. Not tried: a sign-in carried through, from
  the TV or anywhere, so the token exchange with the real MyAnimeList, and
  with it the app type the registration was given, is unproven.
- The operator then reported that MyAnimeList issued no client secret for the
  app, which is the kind of registration the proxy needs, and registered an
  AniList client. Its ID is in `worker/cloudflare.config.ts`; its secret was
  taken from the operator's clipboard into the Worker's secret store without
  being shown or written anywhere else. A deploy with the ID and no secret
  had been refused, leaving the live Worker as it was. On the live Worker
  afterwards: an AniList start returned a link; the link redirected to
  AniList's authorize address with this client ID and the callback
  `https://tizenhat.balcsida.workers.dev/auth/anilist/callback`, and no PKCE
  parameters; AniList sent the browser on to its login page; a MyAnimeList
  start still answered 200. AniList needs no value in the app, so the signed
  package of run 44894723969 (TPK SHA-256
  `894b7afa1e59d894f2b22b27ebb932db744f18a7f88e435aa049fccb485cdaa5`) serves
  both. Not tried, for either provider: a sign-in carried through, which is
  the first time the code is exchanged for tokens and, for AniList, the first
  use of the secret.
- The operator registered a Trakt app. Trakt now registers apps for PKCE and
  issued this one no client secret, while the app signs in with Trakt's device
  codes and sent a secret with every token request. Against Trakt, from a
  workstation, with this client ID: a device code was issued; a poll for it
  answered 400, Trakt's "pending", with no secret field, with an empty one
  and with a wrong one alike, and 404 for a code that does not exist. So the
  secret is not checked before the user approves; whether it is afterwards
  cannot be seen without approving a code. Trakt's PKCE page asks that no
  secret be sent, so the app now leaves the field out when its secret is
  empty, in the device poll, the refresh and the revoke, and
  `scripts/tizen/defines.env` sets `TRAKT_CLIENT_ID` and an empty
  `TRAKT_CLIENT_SECRET`; left unset, the build would send upstream's secret
  with this ID. A test fails if the field is sent again. `check.sh` passes
  (333 tests, 5 skipped; 31 Tizen-defined) and the full suite passes 8,471
  tests (12 skipped). Not tried: a Trakt sign-in carried through, and a token
  refresh or revoke without a secret. Simkl and MDBList still use upstream's
  registrations.
- The operator registered Simkl and MDBList apps, the last two. Against each
  provider, from a workstation, with the new client ID: a device code was
  issued (Simkl's AUTH V2 endpoint, MDBList's device authorization) and a poll
  before approval answered `authorization_pending`; Simkl also answered a
  public catalog call that carried the new identity. The app named itself
  `plezy` to both; the TV build now names itself `plezy-16`
  (`TRACKER_APP_NAME`), the short lower-case form Simkl's documentation asks
  for. `scripts/tizen/defines.env` now sets every key the app reads, and the
  test fails on a key left out as well as on a misspelled one. `check.sh` and
  the full suite passed before the MDBList value and that last check were
  added (333 tests, 5 skipped; 31 Tizen-defined; 8,471 in all, 12 skipped);
  the Tizen-defined tests pass with them. With this the TV build uses none of
  upstream's server or registrations, except that Simkl's retired AUTH V1
  client ID is still a constant in the app, used only for a session signed in
  before Simkl's V2, which this build cannot have. Not tried, for any of the
  five trackers: a sign-in carried through on the TV.
- The operator asked for that last ID to go too. It is a build-time value now
  (`SIMKL_LEGACY_CLIENT_ID`), upstream's by default, and the TV build sets it
  to our own Simkl ID, since Simkl registers no new V1 apps. The app picks
  that ID only for a V1 token, and no build under our package ID could sign
  in with V1: upstream moved to V2 in 2.23.0 (4 October 2026) and the package
  ID became ours on 11 November 2026, on 2.26.0. Should one exist anyway:
  against Simkl, from a workstation, a made-up V1-shaped token with our ID
  answered 401 `user_token_failed`, which the app takes as a revoked session
  and asks to sign in again; with an empty ID it answered 412, which the app
  takes for a rate limit, so the ID is not left empty. A real V1 token from
  upstream's app was not tried. `check.sh` passes (333 tests, 5 skipped; 31
  Tizen-defined) and the full suite passes 8,471 tests (12 skipped), now with
  every value set.
- The largest log the app sends was tried against the deployed Worker from a
  workstation, because the free plan allows a Worker 10 ms of CPU time for a
  request: a body of exactly 1 MiB was accepted (log `cby8sz`) and read back
  byte for byte. The app sends a log only when asked to, whole and in one
  request, so an upload is one request of the plan's 100,000 a day. Not
  tried: an upload from the TV.
- The operator then reported three faults on the 2.26.0 build with our
  services: Home's progress is not refreshed after leaving a video with Back;
  mid-video the remote stops controlling the app until Home, which leaves
  the video; and subtitles are not kept from one episode to the next. They
  had uploaded logs from the TV but kept none of the IDs, and the Worker could
  only read a log by its ID. With the operator's token, `GET /logs` now lists
  the logs held (deployed as version `d5b41f9a`; the token is the Worker
  secret `LOGS_ADMIN_TOKEN`). It listed three, so uploads from the TV work:
  `d96e0y` (29 November, info level), `1bq9ny` (30 November) and `5jr455`
  (1 December), both with debug logging. Each starts with a fresh start of
  the app and ends seconds after it: the run that went wrong was gone, as the
  log is kept in memory only. In `d96e0y` a video opened at 31:47, stood still
  for 1.5 s after it started, and was left with Back ten seconds later, after
  which Home fetched its Continue Watching twice; nothing failed at info level.
- On the host, Back after a Home and back, and after a wake the app was not
  told about, reports the position the viewer left at and tells the screens
  below (`test/tizen/player_back_screen_test.dart`, the wake case run by
  hand). The stale progress is therefore not reproduced; its cause is on the
  TV. The Tizen build now also writes its log to a file, line by line, and the
  next run uploads that file ahead of its own lines, so a log taken after a
  restart holds the run before it. The upload also has its header back (the
  app's version, the Tizen build and the model): the device lookup threw on
  Tizen, so no upload from the TV had it. Logged with it: each remote key that
  reaches Flutter with what held focus (never a key that types something),
  the lifecycle and the view's focus events, every stall of a second or more
  of the main thread, which the UI isolate shares on Tizen (flutter-tizen's
  default policy), host calls answered after a second or more, the host's
  position read when it held the thread, each in-place reload and rebuild,
  and the controls raise. These tell apart keys that no longer reach Flutter
  (another window has the remote), keys that land on a control with no
  handler, and a main thread held by the TV's player.
- Upstream fixed the last of those on 15 November (`408da1ab`, #3022, after
  2.26.0): a reload in place unmounted the focused button, focus fell to the
  controls' own scope, and no key handler answered there until Back. The
  Tizen build reloads in place on every resume and every wake, so the fix is
  taken as it stands; its own tests pass here.
- A subtitle the TV shows comes from a WebVTT sidecar fetched from Jellyfin's
  generic subtitle path, and a progress report named a sidecar's row only if
  the sidecar's URL held the row's delivery URL, which that path never does.
  The pick went unreported, so Jellyfin never remembered it for the next
  episode. The sidecars an open fetched now name their row; a test fails if
  the row is matched by URL alone again. Not known yet: whether the operator
  goes to the next episode from the player, which carries the pick itself.
- `check.sh` passes (334 tests, 5 skipped; 33 Tizen-defined), the full suite
  passes 8,480 tests (12 skipped), the native player checks pass 9/9 and the
  Worker's tests 10/10. In the first full run a debounce test of the Discover
  provider, which waits on real time, failed once; it passes alone and in the
  second run. Device confirmation is pending for all of the above.
- The signed artifact of run 46768299925 (TPK SHA-256
  `8a41ced9a1fd2e8aed04e7baa39dde7a0bec9bc3773c1f77173c350dc98d9ca0`) was
  installed by the operator, who reported the remote dead from the start of
  the first video, and still dead after opening and closing the home row.
  Their upload the next morning (`23qkfn`) has its header back and holds one
  fresh run. Browsing, every key reached Flutter. From starting a video
  (09:25:14) to Home (09:25:58), 44 s, not one did, while progress reports went
  out every 10 s and the wake check saw no stall: the app ran, and its window
  did not have the remote. Home paused the app and the player was released,
  hiding the video window. After a standby the resume mapped it again, and
  Back reached Flutter at once. So the first map of the video window took the
  remote, though it asks for focus skip before its first map as ElmSharp says
  it must, and the raise after the map restacked Flutter's window without
  giving it the remote. The host now reports the video window's focus-in and
  focus-out, and Dart activates Flutter's window when the video window takes
  the remote, and on each map, under the guards the raise had: never from the
  background, and after an unreported standby only once a key or a resume
  shows the app in front. Taken in the background, the remote is given back on
  the resume. Host checks cover both sides.
- That upload held no earlier run, though the build that kept one was
  installed: the previous run's file was read and deleted at each start, so it
  survived one restart at most. The log on disk is now never cleared at a
  start; every run appends to it under a line saying when it started, and the
  upload sends the newest megabyte of it.
- In the same log Jellyfin answered both stopped reports after 2.2 s, and the
  route left after its one-second budget: the detail screen refreshed 0.6 to
  1.2 s before the server had the stop. The refresh on return now waits for
  the last exit's stopped report, for up to five seconds.
- `check.sh` passes (335 tests, 5 skipped; 34 Tizen-defined), the full suite
  passes 8,481 tests (12 skipped), the native player checks pass 10/10 and the
  geometry checks 11/11. Device confirmation is pending.
- With the signed artifact of run 46851331502 (TPK SHA-256
  `fc2130d7f3bfbe45ce5cdce1bfd3833f97af93b7915efcb9cb931cd02f057a2f`) the
  remote died again in the first video after a start. The upload (`18pnzj`)
  holds that run and the morning's, so the log on disk works. Flutter's window
  was activated 1 ms after the video window was mapped; no key reached Flutter
  for 34 s; the video window never reported taking the remote; and the app was
  neither paused nor resumed. The operator got the remote back with Home, then
  Plezy's own tile in the home row, so the system activating the app did what
  the app's activation at the map did not. In both logs only the first video
  after a start lost the remote; one started after a resume kept it. The likely
  reading is that the window manager hands the remote on when the video window
  first shows content, after the activation at the map. The host now watches
  every key that reaches the app: the embedder stops the keys of Flutter's
  window, and it registered first, so any key the host sees went to another of
  the app's windows, and Dart activates Flutter's window. Each open also
  activates it again once playing. If neither appears in the next log, the keys
  go to another process.
- In the same log Home refreshed Continue Watching 0.3 to 0.5 s before
  Jellyfin answered the stop (2.1 s); the operator starts videos from there.
  Home now waits for the stop report as the detail page does.
- `check.sh` passes (336 tests, 5 skipped; 35 Tizen-defined), the full suite
  passes 8,482 tests (12 skipped) and the native player checks pass 10/10. The
  host's C# also compiles against the API 6 reference assemblies at C# 7.3,
  which the TV build uses; a lambda discard had failed run 46848132416.
- With the signed artifact of run 46891595907 (source revision `74e0a41b`,
  TPK SHA-256
  `c189f9f4fa2c9d29eae92a03648fa6a77466c0d5c91387e2958df92dcd6f79ae`) the
  operator reported that the remote "seems to work" in the first video after
  a start. This is functional confirmation by observation. No log was
  uploaded, so which of the two ways back took effect, and whether a first key
  is lost, is not known. Progress after Back and subtitles on the next episode
  are not reported yet.
- The operator then reported English subtitles off on the next Ted Lasso
  episode, and Ted Lasso never on Home: the series is reached through the
  library each time. In their upload (`x3jqsj`, three runs kept) Play Next
  carried the subtitle as an intent (English, subrip), and it was declined at
  the next episode's catalog before the open, so no sidecar was fetched and
  the subtitle stayed off. The carry scored a row its title names exactly and
  one that merely contains it alike (3), so "English" tied with a row such as
  "English [SDH]", and a tie at the top declines. An exact title now scores 4
  in the subtitle carry; a pair it cannot tell apart still declines, as
  upstream requires (#1717). The catalog itself is not in the log, so the
  SDH row is inferred; a declined carry now logs the rows it weighed.
- The same log shows Jellyfin's Next Up carrying Ted Lasso on every refresh
  (the series was looked up for its last play date). Continue Watching keeps
  one row a series, and an in-progress episode always won over Next Up, so an
  episode left half-watched long ago could stand for the series with its old
  date at the end of the shelf. Not confirmed: the rows are not in the log.
  The series' most recent row now wins, and the debug log names the rows.
- `check.sh` passes (336 tests, 5 skipped; 35 Tizen-defined) and the full
  suite passes 8,485 tests (12 skipped).
- The operator then reported another app's screen over the picture: they left
  Plezy for YouTube, came back 45 minutes later with Plezy still running, and
  every video they opened played under YouTube's paused player screen (title,
  transport, suggestions), while Plezy's own controls still worked. Their
  upload (`tcxpff`) has the pause at 21:20:49, the resume at 22:05:40 and four
  opens after it, each with `video window shown` and the controls activated.
  So the map was made and reported, and the picture still lay under a window
  of another app. The likely cause, not confirmed on the TV: the video window
  is hidden on a pause and shown on the next open, and a show after a hide
  keeps the window's old place in the stack, below the app opened in between;
  only the launch request raises anything, and it raises Flutter's window
  alone. The host now pulls the video window up (`elm_win_raise`) on each
  map, before Dart activates the controls over it. A reopen still does not
  map, so nothing new can land over the TV launcher after an unreported
  standby. Native bridge host checks pass 10/10, and 9/10 without the fix.
- The signed artifact of `workflow_dispatch` run 47551364063 (source revision
  `c167a713`, TPK SHA-256
  `b932a429385a097f94c1511ec67090eff231103b9eda64032ec5392729a4717a`) matched
  `SHA256SUMS` locally and inside the deploy container. The first attempt was
  refused with `Author certificate not match`: the operator's last installs
  had gone through a tool that signs with its own author. The operator then
  reset the TV, and SDK SDB 4.2.36 reported `install completed` as a fresh
  install, so sign-ins and settings start over; `applist` lists
  `com.balcsida.plezy16`. Two things kept the TV from answering before that:
  it serves one SDB client at a time, and another SDB server on the same host
  held the connection (the TV accepts the TCP connection and resets the
  handshake); and the SDK's `tizen install` unpacks the manifest beside the
  TPK, so it fails with a `NullPointerException` in a directory its user
  cannot write to. Not launched or observed: whether another app's screen
  still lies over the picture is the operator's to confirm.

## Verification tiers

1. Static analysis and workflow/shell/Python checks.
2. Host Dart tests, including current non-Tizen database/focus/Jellyfin tests.
3. Native geometry assertions and C# compilation.
4. Release-mode ARM32 package build and structural inspection.
5. Independent signature/trust verification and installation authorization.
6. Actual TV behavior, persistence, remote control and resource measurements.

Only report a tier as passed with its own executed evidence. An SDK-generated
signature and a package containing signature XML do not establish tiers 5–6.

## Isolated device storage suite

`integration_test/tizen_storage_test.dart` exercises native path/preferences
plugins, AES-GCM credential wrapping, a real Drift/sqflite transaction, schema
creation and database reopen. It uses a unique temporary database and synthetic
data, then deletes only its own fixture directory and preference key. It does
not prove persistence across application/process restarts or a real upgrade.

This suite is **authored but not device-packaged/executed**. Before execution,
prepare a separate test application identity and the same build-local SQLite
hook configuration as `build.sh`, in an isolated source copy. Follow the pinned
integration-test guide in `.agents/skills/flutter-tizen-integration-test/`.
Add `integration_test_tizen` **only to that isolated harness**, from
`https://github.com/flutter-tizen/plugins`, path `packages/integration_test`,
ref `49f314d80f66e0c7c6106f4a2bc0af9a2bf72bba`. Declare it as a harness runtime
dependency if testing a release build; release tooling excludes dev-only
native plugins. Keep it out of the production app dependency graph to avoid
stale registration calls in the pinned SDK's `pub get` → `--no-pub` path.
Do not replace an installed production app or modify its signing identity merely
to run tests. Completing this isolated device harness is still pending.

The existing vault's security model is retained: AES-GCM ciphertext in database
records, with the key in app-private preferences. This protects against casual
database-only inspection; it is **not hardware-backed key storage**, and access
to both preferences and the database permits recovery.

## Device matrix

Use a dedicated Jellyfin test account/library and synthetic media, not personal
credentials in scripts, logs, screenshots or bug reports.

| Area | Required acceptance |
| --- | --- |
| Startup | Cold/warm launch, no unsupported-plugin crash, no fork Sentry traffic |
| Server | Discovery/manual URL, HTTPS certificate validation, `/jellyfin` base path |
| Authentication | Login/relogin, expired token, rejected unsupported headers; no URL/token logs |
| Direct play | H.264/AAC stereo MP4 within the conservative profile |
| Transcode | Unsupported container/codec/audio triggers compatible H.264/AAC HLS, not an unsafe direct fallback |
| HLS | Master/media playlists, segment URLs, seek ranges, redirects and origin/credential boundaries |
| Audio | Sparse server indexes, language selection, paused selection without autoplay, transcode re-selection |
| Subtitles | SRT/VTT UTF-8, off, seek/replacement cancellation, base paths, same-origin redirect enforcement |
| Unsupported captions | Explicit conversion/burn-in flow for ASS/SSA/bitmap formats; never claim native styling |
| Resume/reporting | Resume offset, progress cadence, watched/completed state, stop/transcode cleanup |
| Remote | Physical arrows, Enter/OK/select, one Back action, key hold/repeat, menus and dialogs |
| Focus | Visible TV focus, route/dialog return restoration, no native-window focus theft |
| Geometry | Non-fullscreen viewport, contain/cover/fill, aspect ratios, native crop reset, overlays |
| Lifecycle | Home/app switch, suspend during prepare/seek, resume paused picture without autoplay |
| Ownership | Rapid A→B→C replacement, stale prepare/seek/error events and stale disposal |
| Completion/error | Video window hidden/released, state cleaned up, retry works |
| Storage | Login/preferences/history survive process restart and signed upgrade, migration/FK/rollback behavior |
| Failures | Offline server, TLS error, unsupported codec, denied media, empty/corrupt preferences/database |
| Long run | Repeated opens/seeks/suspend/resume, memory growth, buffering, audio/video sync |

Physical key mapping and system Back delivery are not established by Flutter
key-event tests. No native key forwarding/grabbing or fake window-manager API is
used. The TV's own runtime must confirm the single Flutter input path.

## Performance and privacy

One diagnostic launch recorded a first Flutter UI frame at 128 ms, database-ready
at 1435 ms and credentials-loaded at 2025 ms, relative to Dart main. These exclude
native startup before Dart main and are not cold/warm benchmarks or video-frame
measurements. Memory, seek and frame-drop results remain unmeasured. Dedicated
opt-in playback timing instrumentation is still pending. Record prepare completion
separately from an actually observed first video frame; never rename a prepare
callback into a measured first-frame event.

For manual acceptance, record cold/warm startup, request-to-prepare, visible
first frame, seek completion, memory before/after repeated playback, and playback
stability at the conservative bitrate. Use the same synthetic clip/conditions
for comparisons. Mark unavailable decoder/renderer counters as **unknown**, not
hardware acceleration or zero dropped frames.

Do not upload raw SDK/device logs. Check for authenticated URLs, tokens, headers,
key paths and personal metadata locally before sharing any bounded, redacted
extract. Only the explicitly allowlisted build artifacts belong in ordinary PR CI.

## Remaining implementation/review work

- Finish legacy local helper CLI audit; only `scripts/tizen/` is the supported
  fork build path. Upstream CI/release workflows are repository-guarded.
- Complete the plugin/settings capability audit and non-Tizen regression run.
- Exercise native playback/track/lifecycle races, real HLS authentication and
  subtitle burn-in/conversion, not just fake channel responses.
- Execute the isolated device suite and process-restart/upgrade checks.
- Establish independent cryptographic verification and Samsung entitlement.

Do not call the port production-ready while these acceptance gates remain open.
