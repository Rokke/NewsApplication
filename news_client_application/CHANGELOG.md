# Changelog — news_client_application

Every fix or feature adds a line under `## Unreleased`, ending with its issue
number. `tool/release.dart` moves them under the released version.

## Unreleased

- Keep the screen following when replies arrive together (#8)
- Stop writing the socket secret to the log (#24)
- Keep the home screen on the new socket after saving Settings (#9)
- Queue socket writes so flushes never overlap (#12)
- Frame commands as `<length>:<json>` on both sides (#13)
- Build with Gradle 9.9, AGP 9.5, Kotlin 2.4 and the latest packages (#31)
- Draw article descriptions with a maintained HTML renderer, links open in the browser (#34)
- Use the material_ui package instead of Flutter's built-in Material library (#35)
