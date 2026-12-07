# Debug-Android

[![License](https://img.shields.io/github/license/VinayByte/ai-debug-android?color=blue&style=flat-square)](https://github.com/VinayByte/ai-debug-android/blob/main/LICENSE)

A headless CLI that lets AI agents debug live Android apps via JDWP — set breakpoints, inspect variables, step through code, and catch exceptions, all through JSON output with no GUI required.

---

## Requirements

- Java JDK 11+ (`java` in your `PATH`)
- Android SDK with `adb` in your `PATH`
- **macOS / Linux**, or **Windows via Git Bash**

---

## Installation

**Quick install (pre-built binary):**

```bash
curl -fsSL https://raw.githubusercontent.com/VinayByte/ai-debug-android/main/install.sh | bash
```

**Build from source:**

```bash
git clone https://github.com/VinayByte/ai-debug-android.git
cd ai-debug-android
./install.sh
```

> **Windows users:** Run the commands above inside **Git Bash** (not PowerShell or Command Prompt). The installer automatically links AI skills using NTFS directory junctions without requiring Administrator privileges or Developer Mode.

After install, reload your shell and verify:

```bash
source ~/.zshrc  # or ~/.bashrc
debug-android --help
```

---

## AI Agent Skills

During installation, `debug-android` extracts its skill file to:

```text
~/.debug-android/skills/debug-android-cli/SKILL.md
```

`install.sh` automatically detects installed AI coding agents and links the skill into their global skill directories:

- **Claude Code** (`~/.claude/skills`)
- **Codex** (`~/.codex/skills`)
- **Antigravity** (`~/.gemini/config/skills`, plus `~/.gemini/antigravity/skills` if present)
- **Gemini CLI** (`~/.gemini/skills`)
- **Cursor** (`~/.cursor/skills`)
- **Windsurf** (`~/.codeium/windsurf/skills`)
- **OpenCode** (`~/.config/opencode/skills`)
- **GitHub Copilot** (`~/.copilot/skills`)
- **Shared Agents** (`~/.agents/skills`, if `~/.agents` exists)

If you install a new agent later, re-run `install.sh` or link it manually:

```bash
ln -s ~/.debug-android/skills/debug-android-cli <agent-skills-dir>/debug-android-cli
```

---

## Updating

```bash
debug-android update --check-only  # Check for a newer release
debug-android update               # Self-update binary and refresh skills
```

---

## Uninstall

```bash
debug-android stop
rm -f ~/.local/bin/debug-android
rm -rf ~/.debug-android
```

If you want to remove the auto-created agent links as well, remove `debug-android-cli` from any linked agent `skills/` directory (for example, `rm -f ~/.claude/skills/debug-android-cli`).

---

## License

[Apache 2.0](LICENSE)
