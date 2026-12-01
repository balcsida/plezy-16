part of '../../video_player_screen.dart';

bool shouldPauseVideoForBackground({required bool isHandheld, required bool isTv, required bool isAutomotive}) =>
    isHandheld || isTv || isAutomotive;

extension _VideoPlayerLifecycleMethods on VideoPlayerScreenState {
  void _enqueueLifecycleTransition(String label, Future<void> Function() transition) {
    _lifecycleTransition = _lifecycleTransition
        .catchError((Object error, StackTrace stackTrace) {
          appLogger.w('Previous lifecycle transition failed', error: error, stackTrace: stackTrace);
        })
        .then((_) async {
          if (!mounted || _shuttingDown) return;
          try {
            await transition();
          } catch (e, stackTrace) {
            appLogger.w('Lifecycle transition failed during $label', error: e, stackTrace: stackTrace);
          }
        });
  }

  void _recordLifecycleState(String state, {String? action}) {
    final isTv = PlatformDetector.isTV();
    final pipActive = PipService().isPipActive.value;
    final breadcrumbData = <String, dynamic>{
      'state': state,
      'isTv': isTv,
      'autoPipEnabled': _autoPipEnabled,
      'pipActive': pipActive,
      'pipTransitionInFlight': _androidAutoPipTransitionInFlight,
      'hiddenForBackground': _hiddenForBackground,
      'playerSuspendedForTvBackground': _tvSuspend.suspended,
      'mediaControlsSuspendedForTvBackground': _mediaControls.suspendedForTvBackground,
      'backend': _playerBackendLabel,
    };
    if (action != null) {
      breadcrumbData['action'] = action;
    }

    Sentry.addBreadcrumb(
      Breadcrumb(message: 'Player lifecycle $state', category: 'player.lifecycle', data: breadcrumbData),
    );

    appLogger.d(
      'Player lifecycle: state=$state'
      '${action != null ? ' action=$action' : ''}'
      ' isTv=$isTv'
      ' autoPipEnabled=$_autoPipEnabled'
      ' pipActive=$pipActive'
      ' pipTransitionInFlight=$_androidAutoPipTransitionInFlight'
      ' hiddenForBackground=$_hiddenForBackground'
      ' playerSuspendedForTvBackground=${_tvSuspend.suspended}'
      ' mediaControlsSuspendedForTvBackground=${_mediaControls.suspendedForTvBackground}'
      ' backend=$_playerBackendLabel',
    );
  }

  void _setAndroidAutoPipTransitionInFlight(bool value, {required String reason}) {
    if (!Platform.isAndroid || _androidAutoPipTransitionInFlight == value) return;
    _androidAutoPipTransitionInFlight = value;
    _recordLifecycleState('pip_transition', action: '${value ? 'started' : 'cleared'}:$reason');
  }

  Future<void> _handleAppHidden() async {
    if (_shouldSkipForPip) {
      _recordLifecycleState('hidden', action: 'skipped_for_pip');
      return;
    }

    final isTv = PlatformDetector.isTV();
    final isAutomotive = PlatformDetector.isAutomotive();
    final shouldPauseForBackground = shouldPauseVideoForBackground(
      isHandheld: PlatformDetector.isMobile(context),
      isTv: isTv,
      isAutomotive: isAutomotive,
    );

    // A Watch Together room stops waiting for a player the background pauses.
    // A covered desktop window keeps playing, so its player stays in the room.
    if (shouldPauseForBackground) _watchTogetherProvider?.setBackgrounded(true);

    final currentPlayer = player;
    if (currentPlayer == null || !_isPlayerInitialized) {
      _recordLifecycleState('hidden', action: 'skipped_no_player');
      return;
    }

    if (widget.isLive && shouldStopLiveSessionForTvBackground(isTv: isTv, policy: _live.session?.backgroundPolicy)) {
      _stopLiveSessionForTvBackground();

      // Start the server cleanup before releasing the native stream. tvOS may
      // suspend the process shortly after this lifecycle callback returns.
      final stoppedReport = _sendStoppedProgressOnce();
      try {
        await currentPlayer.stop();
      } catch (e, stackTrace) {
        appLogger.w('Failed to stop live player while backgrounding', error: e, stackTrace: stackTrace);
      }
      await stoppedReport;
      if (!mounted || _shuttingDown || currentPlayer != player) return;
      await _mediaControls.suspendForTvBackground('hidden_live_stopped');
      _recordLifecycleState('hidden', action: 'live_stopped_exit_on_resume');
      return;
    }

    // Pause first so Android MPV does not keep decoding against a transient
    // background surface while the app is locking or hiding.
    if (shouldPauseForBackground) {
      // Sticky latch: a car with the Automotive compatibility mode delivers
      // onPause *and* onStop, so this runs twice, and the second pass must not
      // overwrite the latch with the already-paused state. Cleared on resume.
      final wasActive = currentPlayer.state.isActive;
      _wasPlayingBeforeInactive = _wasPlayingBeforeInactive || wasActive;
      if (wasActive) {
        try {
          // On a car this is the driving transition itself, on every head unit whose vehicle cannot
          // report its restrictions. It is forced on this peer alone, so it must not travel to the
          // rest of a Watch Together room; elsewhere backgrounding keeps its existing meaning.
          if (isAutomotive) {
            if (await _pauseWithoutDisturbingTheRoom(currentPlayer)) {
              // The sync layer owns this pause and its resume. Drop the latch so the screen does not
              // also restore playback on the way back and ask the room to play along with it.
              _wasPlayingBeforeInactive = false;
            }
          } else {
            await _pauseWithPlaybackIntent(currentPlayer);
          }
          appLogger.d(
            'Video paused due to app being hidden '
            '(${isAutomotive
                ? 'automotive'
                : isTv
                ? 'tv'
                : 'handheld'})',
          );
        } catch (e) {
          appLogger.w('Failed to pause video before background transition', error: e);
        }
      }
    }

    if (!mounted || _shuttingDown || currentPlayer != player) return;

    _suspendLiveTimelineForBackground();

    if (isTv) {
      await _mediaControls.suspendForTvBackground('hidden');
      if (_armTvBackgroundPlayerSuspendTimer()) {
        _recordLifecycleState('hidden', action: 'tv_background_pause_suspend_armed');
      } else {
        _recordLifecycleState('hidden', action: 'tv_background_pause_only');
      }
      return;
    }

    _hiddenForBackground = true;
    await currentPlayer.setVisible(false, restoreOnWindowVisible: Platform.isMacOS);
    _recordLifecycleState('hidden', action: 'render_hidden');
  }

  Future<void> _handleAppResumed() async {
    if (_shuttingDown) return;
    _recordLifecycleState('resumed', action: 'begin');
    _watchTogetherProvider?.setBackgrounded(false);

    if (_consumeLiveExitOnResume()) {
      _recordLifecycleState('resumed', action: 'exit_stopped_live_session');
      await _handleBackButton();
      return;
    }

    if (Platform.isAndroid && _androidAutoPipTransitionInFlight && !PipService().isPipActive.value) {
      _setAndroidAutoPipTransitionInFlight(false, reason: 'resume_without_pip');
    }

    final currentPlayer = player;

    // Restore render layer if it was hidden for background, then force a
    // video-output refresh before any auto-resume logic runs.
    if (_hiddenForBackground && currentPlayer != null && _isPlayerInitialized) {
      await currentPlayer.setVisible(true);
      if (!Platform.isMacOS) {
        await currentPlayer.updateFrame();
      }

      if (!mounted || _shuttingDown || currentPlayer != player) return;

      _hiddenForBackground = false;
      _recordLifecycleState('resumed', action: 'render_restored');
    }

    // A TV background suspend released the native pipeline via stop();
    // rebuild the playback session in place before the media-control restore
    // below can act on the stopped player.
    final isTizen = PlatformDetector.isTizen();
    if (shouldRebuildPlayerOnResume(
      suspended: _tvSuspend.suspended,
      isTizen: isTizen,
      isLive: widget.isLive,
      openSettled: _firstFrame.uiReady.value || _hasFatalPlaybackError,
    )) {
      if (isTizen) {
        // The host paused natively before Dart saw the lifecycle message, so
        // the intent never learned of it and still says what the viewer
        // last asked for: a video that was playing plays on.
        await _rebuildTizenPlayer();
      } else {
        await _restorePlayerAfterTvBackgroundSuspend();
      }
      if (!mounted || _shuttingDown || currentPlayer != player) return;
    }
    // TV never hides the render layer on background (_handleAppHidden returns
    // early without setting _hiddenForBackground), but the screensaver can
    // still destroy the surface. Kick the video output so a missed surface
    // callback can't leave the picture black: mpv re-attaches via
    // refreshVideoOutput, ExoPlayer just reapplies sizing/z-order.
    else if (!_hiddenForBackground &&
        Platform.isAndroid &&
        PlatformDetector.isTV() &&
        currentPlayer != null &&
        _isPlayerInitialized) {
      await currentPlayer.updateFrame();
      if (!mounted || _shuttingDown || currentPlayer != player) return;
      _recordLifecycleState('resumed', action: 'tv_video_output_kick');
    }

    // Restore media controls and wakelock when app is resumed.
    if (_isPlayerInitialized && mounted && !_shuttingDown) {
      _mediaControls.resumeAfterTvBackground('app_resumed');
      await _mediaControls.restoreAfterResume();
    }

    _resumeLiveTimelineAfterBackgroundIfNeeded();
    _recordLifecycleState('resumed', action: 'complete');
  }

  /// The resume profile picker now covers this player
  /// ([VideoPlayerScreenState.holdActivePlaybackUntil]); the play-intent gates
  /// stay shut until [until] completes. Whatever already started is paused:
  /// the app's return races the picker's push, and the resume restore, a
  /// room's catch-up or a native resume may have got there first. A room stops
  /// waiting for this user meanwhile instead of pausing for everyone, and
  /// catches the player up once a profile is chosen.
  void _holdPlaybackForProfileSelection(Future<void> until) {
    if (!mounted || _shuttingDown) return;
    _profileSelectionHolds++;
    _recordLifecycleState('profile_selection', action: 'hold');
    _watchTogetherProvider?.setAwaitingProfileSelection(true);
    final currentPlayer = player;
    if (currentPlayer != null && (currentPlayer.state.playing || _playbackIntentShouldPlay)) {
      _dispatchPlaybackIntent(_pauseWithPlaybackIntent(currentPlayer), source: 'Profile selection');
    }
    unawaited(
      until.catchError((Object _) {}).whenComplete(() {
        if (!mounted) return;
        _profileSelectionHolds--;
        if (_playbackHeldForProfileSelection) return;
        _recordLifecycleState('profile_selection', action: 'released');
        _watchTogetherProvider?.setAwaitingProfileSelection(false);
      }),
    );
  }

  /// Arm the grace timer that releases the native AV pipeline if the app
  /// stays backgrounded (Android TV and Tizen). Returns whether it was armed.
  bool _armTvBackgroundPlayerSuspendTimer() {
    if (_shuttingDown) return false;
    final isTizen = PlatformDetector.isTizen();
    if (!shouldSuspendPlayerForTvBackground(
      isAndroid: Platform.isAndroid,
      isTizen: isTizen,
      isTv: PlatformDetector.isTV(),
      isLive: widget.isLive,
      alreadySuspended: _tvSuspend.suspended,
    )) {
      return false;
    }
    _tvSuspend.armGrace(
      () => _enqueueLifecycleTransition('tv_background_suspend', _suspendPlayerForTvBackground),
      grace: isTizen ? TvBackgroundSuspendState.tizenPlayerSuspendGrace : TvBackgroundSuspendState.playerSuspendGrace,
    );
    return true;
  }

  void _cancelTvBackgroundPlayerSuspendTimer() {
    _tvSuspend.cancelGrace();
  }

  /// Grace expired while still backgrounded: release the native AV pipeline
  /// (MediaCodec decoders + AudioTrack, tunneled passthrough included) so a
  /// parked Plezy can't starve other apps on shared-hardware TV SoCs, and end
  /// the backend playback session. Fire OS standby never freezes the process,
  /// so paused heartbeats would pin the session in the server dashboard for
  /// as long as the device sits dark (#1911) — and they buy nothing here: the
  /// restore path performs a fresh playback decision and rebuilds progress
  /// reporting anyway. stop() retains Dart-side position/duration/track state
  /// on both Android backends; position and track selections are latched here
  /// because the reload on restore reads them after the native state is gone.
  Future<void> _suspendPlayerForTvBackground() async {
    final currentPlayer = player;
    if (!mounted || _shuttingDown || currentPlayer == null || !_isPlayerInitialized) return;
    // A live stream's tuned session is also its time-shift buffer. Stopping
    // it would force a re-tune at the live edge and discard pause state.
    if (widget.isLive) return;
    if (_tvSuspend.suspended || _shouldSkipForPip) return;
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState == AppLifecycleState.resumed || lifecycleState == AppLifecycleState.inactive) return;
    if (_transitionGate.transition != PlaybackTransition.idle || !_firstFrame.uiReady.value) {
      // A reload/zap/startup flow owns the player right now; stopping under
      // it would corrupt its open sequence. Retry after another grace. On
      // Tizen a latched failure already stopped it, and the resume rebuilds.
      if (!(PlatformDetector.isTizen() && _hasFatalPlaybackError)) _armTvBackgroundPlayerSuspendTimer();
      return;
    }

    final suspendPosition = currentPlayer.state.position;
    final suspendDuration = currentPlayer.state.duration;
    _tvSuspend.latch(
      position: suspendPosition,
      audioTrack: currentPlayer.state.track.audio,
      subtitleTrack: currentPlayer.state.track.subtitle,
      secondarySubtitleTrack: currentPlayer.state.track.secondarySubtitle,
    );
    _tvSuspendedMetadata = _currentMetadata;
    // A Play Next countdown only holds while the app counts as backgrounded;
    // returning before the restore runs would let it advance over a released
    // player. The restore puts it back once the item has reopened.
    _episode.autoPlayTimer?.cancel();
    // Stop the heartbeat timer first: its paused tick also pings any Plex
    // transcode session, which would keep that alive past the stop report.
    // Start the stopped report before releasing the native stream — the same
    // ordering as the live background path and the reload flow, because
    // stop() resets player state the report would otherwise read. The
    // one-shot latch coalesces this stop with the one the restore reload
    // sends before re-resolving the source.
    _progressTracker?.stopTracking();
    final stoppedReport = _sendStoppedProgressOnce(positionOverride: suspendPosition);
    try {
      await currentPlayer.stop();
      _recordLifecycleState('hidden', action: 'tv_background_suspend');
    } catch (e) {
      _tvSuspend.clear();
      _tvSuspendedMetadata = null;
      if (_episode.showPlayNextDialog && _episode.autoPlayCountdown.value > 0) _startAutoPlayTimer();
      // The player still holds its native state, so re-arm reporting: the
      // next paused heartbeat re-opens a server session at the same position
      // and the pause stays resumable in place.
      await stoppedReport;
      if (_shuttingDown) return;
      _progressTracker?.resumeAfterStoppedReport();
      _progressTracker?.startTracking();
      appLogger.w('TV background suspend failed; player left paused', error: e);
      return;
    }
    // stop() releases the pipeline but leaves the display mode; a parked TV
    // must hand the panel back to the launcher's mode, as dispose does. The
    // restore reload re-runs the frame-rate startup plan for the next open.
    if (mounted && !_shuttingDown && player == currentPlayer && !currentPlayer.disposed) {
      try {
        await currentPlayer.clearVideoFrameRate();
      } catch (e) {
        appLogger.w('TV background suspend: failed to clear the display mode', error: e);
      }
    }
    await stoppedReport;
    if (!(_progressTracker?.stoppedReportDelivered ?? true)) {
      unawaited(_redeliverTvBackgroundStopReport(position: suspendPosition, duration: suspendDuration));
    }
  }

  /// Bounded redelivery of the suspend-time stopped report. Standby entry can
  /// drop Wi-Fi into power-save and stall exactly that connect, and mutations
  /// deliberately never fail over ([FailoverHttpClient]) — a lost terminal
  /// report would leave the server session pinned, the very state the suspend
  /// exists to clear (#1911). Runs detached from the lifecycle transition
  /// queue so a wake-up is never blocked behind a backoff sleep; each attempt
  /// re-checks that the suspend is still standing, because the restore path
  /// drops the suspended latch before it rebuilds a live session that a late
  /// retry must not report stopped.
  Future<void> _redeliverTvBackgroundStopReport({required Duration position, required Duration duration}) async {
    for (var attempt = 0; attempt < TvBackgroundSuspendState.stopReportMaxRetries; attempt++) {
      await Future<void>.delayed(TvBackgroundSuspendState.stopReportRetryDelay);
      final tracker = _progressTracker;
      if (!mounted || _shuttingDown || tracker == null || !_tvSuspend.suspended) return;
      if (tracker.stoppedReportDelivered) return;
      await tracker.sendProgress('stopped', positionOverride: position, durationOverride: duration);
    }
  }

  /// The TV slept under the app without pausing it, so no resume follows:
  /// the clocks drifting apart is all that says it happened.
  Future<void> _handleWakeWithoutLifecycle(int resumesAtWake) async {
    // A TV that does report its standby resumes the app, and that resume
    // rebuilds: it either came since the gap was seen or is still to come.
    if (_shuttingDown || resumesAtWake != _resumes || _appBackgrounded) return;
    if (!shouldRebuildPlayerOnResume(
      suspended: _tvSuspend.suspended,
      isTizen: true,
      isLive: widget.isLive,
      openSettled: _firstFrame.uiReady.value || _hasFatalPlaybackError,
    )) {
      return;
    }
    await _rebuildTizenPlayer();
  }

  /// Replace the Tizen player after the app, or the whole TV, was away. A
  /// player held across standby wakes without a picture or with a dead
  /// connection, so the platform's advice is a new one.
  Future<void> _rebuildTizenPlayer() async {
    appLogger.i('Tizen: rebuilding the player${_hasFatalPlaybackError ? ' after a failure' : ''}');
    _reconnect.reset();
    if (_hasFatalPlaybackError) {
      // A failure stands, so the player holds neither playhead nor tracks
      // to rebuild from. What a reopen may recover reopens as Retry would;
      // anything else keeps its failure view.
      _tvSuspend.clear();
      if (_canReconnect) _runReconnect();
      return;
    }
    await _restorePlayerAfterTvBackgroundSuspend(startPaused: !_playbackIntentShouldPlay);
  }

  /// Rebuild the playback session after a TV background suspend released the
  /// native pipeline and reported the backend session stopped. VOD reloads in
  /// place through the regular reload flow — a fresh playback decision, since
  /// the old session is closed and its stream URL may have expired
  /// server-side — and comes back paused unless [startPaused] is false; the caller's
  /// [MediaControlsScreenController.restoreAfterResume] then resumes it (with
  /// rewind-on-resume) exactly like a plain background pause. Live sessions
  /// never enter this flow because their tuned session and capture-buffer
  /// position must remain intact across backgrounding.
  Future<void> _restorePlayerAfterTvBackgroundSuspend({bool startPaused = true}) async {
    // A Tizen rebuild can run with no suspend behind it: standby froze the
    // process before its grace ran, or the TV slept without telling the app.
    // That player was never released, so it still holds the current item.
    final released = _tvSuspend.suspended;
    final restore = _tvSuspend.consumeForRestore();
    final suspendedMetadata = _tvSuspendedMetadata;
    _tvSuspendedMetadata = null;

    final currentPlayer = player;
    if (!mounted || _shuttingDown || currentPlayer == null || !_isPlayerInitialized) return;
    if (released && (suspendedMetadata == null || suspendedMetadata.globalKey != _currentMetadata.globalKey)) {
      // The viewer moved to another item while the suspend was settling; that
      // item's own open already replaced the released stream.
      _recordLifecycleState('resumed', action: 'tv_background_suspend_restore_skipped_item_changed');
      return;
    }

    // The countdown holds while backgrounded, so a suspend can land with the
    // Play Next prompt up. The reload below clears the prompt; without it the
    // finished episode parks at its last frame with nothing to advance it.
    final playNextCountdown = _episode.showPlayNextDialog ? _episode.autoPlayCountdown.value : null;

    _recordLifecycleState('resumed', action: 'tv_background_suspend_reload');
    final outcome = await _reloadMediaInPlace(
      metadata: _currentMetadata,
      // A rebuild whose suspend never ran has no snapshot; the player keeps
      // its position and tracks across a stop.
      resumePosition: restore.position ?? currentPlayer.state.position,
      preserveCurrentTrackSelection: true,
      preservedAudioTrack: restore.audioTrack,
      preservedSubtitleTrack: SubtitlePreference.trackOrNull(restore.subtitleTrack),
      preservedSecondarySubtitleTrack: SubtitlePreference.trackOrNull(restore.secondarySubtitleTrack),
      startPaused: startPaused,
      // A failure raises the failure view below instead: a snackbar would sit
      // over a player whose pipeline the suspend already released. On Tizen a
      // failed restore is retried before it is announced.
      showErrorUi: false,
      reason: 'TV background suspend restore',
    );
    if (outcome == MediaReloadOutcome.opened) {
      if (playNextCountdown != null) await _restorePlayNextPrompt(countdown: playNextCountdown);
    } else if (outcome == MediaReloadOutcome.rejected) {
      appLogger.w('TV background suspend restore: in-place reload rejected');
    } else if (outcome == MediaReloadOutcome.failed) {
      appLogger.w('TV background suspend restore: in-place reload failed');
      // Nothing was opened, so no player error follows: the server was not
      // reachable yet. Without this the screen is left on a released player.
      if (PlatformDetector.isTizen()) {
        _reconnectAfterUnopenedReload(outcome);
      } else if (mounted && _playbackFailureMessage == null) {
        // The rollback kept the suspended session, which stop() left with
        // nothing to play; Retry re-runs the open from the playhead.
        _presentPlaybackFailure(t.messages.playbackFailed);
      }
    }
  }
}
