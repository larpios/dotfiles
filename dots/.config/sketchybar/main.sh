#!/usr/bin/env bash
PATH="$HOME/.nix-profile/bin:/usr/local/bin:/bin:/usr/bin:$HOME/.cargo/bin:$PATH"

REPO_URL='https://github.com/larpios/sketchybar-config'
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/sketchybar"
BINARY_PATH="$HOME/.cargo/bin/sketchybarrc"
LOG_PATH="$DATA_DIR/sketchybar.log"
LAST_HEAD_HASH_FILE_PATH="$DATA_DIR/head_hash.txt"

LOG_WRITTEN=false

write_log() {
    if ! "$LOG_WRITTEN"; then
        echo "Date: $(date '+%Y-%m-%d %H:%M:%S')" >"$LOG_PATH"
        echo '' >>"$LOG_PATH"
        LOG_WRITTEN=true
    fi
    echo "$*" >>"$LOG_PATH"
}

debug() {
    write_log "[debug]" "$@"
}

warn() {
    write_log "[warn]" "$@"
}

error() {
    write_log "[error]" "$@"
}

has_update() (
    debug "Checking if sketchybar-config has updates..."

    if [ ! -f "$LAST_HEAD_HASH_FILE_PATH" ]; then
        git ls-remote $REPO_URL refs/heads/main | awk '{print $1}' > "$LAST_HEAD_HASH_FILE_PATH"
        debug "sketchybar-config has updates"
        return
    fi

    local head_hash
    local last_hash

    head_hash=$(git ls-remote $REPO_URL refs/heads/main | awk '{print $1}')
    last_hash=$(cat "$LAST_HEAD_HASH_FILE_PATH")

    echo "$head_hash" > "$LAST_HEAD_HASH_FILE_PATH"

    if [ "$head_hash" != "$last_hash" ]; then
        debug "sketchybar-config has updates"
        return
    else
        debug "sketchybar-config is up to date"
        return 1
    fi
)

main() {
    mkdir -p "$DATA_DIR"

    debug "Checking if cargo is installed..."
    if ! command -v cargo >/dev/null 2>&1; then
        warn "cargo is not installed"
        if ! command -v nu >/dev/null 2>&1; then
            error "nu is not installed"
            exit 1
        fi

        # Fallback to nu
        warn "Falling back to nu"
        nu main.nu
        exit
    fi
    debug "cargo is installed"


    debug "Checking if sketchybar-config has updates or is not installed..."
    if has_update || [ ! -f "$BINARY_PATH" ]; then
        debug "Installing sketchybar-config..."
        if ! cargo install --git "$REPO_URL"; then
            error "Failed to install sketchybar-config"
            exit 3
        fi
    fi

    "$BINARY_PATH"
}

main
