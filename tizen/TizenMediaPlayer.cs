// Adapted from George-Fam/plezy-tizen, native host commit 5235059d (GPL-3.0).
// Public Tizen 6.0 .NET APIs only. No DRM, P/Invoke, key grabs or window-manager stubs.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using ElmSharp;
using Tizen.Flutter.Embedding;
using Tizen.Multimedia;
using MediaPlayer = Tizen.Multimedia.Player;
using Rectangle = Tizen.Multimedia.Rectangle;

namespace Runner
{
    internal sealed class TizenMediaPlayer : IEventStreamHandler, IDisposable
    {
        private readonly SynchronizationContext main;
        private readonly MethodChannel methods = new MethodChannel("com.plezy/tizen_player");
        private readonly EventChannel events = new EventChannel("com.plezy/tizen_player/events");
        private readonly Window window = new Window("plezy-video");
        private readonly SmartEvent focusIn, focusOut;
        private readonly EcoreEvent<EcoreKeyEventArgs> strayKeys;
        private IEventSink sink;
        private MediaPlayer player;
        private CancellationTokenSource preparing;
        private IntPtr timer;
        private int owner, session, generation, videoWidth, videoHeight;
        private bool disposed, subtitles, suspended, cropped;
        private float rate = 1;
        private Rectangle bounds;
        private PlayerDisplayMode displayMode = PlayerDisplayMode.LetterBox;

        public TizenMediaPlayer()
        {
            main = SynchronizationContext.Current ?? throw new InvalidOperationException("Tizen UI context missing");
            var size = window.ScreenSize;
            window.Resize(size.Width, size.Height);
            window.FocusSkip(true);
            // Asked for before the first map, as ElmSharp says it must be, and still the TV's first
            // map took the remote from Flutter's window. Dart gives it back when told.
            focusIn = new SmartEvent(window, "focus,in");
            focusIn.On += (sender, args) => Emit("focused", new Dictionary<string, object> { ["value"] = true });
            focusOut = new SmartEvent(window, "focus,out");
            focusOut.On += (sender, args) => Emit("focused", new Dictionary<string, object> { ["value"] = false });
            // The embedder takes the keys sent to Flutter's window and stops them there, and it
            // registered first: a key that reaches this handler went to another window of the app.
            strayKeys = new EcoreEvent<EcoreKeyEventArgs>(EcoreEventType.KeyDown, EcoreKeyEventArgs.Create);
            strayKeys.On += (sender, args) => Emit("strayKey", new Dictionary<string, object> { ["key"] = args.KeyName ?? "" });
            bounds = new Rectangle(0, 0, size.Width, size.Height);
            methods.SetMethodCallHandler(Handle);
            events.SetStreamHandler(this);
        }

        private Task<object> Handle(MethodCall call)
        {
            var completion = new TaskCompletionSource<object>();
            main.Post(async _ =>
            {
                SynchronizationContext.SetSynchronizationContext(main);
                try { completion.SetResult(await Dispatch(call)); }
                // Never serialize native exception text: a decoder may include the authenticated URI.
                catch (Exception e) { completion.SetException(new InvalidOperationException("Tizen " + call.Method + " failed: " + e.GetType().Name)); }
            }, null);
            return completion.Task;
        }

        private async Task<object> Dispatch(MethodCall call)
        {
            if (disposed) throw new ObjectDisposedException(nameof(TizenMediaPlayer));
            var args = call.Arguments as IDictionary ?? new Hashtable();
            var requestedOwner = Convert.ToInt32(args["instanceId"]);
            if (call.Method == "open")
            {
                if (requestedOwner < owner) throw new OperationCanceledException();
                await Open(args); return null;
            }
            if (call.Method == "dispose")
            {
                if (owner == requestedOwner) Release();
                return null; // Explicit stale-owner disposal contract.
            }
            if (call.Method == "setVideoRect" && player == null)
            {
                SetRect(args); return null;
            }
            if (requestedOwner != owner || Convert.ToInt32(args["session"]) != session)
                throw new OperationCanceledException();
            switch (call.Method)
            {
                case "play": Play(); break;
                case "pause": Pause(); break;
                case "stop": Release(); break;
                case "seek":
                    var seekingPlayer = player;
                    var gen = generation;
                    await seekingPlayer.SetPlayPositionAsync(Convert.ToInt32(args["positionMs"]), false);
                    if (IsCurrent(gen, seekingPlayer)) Position();
                    break;
                case "selectAudioTrack":
                    var audio = Convert.ToInt32(args["index"]);
                    if (audio < 0) throw new NotSupportedException("Audio off is not supported");
                    player.AudioTrackInfo.Selected = audio;
                    Emit("audio", new Dictionary<string, object> { ["id"] = "audio:" + audio });
                    break;
                case "selectSubtitleTrack":
                    var subtitle = Convert.ToInt32(args["index"]);
                    subtitles = false;
                    if (subtitle >= 0) { player.SubtitleTrackInfo.Selected = subtitle; subtitles = true; }
                    // -1 means stop forwarding SubtitleUpdated, NOT an invalid native track index.
                    break;
                case "setVolume": player.Volume = (float)Math.Max(0, Math.Min(1, Convert.ToDouble(args["volume"]) / 100)); break;
                case "setRate":
                    rate = (float)Convert.ToDouble(args["rate"]);
                    if (player.State == PlayerState.Playing || player.State == PlayerState.Paused) player.SetPlaybackRate(rate);
                    break;
                case "setVideoRect": SetRect(args); ApplyRect(); break;
                case "setVisible":
                    if (Convert.ToBoolean(args["visible"])) ShowWindow();
                    else window.Hide();
                    break;
                case "setDisplayMode":
                    var mode = Convert.ToInt32(args["mode"]);
                    if (mode < 0 || mode > 2) throw new ArgumentOutOfRangeException("mode");
                    displayMode = new[] { PlayerDisplayMode.LetterBox, PlayerDisplayMode.CroppedFull, PlayerDisplayMode.FullScreen }[mode];
                    ApplyRect();
                    break;
                default: throw new MissingPluginException();
            }
            return null;
        }

        private async Task Open(IDictionary args)
        {
            // Keep the window mapped across a reopen: mapping restacks it, and the raise that
            // follows can land over the TV launcher when a standby went unreported.
            Release(hideWindow: false);
            owner = Convert.ToInt32(args["instanceId"]);
            session = Convert.ToInt32(args["session"]);
            var gen = generation;
            var uri = new Uri((string)args["url"], UriKind.Absolute);
            if (uri.Scheme != "https" && uri.Scheme != "http" && uri.Scheme != "file") throw new NotSupportedException();
            var opened = new MediaPlayer();
            player = opened;
            preparing = new CancellationTokenSource();
            var cancellation = preparing.Token;
            try
            {
                if (args["userAgent"] is string agent) opened.UserAgent = agent;
                // The Playback Buffer tiers: how much media the TV gathers before it plays on. Another
                // Samsung TV app (pley) measured that it waits so after a stall and after every seek
                // too, and that a file's player stood still for good once its buffering was touched.
                // ponytail: both times guessed; resize from a device trace.
                var tier = args["bufferTier"] as string;
                var hold = tier == "large" ? 10000 : tier == "extra_large" ? 20000 : 0;
                if (hold > 0 && uri.Scheme != "file")
                {
                    try { opened.BufferingTime = new PlayerBufferingTime(0, hold); }
                    // Not settable on this TV: it keeps its own and plays.
                    catch (Exception) { Emit("bufferingRefused"); }
                }
                opened.Volume = (float)Math.Max(0, Math.Min(1, Convert.ToDouble(args["volume"] ?? 100) / 100));
                rate = (float)Convert.ToDouble(args["rate"] ?? 1);
                displayMode = new[] { PlayerDisplayMode.LetterBox, PlayerDisplayMode.CroppedFull, PlayerDisplayMode.FullScreen }[Convert.ToInt32(args["displayMode"] ?? 0)];
                if (!(args["audioOnly"] is bool audioOnly && audioOnly))
                {
                    opened.Display = new Display(window);
                    // Every flutter-tizen video plugin sets this explicitly after the display:
                    // without it the overlay plane stays hidden and only audio reaches the TV.
                    opened.DisplaySettings.IsVisible = true;
                    ApplyRect();
                    if (!suspended) ShowWindow();
                }
                else window.Hide();
                opened.PlaybackCompleted += (s, e) => Post(gen, opened, () =>
                {
                    StopTimer();
                    Emit("completed");
                });
                opened.SubtitleUpdated += (s, e) => Post(gen, opened, () =>
                {
                    if (subtitles) Emit("subtitle", new Dictionary<string, object> { ["text"] = e.Text ?? "", ["durationMs"] = (int)e.Duration });
                });
                opened.ErrorOccurred += (s, e) => Post(gen, opened, () =>
                {
                    StopTimer();
                    Emit("error", new Dictionary<string, object> { ["code"] = e.Error.ToString() });
                    Release();
                });
                // A file keeps its path as written: Uri.ToString() escapes a lone '%' in a name.
                opened.SetSource(new MediaUriSource(uri.IsFile ? (string)args["url"] : uri.ToString()));
                await opened.PrepareAsync(cancellation);
                if (!IsCurrent(gen, opened)) return;
                // API 6 retains its cancellation callback after preparation.
                preparing.Dispose(); preparing = null;
                var start = Convert.ToInt32(args["startMs"] ?? 0);
                if (start > 0) await opened.SetPlayPositionAsync(start, false);
                if (!IsCurrent(gen, opened)) return;
                var tracks = new List<Dictionary<string, object>>();
                AddTracks(tracks, opened.AudioTrackInfo, "audio");
                var subtitleStart = tracks.Count;
                try { AddTracks(tracks, opened.SubtitleTrackInfo, "sub"); }
                catch (InvalidOperationException) when (opened.State == PlayerState.Ready)
                {
                    // Some TV streams prepare successfully but have unavailable subtitle metadata.
                    // Keep A/V playback; do not advertise a partial native subtitle list.
                    tracks.RemoveRange(subtitleStart, tracks.Count - subtitleStart);
                }
                int width = 0, height = 0;
                // Audio-only media legitimately has no video properties.
                try { var video = opened.StreamInfo.GetVideoProperties(); width = video.Size.Width; height = video.Size.Height; }
                catch (InvalidOperationException) { }
                videoWidth = width; videoHeight = height;
                ApplyRect();
                if (width > 0) tracks.Add(new Dictionary<string, object> { ["id"] = "video:0", ["type"] = "video", ["selected"] = true });
                Emit("ready", new Dictionary<string, object>
                {
                    ["durationMs"] = opened.StreamInfo.GetDuration(), ["width"] = width,
                    ["height"] = height, ["tracks"] = tracks
                });
                Position();
                if (args["play"] is bool play && play && !suspended) Play();
            }
            catch (OperationCanceledException) when (!IsCurrent(gen, opened)) { }
            catch
            {
                if (IsCurrent(gen, opened)) Release();
                throw;
            }
        }

        private static void AddTracks(List<Dictionary<string, object>> tracks, PlayerTrackInfo info, string type)
        {
            // GetCount is a public API since Tizen 3; don't probe until an exception.
            for (int i = 0, count = info.GetCount(); i < count; i++)
                tracks.Add(new Dictionary<string, object>
                {
                    ["id"] = (type == "audio" ? "audio:" : "sub:") + i,
                    ["type"] = type, ["lang"] = info.GetLanguageCode(i) ?? "und",
                    ["selected"] = type == "audio" && i == info.Selected
                });
        }

        private bool IsCurrent(int gen, MediaPlayer current) => !disposed && gen == generation && ReferenceEquals(player, current);
        private void Post(int gen, MediaPlayer current, Action action) => main.Post(_ => { if (IsCurrent(gen, current)) action(); }, null);
        private void Emit(string name, Dictionary<string, object> data = null)
        {
            data = data ?? new Dictionary<string, object>();
            data["event"] = name; data["instanceId"] = owner; data["session"] = session;
            sink?.Success(new Dictionary<string, object> { ["type"] = "event", ["name"] = "tizen", ["data"] = data });
        }
        private void Position()
        {
            // Dart runs on this thread too: a read that blocks it holds the remote as long.
            var started = Environment.TickCount;
            var position = player.GetPlayPosition();
            var took = Environment.TickCount - started;
            if (took >= 500) Emit("blocked", new Dictionary<string, object> { ["call"] = "position", ["ms"] = took });
            Emit("position", new Dictionary<string, object> { ["positionMs"] = position });
        }
        private void Play()
        {
            if (suspended) throw new InvalidOperationException("Application suspended");
            if (player.Display != null) ShowWindow();
            if (player.State != PlayerState.Playing) player.Start();
            if (rate != 1) player.SetPlaybackRate(rate);
            Emit("playing", new Dictionary<string, object> { ["value"] = true });
            StopTimer();
            var current = player; var gen = generation;
            timer = EcoreMainloop.AddTimer(0.25, () =>
            {
                if (!IsCurrent(gen, current)) { timer = IntPtr.Zero; return false; }
                try { Position(); return true; }
                catch (Exception e)
                {
                    Emit("error", new Dictionary<string, object> { ["code"] = e.GetType().Name });
                    timer = IntPtr.Zero; return false;
                }
            });
        }
        private void Pause()
        {
            if (player?.State == PlayerState.Playing) player.Pause();
            StopTimer();
            if (player != null)
            {
                if (player.State == PlayerState.Ready || player.State == PlayerState.Paused) Position();
                Emit("playing", new Dictionary<string, object> { ["value"] = false });
            }
        }
        public void Suspend() { if (!disposed) { suspended = true; Pause(); window.Hide(); } }
        public void Resume()
        {
            suspended = false; // Restore the paused picture, never autoplay.
            if (player?.Display != null) ShowWindow();
        }
        // Mapping stacks the video window above Flutter's and hides the controls. Dart activates
        // Flutter's window back over it: only the embedder's window channel can, and it answers
        // Dart, not C#. Window.Lower() is no substitute; it also sinks below the TV launcher.
        private void ShowWindow()
        {
            if (window.IsVisible) return;
            window.Show();
            // A map after a hide keeps the window's old place in the stack: an app opened since,
            // left running, stayed above it, and its screen lay over the picture.
            window.PullUp();
            Emit("shown");
        }
        private void SetRect(IDictionary args)
        {
            var left = Convert.ToInt32(args["left"]); var top = Convert.ToInt32(args["top"]);
            var width = Convert.ToInt32(args["right"]) - left; var height = Convert.ToInt32(args["bottom"]) - top;
            if (width <= 0 || height <= 0) throw new ArgumentOutOfRangeException("video bounds");
            bounds = new Rectangle(left, top, width, height);
        }
        private void ApplyRect()
        {
            if (player?.Display == null) return;
            int fit = displayMode == PlayerDisplayMode.LetterBox ? 0 : displayMode == PlayerDisplayMode.CroppedFull ? 1 : 2;
            var layout = VideoGeometry.Calculate(bounds.X, bounds.Y, bounds.Width, bounds.Height, videoWidth, videoHeight, fit);
            bool needsCrop = layout.SourceWidth < 1 || layout.SourceHeight < 1;
            if (cropped || needsCrop)
            {
                // Public overlay-source ROI (since API 5), not a private decoder option.
                player.SetVideoRoi(new ScaleRectangle(layout.SourceX, layout.SourceY, layout.SourceWidth, layout.SourceHeight));
                cropped = needsCrop;
            }
            player.DisplaySettings.SetRoi(new Rectangle(layout.X, layout.Y, layout.Width, layout.Height));
            // SetRoi only controls destination geometry in Roi mode.
            player.DisplaySettings.Mode = PlayerDisplayMode.Roi;
        }
        private void StopTimer() { if (timer != IntPtr.Zero) EcoreMainloop.RemoveTimer(timer); timer = IntPtr.Zero; }
        private void Release(bool hideWindow = true)
        {
            generation++;
            StopTimer();
            var pending = preparing; preparing = null;
            var old = player; player = null;
            try
            {
                // Native completion can precede Open's awaiting UI continuation.
                if (old != null && old.State == PlayerState.Preparing) pending?.Cancel();
            }
            finally
            {
                pending?.Dispose();
                // Dispose owns native unprepare and all player event registrations.
                try { old?.Dispose(); }
                finally
                {
                    subtitles = false; cropped = false;
                    videoWidth = 0; videoHeight = 0;
                    if (hideWindow) window.Hide();
                }
            }
        }
        public void OnListen(object arguments, IEventSink events) => sink = events;
        public void OnCancel(object arguments) => sink = null;
        public void Dispose()
        {
            if (disposed) return;
            Release(); disposed = true; sink = null;
            methods.SetMethodCallHandler(null); events.SetStreamHandler(null);
            focusIn.Dispose(); focusOut.Dispose(); strayKeys.Dispose();
            window.Unrealize();
        }
    }
}
