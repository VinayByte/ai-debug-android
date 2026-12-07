# Debug-Android

[![License](https://img.shields.io/github/license/VinayByte/debug-android?color=blue&style=flat-square)](https://github.com/VinayByte/debug-android/blob/main/LICENSE)

A headless CLI that lets AI agents debug live Android apps via JDWP — set breakpoints, inspect variables, step through code, and catch exceptions, all through JSON output with no GUI required.

---

## Requirements

- Java JDK 11+
- Android SDK with `adb` in your `PATH`

---

## Installation

**Quick install (pre-built binary):**

```bash
curl -fsSL https://raw.githubusercontent.com/VinayByte/debug-android/main/install.sh | bash
```

**Build from source:**

```bash
git clone https://github.com/VinayByte/debug-android.git
cd debug-android
./install.sh
```

After install, reload your shell:

```bash
source ~/.zshrc  # or ~/.bashrc
debug-android --help
```

---

## Uninstall

```bash
debug-android stop
rm ~/.local/bin/debug-android
```

---

## License

[Apache 2.0](LICENSE)
