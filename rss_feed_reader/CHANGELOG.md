# Changelog — rss_feed_reader

Every fix or feature adds a line under `## Unreleased`, ending with its issue
number. `tool/release.dart` moves them under the released version.

## 4.2.0 (2026-12-27)

- Stop writing the socket secret to the log (#24)
- Reply to the phone after it marks the last tweet read, and with code -2 only when there are no tweets (#25)
- Show the monitoring state on the monitor button, and never run two monitor timers (#26)
- Draw article descriptions with flutter_widget_from_html_core instead of flutter_html, so the Windows build survives a pub upgrade (#36)
- Log the saved window size and position as numbers, not "Instance of 'Size'" (#29)
- Show the approximate build time in a tooltip on the version number (#32)
- news_common: drop the library name and import foundation instead of material, for the newer lints (#31)
- Use the material_ui package instead of Flutter's built-in Material library (#35)
- Upgrade all packages to their latest versions: Riverpod 3, Drift 2.36 with sqlite3 3, win32 6, window_manager 0.7 (#33)
- Handle the window through window_manager's native API instead of its deprecated 0.5 bridge (#37)
- Copy a story's link, or share it with Telegram, from two new buttons in the details pane (#38)
- Remove the outdated build scripts make.ps1 and update_db.cmd; the app itself is unchanged (#27)

## 4.1.0 (2026-11-19)

- Frame client commands as `<length>:<json>` on the server too (#13)
- Log the freeze and refresh the window on wake (#15)
- Select nothing after marking the last article as read (#19)
- Read feed_encode_test's fixture from `test/data/` instead of `D:\Temp` (#17)
- Recognise a feed item whose link changed by its guid instead of adding it again, and skip new items more than 180 days older than the feed's newest article (#18)
