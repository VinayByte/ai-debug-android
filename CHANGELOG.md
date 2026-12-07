# Changelog

All notable changes to this project will be documented in this file.

## [UNRELEASED]

### Changed
- Updated `README.md` with Windows Git Bash instructions, AI agent skill auto-detection details, update commands, and full uninstall steps.

## [v1.0.0] - 2026-12-07

Initial public release. Headless Android debugging CLI for AI agents via JDWP — supports breakpoints, exception traps, watchpoints, live inspection, variable mutation, expression evaluation, and thread stepping.

### Added
- `install.sh` now auto-detects installed AI coding agents (Claude Code, Codex, Antigravity, Gemini CLI, Cursor, Windsurf, OpenCode, GitHub Copilot, and `~/.agents`) and symlinks their skill directories to `~/.debug-android/skills/debug-android-cli`.

### Fixed
- Updated repository references in `install.sh`, `README.md`, `GitHubReleaseClient`, and skill docs from `VinayByte/debug-android` to `VinayByte/ai-debug-android`.
