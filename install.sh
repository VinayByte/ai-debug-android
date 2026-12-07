#!/usr/bin/env bash
# ==============================================================================
# Debug-Android CLI Installer
# ==============================================================================
# This script installs the 'debug-android' CLI utility onto the user's system.
#
# Intelligence / Mode Selection:
# ------------------------------
# 1. LOCAL BUILD MODE:
#    If the script is executed inside a cloned 'debug-android' repository (detected by
#    the presence of './gradlew' and 'cli/build.gradle.kts'), it will compile
#    the Fat JAR from local source using Gradle and construct the binary stub.
#
# 2. REMOTE DOWNLOAD MODE:
#    If executed outside a repo (e.g. via 'curl -fsSL .../install.sh | bash'),
#    it automatically detects the absence of local build files and downloads
#    the latest pre-built 'debug-android' binary directly from GitHub Releases.
#
# 3. EXPLICIT FLAGS:
#    Pass '--remote' or '-r' to force downloading the release binary.
#    Pass '--local' or '-l' to force compiling from local source.
# ==============================================================================

set -e

# Repository configuration
REPO_OWNER="VinayByte"
REPO_NAME="ai-debug-android"
BINARY_NAME="debug-android"
INSTALL_DIR="${HOME}/.local/bin"
RELEASE_URL="https://github.com/${REPO_OWNER}/${REPO_NAME}/releases/latest/download/${BINARY_NAME}"

SKILL_NAME="debug-android-cli"
MASTER_SKILL_DIR="${HOME}/.debug-android/skills/${SKILL_NAME}"
LINKED_AGENTS=""

# Parse explicit command-line flags
FORCE_MODE=""
for arg in "$@"; do
    case $arg in
        --remote|-r|--download)
            FORCE_MODE="remote"
            shift
            ;;
        --local|-l|--build)
            FORCE_MODE="local"
            shift
            ;;
    esac
done

# Determine installation mode intelligently
INSTALL_MODE=""

if [ "$FORCE_MODE" = "remote" ]; then
    INSTALL_MODE="remote"
elif [ "$FORCE_MODE" = "local" ]; then
    INSTALL_MODE="local"
else
    # Auto-detection: Check if running inside the Debug-Android source tree
    if [ -f "./gradlew" ] && [ -f "cli/build.gradle.kts" ] && [ -f "version.txt" ]; then
        echo "🔍 Local Debug-Android repository detected. Selecting LOCAL BUILD mode."
        INSTALL_MODE="local"
    else
        echo "🌐 No local repository found. Selecting REMOTE DOWNLOAD mode."
        INSTALL_MODE="remote"
    fi
fi

# ==============================================================================
# Execution Step 1: Obtain Binary (Build or Download)
# ==============================================================================

if [ "$INSTALL_MODE" = "remote" ]; then
    echo "⬇️  Downloading pre-built Debug-Android binary from GitHub Releases..."
    echo "    URL: $RELEASE_URL"

    # Download binary using curl or wget depending on environment availability
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "$BINARY_NAME" "$RELEASE_URL"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$BINARY_NAME" "$RELEASE_URL"
    else
        echo "❌ Error: Neither 'curl' nor 'wget' was found in your PATH."
        echo "   Please install one of them to proceed with the remote installation."
        exit 1
    fi

    chmod +x "$BINARY_NAME"
    echo "✅ Download complete."

else
    # Local build mode
    if [ ! -f "./gradlew" ]; then
        echo "❌ Error: Local build requested, but './gradlew' was not found in the current directory."
        echo "   Please run this script from the root of the Debug-Android project repository."
        exit 1
    fi

    VERSION=$(cat version.txt | xargs)
    echo "🔨 Building Debug-Android CLI v$VERSION from local source..."

    if ./gradlew :cli:jar --quiet --console=plain; then
        echo "✅ CLI build successful!"
    else
        echo "❌ Error: Gradle CLI build failed!"
        exit 1
    fi

    JAR_FILE="cli/build/libs/debug-android-$VERSION.jar"
    if [ ! -f "$JAR_FILE" ]; then
        echo "❌ Error: Compiled JAR file was not found at $JAR_FILE"
        exit 1
    fi

    echo "📦 Packaging standalone executable binary..."

    # Create the bash launcher stub that executes the Fat JAR with JDI module flags
    cat << 'EOF' > stub.sh
#!/usr/bin/env bash
USER_HOME="${HOME:-$(eval echo ~)}"
case "$(uname -s 2>/dev/null || echo "")" in
    MINGW*|MSYS*|CYGWIN*)
        if command -v cygpath >/dev/null 2>&1; then
            USER_HOME="$(cygpath -w "$USER_HOME")"
        fi
        ;;
esac
exec java --enable-native-access=ALL-UNNAMED -Duser.home="$USER_HOME" -jar "$0" "$@"
EOF

    # Concatenate launcher stub + Fat JAR into a single self-contained executable
    cat stub.sh "$JAR_FILE" > "$BINARY_NAME"
    chmod +x "$BINARY_NAME"
    rm stub.sh
fi

# ==============================================================================
# Execution Step 2: Install Binary into User Local Directory
# ==============================================================================

mkdir -p "$INSTALL_DIR"
echo "🚀 Installing '${BINARY_NAME}' into ${INSTALL_DIR}..."
mv "$BINARY_NAME" "${INSTALL_DIR}/${BINARY_NAME}"

# ==============================================================================
# Helper Functions: Platform Detection & AI Agent Skill Symlinking
# ==============================================================================

is_windows() {
    case "$(uname -s 2>/dev/null || echo "")" in
        MINGW*|MSYS*|CYGWIN*) return 0 ;;
        *) return 1 ;;
    esac
}

to_native_path() {
    local path="$1"
    if is_windows && command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$path"
    else
        printf '%s' "$path"
    fi
}

to_posix_path() {
    local path="$1"
    if is_windows && command -v cygpath >/dev/null 2>&1; then
        cygpath -u "$path"
    else
        printf '%s' "$path"
    fi
}

create_dir_link() {
    local target_dir="$1"
    local link_path="$2"

    if is_windows; then
        if MSYS="winsymlinks:nativestrict" ln -s "$target_dir" "$link_path" 2>/dev/null; then
            return 0
        fi
        local win_target win_link
        win_target="$(to_native_path "$target_dir")"
        win_link="$(to_native_path "$link_path")"
        cmd //c mklink /J "$win_link" "$win_target" >/dev/null 2>&1
    else
        ln -s "$target_dir" "$link_path"
    fi
}

remove_dir_link() {
    local link_path="$1"
    if is_windows; then
        rmdir "$link_path" 2>/dev/null || rm -f "$link_path" 2>/dev/null || true
    else
        rm -f "$link_path"
    fi
}

symlink_agent_skill() {
    local agent_name="$1"
    local agent_skills_dir="$2"
    local master_skill_dir="$3"
    local skill_name="$4"
    local target_link="${agent_skills_dir}/${skill_name}"

    mkdir -p "$agent_skills_dir"

    if [ -L "$target_link" ]; then
        local current_target
        current_target="$(readlink "$target_link" 2>/dev/null || true)"
        if [ -n "$current_target" ] && [ "$(to_posix_path "$current_target")" = "$(to_posix_path "$master_skill_dir")" ]; then
            echo "✅ ${agent_name} skill already linked: ${target_link}"
        else
            remove_dir_link "$target_link"
            if create_dir_link "$master_skill_dir" "$target_link"; then
                echo "✅ Updated ${agent_name} skill symlink: ${target_link} -> ${master_skill_dir}"
            else
                echo "⚠️  Failed to update ${agent_name} skill symlink at ${target_link}"
                return 1
            fi
        fi
    elif [ -e "$target_link" ]; then
        echo "⚠️  Skipped ${agent_name}: ${target_link} already exists and is not a symlink."
        return 1
    else
        if create_dir_link "$master_skill_dir" "$target_link"; then
            echo "✅ Linked ${agent_name} skill: ${target_link} -> ${master_skill_dir}"
        else
            echo "⚠️  Failed to link ${agent_name} skill at ${target_link}"
            return 1
        fi
    fi

    if [ -z "$LINKED_AGENTS" ]; then
        LINKED_AGENTS="$agent_name"
    else
        LINKED_AGENTS="${LINKED_AGENTS}, ${agent_name}"
    fi
    return 0
}

configure_agent_skills() {
    local master_skill_dir="$1"
    local skill_name="$2"

    if [ ! -f "${master_skill_dir}/SKILL.md" ]; then
        echo "⚠️  Master skill file not found at ${master_skill_dir}/SKILL.md; skipping agent skill symlinks."
        return 0
    fi

    local appdata_dir=""
    local localappdata_dir=""
    if is_windows; then
        [ -n "${APPDATA:-}" ] && appdata_dir="$(to_posix_path "$APPDATA" 2>/dev/null || true)"
        [ -n "${LOCALAPPDATA:-}" ] && localappdata_dir="$(to_posix_path "$LOCALAPPDATA" 2>/dev/null || true)"
    fi

    local detected_count=0

    # Claude Code (macOS, Windows, Linux)
    if [ -d "${HOME}/.claude" ] || [ -f "${HOME}/.claude.json" ] \
        || command -v claude >/dev/null 2>&1 \
        || [ -x "${HOME}/.local/bin/claude" ] || [ -x "${HOME}/.local/bin/claude.exe" ]; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Claude Code" "${HOME}/.claude/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # OpenAI Codex (macOS, Windows, Linux)
    if [ -d "${HOME}/.codex" ] || command -v codex >/dev/null 2>&1 \
        || [ -d "/Applications/Codex.app" ] || [ -d "${HOME}/Applications/Codex.app" ] \
        || [ -d "${HOME}/Library/Application Support/Codex" ] \
        || { [ -n "$appdata_dir" ] && [ -d "${appdata_dir}/Codex" ]; } \
        || { [ -n "$localappdata_dir" ] && [ -d "${localappdata_dir}/Programs/Codex" ]; }; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Codex" "${HOME}/.codex/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # Antigravity (macOS, Windows, Linux: ~/.gemini/config/skills + legacy ~/.gemini/antigravity/skills)
    if [ -d "${HOME}/.gemini/config" ] || [ -d "${HOME}/.gemini/antigravity" ] \
        || command -v agy >/dev/null 2>&1 \
        || [ -d "/Applications/Antigravity.app" ] || [ -d "${HOME}/Applications/Antigravity.app" ] \
        || [ -d "${HOME}/Library/Application Support/Antigravity" ] \
        || { [ -n "$appdata_dir" ] && [ -d "${appdata_dir}/Antigravity" ]; } \
        || { [ -n "$localappdata_dir" ] && [ -d "${localappdata_dir}/Programs/Antigravity" ]; }; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Antigravity" "${HOME}/.gemini/config/skills" "$master_skill_dir" "$skill_name" || true
    fi
    if [ -d "${HOME}/.gemini/antigravity/skills" ]; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Antigravity (legacy)" "${HOME}/.gemini/antigravity/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # Gemini CLI (avoid false positive from ~/.gemini created by Antigravity alone)
    if [ -f "${HOME}/.gemini/settings.json" ] || [ -d "${HOME}/.gemini/skills" ] \
        || command -v gemini >/dev/null 2>&1; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Gemini CLI" "${HOME}/.gemini/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # Cursor (macOS, Windows, Linux)
    if [ -d "${HOME}/.cursor" ] || command -v cursor >/dev/null 2>&1 \
        || [ -d "/Applications/Cursor.app" ] || [ -d "${HOME}/Applications/Cursor.app" ] \
        || [ -d "${HOME}/Library/Application Support/Cursor" ] \
        || { [ -n "$appdata_dir" ] && [ -d "${appdata_dir}/Cursor" ]; } \
        || { [ -n "$localappdata_dir" ] && [ -d "${localappdata_dir}/Programs/cursor" ]; }; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Cursor" "${HOME}/.cursor/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # Windsurf (macOS, Windows, Linux)
    if [ -d "${HOME}/.codeium/windsurf" ] || command -v windsurf >/dev/null 2>&1 \
        || [ -d "/Applications/Windsurf.app" ] || [ -d "${HOME}/Applications/Windsurf.app" ] \
        || [ -d "${HOME}/Library/Application Support/Windsurf" ] \
        || { [ -n "$appdata_dir" ] && [ -d "${appdata_dir}/Windsurf" ]; } \
        || { [ -n "$localappdata_dir" ] && [ -d "${localappdata_dir}/Programs/Windsurf" ]; }; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Windsurf" "${HOME}/.codeium/windsurf/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # OpenCode (macOS, Windows, Linux)
    if [ -d "${HOME}/.config/opencode" ] || command -v opencode >/dev/null 2>&1 \
        || { [ -n "$appdata_dir" ] && [ -d "${appdata_dir}/opencode" ]; }; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "OpenCode" "${HOME}/.config/opencode/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # GitHub Copilot CLI (macOS, Windows, Linux)
    if [ -d "${HOME}/.copilot" ] || command -v copilot >/dev/null 2>&1; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "GitHub Copilot" "${HOME}/.copilot/skills" "$master_skill_dir" "$skill_name" || true
    fi

    # Shared cross-agent skills directory (~/.agents)
    if [ -d "${HOME}/.agents" ]; then
        detected_count=$((detected_count + 1))
        symlink_agent_skill "Shared Agents (~/.agents)" "${HOME}/.agents/skills" "$master_skill_dir" "$skill_name" || true
    fi

    if [ "$detected_count" -eq 0 ]; then
        echo "ℹ️  No installed AI coding agents detected (Claude Code, Codex, Antigravity, Gemini CLI, Cursor, Windsurf, OpenCode, GitHub Copilot)."
        echo "   Master skill is stored at: ${master_skill_dir}"
        echo "   To link manually later: ln -s \"${master_skill_dir}\" <agent-skills-dir>/${skill_name}"
    fi
}

# ==============================================================================
# Execution Step 3: Initialize State & AI Skills
# ==============================================================================

echo "🚀 Initializing Debug-Android state and extracting AI skills..."
if is_windows; then
    HOME="$(to_native_path "$HOME")" "${INSTALL_DIR}/${BINARY_NAME}" --help >/dev/null 2>&1 || true
else
    "${INSTALL_DIR}/${BINARY_NAME}" --help >/dev/null 2>&1 || true
fi

echo ""
echo "🔗 Auto-detecting installed AI agents and linking skills..."
configure_agent_skills "$MASTER_SKILL_DIR" "$SKILL_NAME"

# ==============================================================================
# Helper Functions: Shell Configuration Automation
# ==============================================================================

path_has_dir() {
    case ":$PATH:" in *":$1:"*) return 0 ;; *) return 1 ;; esac
}

configure_shell_path() {
    local install_dir="$1"

    if path_has_dir "$install_dir"; then
        echo "✅ '$install_dir' is already in your PATH."
        return 0
    fi

    local user_shell
    user_shell="$(basename "${SHELL:-}")"
    local config_file=""

    case "$user_shell" in
        bash) config_file="$HOME/.bashrc" ;;
        zsh)  config_file="$HOME/.zshrc" ;;
        fish) config_file="$HOME/.config/fish/config.fish" ;;
    esac

    if [ -z "$config_file" ]; then
        echo "⚠️  Could not automatically detect a supported shell profile (detected: '${user_shell:-unknown}')."
        echo "   Please add '$install_dir' to your PATH manually:"
        echo "   export PATH=\"$install_dir:\$PATH\""
        return 0
    fi

    mkdir -p "$(dirname "$config_file")"

    # Resolve symlinks so tmp+mv rewrites the stow/dotfiles target, not the link itself.
    if [ -e "$config_file" ] || [ -L "$config_file" ]; then
        local _cf="$config_file"
        local _depth=0
        while [ -L "$_cf" ] && [ "$_depth" -lt 40 ]; do
            local _link
            _link="$(readlink "$_cf")" || break
            case "$_link" in
                /*) _cf="$_link" ;;
                *)  _cf="$(cd "$(dirname "$_cf")" && pwd -P)/$_link" ;;
            esac
            _depth=$((_depth + 1))
        done
        if [ ! -L "$_cf" ]; then
            config_file="$(cd "$(dirname "$_cf")" && pwd -P)/$(basename "$_cf")"
        fi
        unset _cf _link _depth
    fi

    # Build the new installer block
    local new_block
    if [ "$user_shell" = "fish" ]; then
        new_block="# >>> debug-android installer >>>
fish_add_path $install_dir
# <<< debug-android installer <<<"
    else
        new_block="# >>> debug-android installer >>>
export PATH=\"$install_dir:\$PATH\"
# <<< debug-android installer <<<"
    fi

    if grep -qs "debug-android installer" "$config_file" 2>/dev/null; then
        # Replace existing block in-place
        local tmp="$config_file.tmp.$$"
        awk '
            /# >>> debug-android installer >>>/ { skip=1; next }
            /# <<< debug-android installer <<</ { skip=0; next }
            !skip { print }
        ' "$config_file" > "$tmp" && mv "$tmp" "$config_file"
    elif grep -qs "\.local/bin" "$config_file" 2>/dev/null; then
        echo "✅ '$install_dir' is already configured in $config_file."
        return 0
    else
        [ -f "$config_file" ] && cp "$config_file" "$config_file.bak.$(date +%s)"

        # macOS bash: ensure bash_profile sources bashrc
        if [ "$user_shell" = "bash" ] && [ "$(uname -s)" = "Darwin" ]; then
            if [ -f "$HOME/.bash_profile" ] && ! grep -qs "source ~/.bashrc" "$HOME/.bash_profile"; then
                printf '\n[[ -r ~/.bashrc ]] && source ~/.bashrc\n' >> "$HOME/.bash_profile"
            fi
        fi
    fi

    printf '\n%s\n' "$new_block" >> "$config_file"
    echo "✅ Automatically added '$install_dir' to PATH in $config_file"
    echo "   (Restart your shell or run 'source $config_file' to apply changes in this window)"
}

# ==============================================================================
# Execution Step 4: Configure Shell PATH & Verify Java Runtime Environment
# ==============================================================================

echo ""
echo "🔍 Checking Java runtime..."
if command -v java >/dev/null 2>&1 && java -version >/dev/null 2>&1; then
    JAVA_VERSION_STR=$(java -version 2>&1 | head -n 1)
    echo "✅ Java runtime detected: $JAVA_VERSION_STR"
else
    echo "⚠️  Warning: Java runtime not found or unconfigured in PATH!"
    echo "   Debug-Android requires Java 11 or higher (JDK 11 / 17 / 21) to debug Android apps."
    echo "   Please install OpenJDK or set JAVA_HOME in your shell profile."
fi

echo ""
echo "⚙️  Configuring shell PATH..."
configure_shell_path "$INSTALL_DIR"

echo "=============================================================================="
echo "🎉 Debug-Android installed successfully!"
echo "   Binary Location: ${INSTALL_DIR}/${BINARY_NAME}"
echo "   AI Skills:       ${MASTER_SKILL_DIR}/SKILL.md"
if [ -n "$LINKED_AGENTS" ]; then
    echo "   Linked Agents:   ${LINKED_AGENTS}"
fi
if path_has_dir "$INSTALL_DIR"; then
    echo "   Test it:         debug-android --help"
else
    echo "   Test it:         debug-android --help (after restarting terminal or sourcing config)"
fi
echo "=============================================================================="
