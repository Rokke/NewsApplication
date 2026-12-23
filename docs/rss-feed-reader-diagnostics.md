# rss_feed_reader: logging and diagnostics

Code: `rss_feed_reader/lib/utils/log_file.dart`, `rss_feed_reader/lib/utils/ui_log.dart`, `rss_feed_reader/lib/utils/frame_watch.dart`, `rss_feed_reader/lib/utils/power_events.dart`, `rss_feed_reader/windows/runner/display_watch.cpp`, `rss_feed_reader/windows/runner/display_watch.h`, `rss_feed_reader/windows/runner/flutter_window.cpp`, `rss_feed_reader/test/utils/log_file_test.dart`

What the desktop app writes down so that a freeze or a fault can be read from
the log afterwards. All of it is started in `main()`
(`rss_feed_reader/lib/main.dart`). The app itself is in
[rss-feed-reader.md](rss-feed-reader.md).

## Log file
- `AppLog.start` (`lib/utils/log_file.dart`) sets `Logger.root.level` (`FINEST`
  in debug builds, `FINE` otherwise) and sends every record to `debugPrint`
  and, on Windows, to a `RotatingLogFile`.
- The file is `rss_feed_reader.log` in `logDirectory`
  (`ApplicationConfiguration`, default `D:\Temp\logs\rss_feed_reader`). At
  `maxBytes` it is rotated while the app runs: `rss_feed_reader.1.log` is the
  previous one, and `maxFiles` counts the current file too. Writes and
  rotations go through one queue.
- A line is `HH:mm:ss,mmm [logger] LEVEL message`, followed by `, ERR: <error>`
  and the stack trace on the next lines when the record has them.
- `_startLogger` in `main.dart` logs the app version and sends
  `FlutterError.onError` and `PlatformDispatcher.instance.onError` to the log.
- `AppLog.shutdown(reason)` logs the reason and closes the file. The exit
  buttons (`CustomAppBarWidget`, and `_exit` in `lib/screens/home.dart`) call
  it before `exit(0)`.
- Classes log through `Logger('<ClassName>')` from `package:logging`.
- The log holds no part of the socket secret: `SocketServerHandler` logs only
  its length, and of a handshake buffer its length and whether it starts with
  `CONNECTED:`. Only a buffer that is not a handshake (a probe) is previewed,
  in its drop line. A new log line near the secret keeps it that way; the test
  "no log record holds the secret" in `test/providers/server_provider_test.dart`
  checks it.

## User actions
`logUi(action)` (`lib/utils/ui_log.dart`) writes one INFO line per button, menu
or key action, with the time since the last frame. A new button calls it.

## Frame watch
`FrameWatch` (`lib/utils/frame_watch.dart`) records when the last frame was
presented. `noteChange(reason)` is called after a change that must reach the
screen (`FeedListHeader._select`, a new article, a wake event). `timeout`
later, when no frame has come since, it logs a warning and calls `forceFrame`.
Nothing is checked while the app is hidden or paused. `HomeScreen`
(`lib/screens/home.dart`) logs window and lifecycle events with
`sinceLastFrame()` and forces a frame on focus, restore and resume.

## Display and power events
`DisplayWatch` (`windows/runner/display_watch.cpp`) watches session
lock/unlock, display on/off/dimmed, suspend/resume and `WM_DISPLAYCHANGE`.
`FlutterWindow` (`flutter_window.cpp`) owns it and passes it every window
message; the source file is listed in `windows/runner/CMakeLists.txt`. It
talks to `PowerEvents` (`lib/utils/power_events.dart`) over the method channel
`rss_feed_reader/power`:

- runner → Dart: method `event` with one string
- Dart → runner: method `monitors`, answered with a text describing the
  monitors and the window; `windowHandle`, answered with the window's HWND for
  `AppWindow.bind` (see the gotchas in [rss-feed-reader.md](rss-feed-reader.md))

On a wake event (display on, display change, session unlock, resume) the
runner calls `Refresh`: `ForceRedraw()`, and a 1 px resize and back unless the
window is minimized or maximized. It does so at once and a second time after
`kRefreshDelayMs`. `PowerEvents` logs every event and, for the wake events
(`_wakeEvents`), forces a frame and arms the frame watch. `PowerEvents.start`
runs on Windows only.

## Reading a freeze in the log
- `last frame` comes from `addTimingsCallback`: the engine rasterized a frame.
  It does not prove the frame reached the screen. In the freeze after a
  display wake, taps log `last frame 3 ms ago` while the window still shows
  the old picture, so `FrameWatch` cannot see that kind of freeze.
- The sign is the user's behaviour: a run of `ui:` lines repeating the same
  few items (taps that seemed to do nothing), then a
  `checkWindowSize()-Saving window size` line, the user's resize, which
  brings the screen back. The window's focus and the forced frame it triggers
  do not.
- The wake on this machine always runs the same way: `display on`, then
  `display change 2560x1440 ... window-on-no-monitor` (the monitor the window
  is on drops out for about 2 s), then `display change 5120x1440` twice.
  `no frame for ~2000 ms after display change` follows nearly every wake,
  frozen or not, so that warning alone does not mean a freeze.
- The `Refresh` nudge (`ForceRedraw` and the 1 px resize) runs on every one of
  these events and has not prevented the freeze; recreating the engine's
  view is the idea in issue #16.
