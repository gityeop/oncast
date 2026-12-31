# Oncast

A free, open source launcher for Mac.

Open apps, find files, search your clipboard, and run Raycast extensions from one search bar. Add
widgets above the results to see your calendar, weather, music, and more.

**[Download for Mac](https://byyeop.com/oncast)** · [Website](https://byyeop.com) ·
[Release notes](https://github.com/gityeop/tinycast/releases)

Requires macOS 26 or later and a Mac with Apple silicon.

## Features

- App launcher with shortcuts, aliases, and favorites
- 15 built-in widgets in up to two rows
- Clipboard history for text, images, and files
- File search with previews
- Raycast extensions
- Window management, snippets, quicklinks, notes, and a calculator
- Optional AI chat with Apple Intelligence, your own API key, or supported tools
- [Deeplinks](docs/features/deeplinks.md) for running commands from other apps

Many features are off until you turn them on in Settings.

## Install

1. [Download Oncast](https://byyeop.com/oncast). On a Mac, the download starts by itself.
2. Open the downloaded file and drag Oncast to Applications.
3. Open Oncast and choose a shortcut.

Oncast checks for new versions once a day. It installs one only when you choose **Update Now**.

## Move from Raycast

Oncast can import part of your setup from a Raycast 2.0 or later export. Open
**Settings → Backup → Import from Raycast**.

## Build from source

You need macOS 26 or later, full Xcode 26, and XcodeGen.

```sh
./script/build_and_run.sh
```

The script signs with the maintainer's certificate by default. See [FORK.md](FORK.md) to use your own
and to make release builds.

## Feedback

[Report a problem or suggest an idea](https://github.com/gityeop/tinycast/issues) ·
[Contribute](CONTRIBUTING.md) · [Support development](https://ko-fi.com/yeopmac)

## Credits and license

Oncast is based on [Tinycast](https://github.com/abue-ammar/tinycast) by Abue Ammar and is maintained
separately by Sang Yeop Lim. It is not affiliated with Raycast.

Oncast is licensed under [AGPL-3.0](LICENSE). Original copyright and third-party notices are kept in
[NOTICE.md](NOTICE.md). The source for each version is attached to its
[release](https://github.com/gityeop/tinycast/releases). See the [source guide](SOURCE_CODE.md).
