#!/usr/bin/env bash
#
# AgentPilot — Setup & Launch Script
#
# Usage:
#   ./setup.sh              # Full setup + launch both services
#   ./setup.sh --build      # Build only (no launch)
#   ./setup.sh --start      # Launch services (skip build)
#   ./setup.sh --stop       # Stop all running services
#   ./setup.sh --status     # Check status of all services
#
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
SWIFT_DIR="$ROOT_DIR/swift"
PYTHON_DIR="$ROOT_DIR/python"
VENV_DIR="$PYTHON_DIR/.venv"
ENV_FILE="$PYTHON_DIR/.env"
SWIFT_PORT=8420
AGENT_PORT=8421

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

log()   { echo -e "${BLUE}[AgentPilot]${NC} $1"; }
ok()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!]${NC} $1"; }
fail()  { echo -e "${RED}[✗]${NC} $1"; }

# ─────────────────────────────────────────────
# Prerequisites check
# ─────────────────────────────────────────────
check_prerequisites() {
    log "Checking prerequisites..."
    local missing=0

    # Swift
    if command -v swift &>/dev/null; then
        ok "Swift $(swift --version 2>&1 | head -1 | sed 's/.*version //' | cut -d' ' -f1)"
    else
        fail "Swift not found. Install Xcode or Xcode Command Line Tools."
        missing=1
    fi

    # Python 3.11+
    local py=""
    for candidate in python3.11 python3.12 python3.13 python3; do
        if command -v "$candidate" &>/dev/null; then
            local ver
            ver=$("$candidate" -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')")
            local major minor
            major=$(echo "$ver" | cut -d. -f1)
            minor=$(echo "$ver" | cut -d. -f2)
            if [ "$major" -ge 3 ] && [ "$minor" -ge 11 ]; then
                py="$candidate"
                break
            fi
        fi
    done

    if [ -n "$py" ]; then
        ok "Python $("$py" --version 2>&1 | cut -d' ' -f2) ($py)"
    else
        fail "Python 3.11+ not found. Install via: brew install python@3.11"
        missing=1
    fi
    PYTHON_BIN="$py"

    # Ollama (optional)
    if command -v ollama &>/dev/null; then
        ok "Ollama installed"
        if ollama ps &>/dev/null 2>&1; then
            local models
            models=$(ollama list 2>/dev/null | tail -n +2 | awk '{print $1}' | tr '\n' ', ' | sed 's/,$//')
            ok "Ollama running — models: ${models:-none}"
        else
            warn "Ollama installed but not running. Start with: ollama serve"
        fi
    else
        warn "Ollama not found (optional — needed for local LLM). Install: brew install ollama"
    fi

    if [ "$missing" -eq 1 ]; then
        fail "Missing prerequisites. Aborting."
        exit 1
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Build Swift app
# ─────────────────────────────────────────────
build_swift() {
    log "Building Swift app..."
    cd "$SWIFT_DIR"

    if swift build 2>&1; then
        ok "Swift build complete"
    else
        fail "Swift build failed"
        exit 1
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Setup Python venv & dependencies
# ─────────────────────────────────────────────
setup_python() {
    log "Setting up Python environment..."

    # Create venv if needed
    if [ ! -d "$VENV_DIR" ]; then
        log "Creating virtual environment..."
        "$PYTHON_BIN" -m venv "$VENV_DIR"
        ok "Virtual environment created at $VENV_DIR"
    else
        ok "Virtual environment already exists"
    fi

    # Install dependencies
    log "Installing Python dependencies..."
    source "$VENV_DIR/bin/activate"
    pip install --quiet -e "$PYTHON_DIR[dev,all]" 2>&1 | tail -1
    ok "Python dependencies installed"

    # Run tests
    log "Running tests..."
    if python -m pytest "$PYTHON_DIR/tests/" -q 2>&1; then
        ok "All tests passed"
    else
        warn "Some tests failed (non-blocking)"
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Configure .env
# ─────────────────────────────────────────────
configure_env() {
    log "Configuring environment..."

    # Detect provider
    local provider="ollama"
    local model="llama3:8b"

    if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
        provider="anthropic"
        model="claude-sonnet-4-20250514"
    elif [ -n "${OPENAI_API_KEY:-}" ]; then
        provider="openai"
        model="gpt-4o"
    elif command -v ollama &>/dev/null; then
        # Pick best available Ollama model
        local ollama_model
        ollama_model=$(ollama list 2>/dev/null | tail -n +2 | awk '{print $1}' | head -1)
        if [ -n "$ollama_model" ]; then
            model="$ollama_model"
        fi
    fi

    # Get token from Swift app (if running) or from defaults
    local token=""
    token=$(defaults read AgentPilot apiAuthToken 2>/dev/null || true)

    if [ -z "$token" ]; then
        warn "No auth token found. Start the Swift app first, then re-run setup."
        warn "Or manually copy the token from the Settings tab into $ENV_FILE"
        token="PASTE_TOKEN_HERE"
    else
        ok "Found auth token from Swift app"
    fi

    # Write .env (only if it doesn't exist or token was placeholder)
    if [ ! -f "$ENV_FILE" ] || grep -q "PASTE_TOKEN_HERE" "$ENV_FILE" 2>/dev/null; then
        cat > "$ENV_FILE" <<EOF
# AgentPilot Configuration (auto-generated by setup.sh)
SWIFT_API_URL=http://127.0.0.1:${SWIFT_PORT}
SWIFT_API_TOKEN=${token}

# LLM Provider
DEFAULT_PROVIDER=${provider}
DEFAULT_MODEL=${model}

# Provider API keys (set if using cloud providers)
ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:-}
OPENAI_API_KEY=${OPENAI_API_KEY:-}
OLLAMA_BASE_URL=http://localhost:11434
EOF
        ok "Created $ENV_FILE (provider: $provider, model: $model)"
    else
        ok ".env already configured"
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Start services
# ─────────────────────────────────────────────
start_services() {
    log "Starting services..."

    # Check if already running
    if curl -s "http://127.0.0.1:${SWIFT_PORT}/health" &>/dev/null; then
        ok "Swift app already running on port $SWIFT_PORT"
    else
        log "Launching Swift app..."
        cd "$SWIFT_DIR"
        swift run AgentPilot &>/dev/null &
        local swift_pid=$!
        echo "$swift_pid" > "$ROOT_DIR/.swift.pid"

        # Wait for server
        local retries=0
        while [ $retries -lt 15 ]; do
            if curl -s "http://127.0.0.1:${SWIFT_PORT}/health" &>/dev/null; then
                ok "Swift app running (PID: $swift_pid, port: $SWIFT_PORT)"
                break
            fi
            retries=$((retries + 1))
            sleep 1
        done

        if [ $retries -ge 15 ]; then
            fail "Swift app failed to start within 15 seconds"
        fi
    fi

    # Start Python agent server
    if curl -s "http://127.0.0.1:${AGENT_PORT}/health" &>/dev/null; then
        ok "Python agent already running on port $AGENT_PORT"
    else
        log "Launching Python agent server..."
        source "$VENV_DIR/bin/activate"
        cd "$PYTHON_DIR"
        python -m agentpilot --serve &>/dev/null &
        local py_pid=$!
        echo "$py_pid" > "$ROOT_DIR/.python.pid"

        # Wait for server
        local retries=0
        while [ $retries -lt 10 ]; do
            if curl -s "http://127.0.0.1:${AGENT_PORT}/health" &>/dev/null; then
                ok "Python agent running (PID: $py_pid, port: $AGENT_PORT)"
                break
            fi
            retries=$((retries + 1))
            sleep 1
        done

        if [ $retries -ge 10 ]; then
            fail "Python agent failed to start within 10 seconds"
        fi
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Stop services
# ─────────────────────────────────────────────
stop_services() {
    log "Stopping services..."

    if [ -f "$ROOT_DIR/.python.pid" ]; then
        local pid
        pid=$(cat "$ROOT_DIR/.python.pid")
        if kill "$pid" 2>/dev/null; then
            ok "Stopped Python agent (PID: $pid)"
        fi
        rm -f "$ROOT_DIR/.python.pid"
    fi

    if [ -f "$ROOT_DIR/.swift.pid" ]; then
        local pid
        pid=$(cat "$ROOT_DIR/.swift.pid")
        if kill "$pid" 2>/dev/null; then
            ok "Stopped Swift app (PID: $pid)"
        fi
        rm -f "$ROOT_DIR/.swift.pid"
    fi

    # Also kill by port as fallback
    lsof -ti ":${AGENT_PORT}" 2>/dev/null | xargs kill 2>/dev/null || true
    lsof -ti ":${SWIFT_PORT}" 2>/dev/null | xargs kill 2>/dev/null || true

    ok "All services stopped"
    echo ""
}

# ─────────────────────────────────────────────
# Status check
# ─────────────────────────────────────────────
check_status() {
    echo -e "\n${BOLD}AgentPilot Status${NC}\n"

    # Swift
    printf "  %-25s" "Swift App (:$SWIFT_PORT)"
    local swift_health
    if swift_health=$(curl -s "http://127.0.0.1:${SWIFT_PORT}/health" 2>/dev/null); then
        local version
        version=$(echo "$swift_health" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['version'])" 2>/dev/null || echo "?")
        echo -e "${GREEN}RUNNING${NC}  (v${version})"

        local accessibility screen_recording
        accessibility=$(echo "$swift_health" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['permissions']['accessibility'])" 2>/dev/null || echo "?")
        screen_recording=$(echo "$swift_health" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['permissions']['screenRecording'])" 2>/dev/null || echo "?")

        local acc_icon="${RED}x${NC}"
        local scr_icon="${RED}x${NC}"
        [ "$accessibility" = "True" ] && acc_icon="${GREEN}ok${NC}"
        [ "$screen_recording" = "True" ] && scr_icon="${GREEN}ok${NC}"

        echo -e "  ${BOLD}Permissions:${NC}           Accessibility: $acc_icon  Screen Recording: $scr_icon"
    else
        echo -e "${RED}STOPPED${NC}"
    fi

    # Python Agent
    printf "  %-25s" "Python Agent (:$AGENT_PORT)"
    local agent_health
    if agent_health=$(curl -s "http://127.0.0.1:${AGENT_PORT}/health" 2>/dev/null); then
        local provider model
        provider=$(echo "$agent_health" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['provider'])" 2>/dev/null || echo "?")
        model=$(echo "$agent_health" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['model'])" 2>/dev/null || echo "?")
        echo -e "${GREEN}RUNNING${NC}  ($provider / $model)"
    else
        echo -e "${RED}STOPPED${NC}"
    fi

    # Ollama
    printf "  %-25s" "Ollama (:11434)"
    if curl -s "http://localhost:11434/api/tags" &>/dev/null; then
        echo -e "${GREEN}RUNNING${NC}"
    else
        echo -e "${YELLOW}NOT RUNNING${NC}"
    fi

    echo ""
}

# ─────────────────────────────────────────────
# Print banner
# ─────────────────────────────────────────────
print_banner() {
    echo -e "${BOLD}"
    echo "  ╔═══════════════════════════════════════╗"
    echo "  ║          AgentPilot Setup            ║"
    echo "  ║   macOS Agent · LLM Computer Control ║"
    echo "  ╚═══════════════════════════════════════╝"
    echo -e "${NC}"
}

# ─────────────────────────────────────────────
# Print usage info after launch
# ─────────────────────────────────────────────
print_usage() {
    echo -e "${BOLD}Ready!${NC} The AgentPilot window should be visible on screen."
    echo ""
    echo -e "  Usage:"
    echo -e "    - Open the ${BOLD}Chat${NC} tab and send a message (e.g., \"Open Safari\")"
    echo -e "    - View tool executions in the ${BOLD}Logs${NC} tab"
    echo -e "    - Check permissions in the ${BOLD}Settings${NC} tab"
    echo ""
    echo -e "  CLI mode (alternative):"
    echo -e "    cd python && source .venv/bin/activate"
    echo -e "    python -m agentpilot \"Open Safari and go to apple.com\""
    echo ""
    echo -e "  Commands:"
    echo -e "    ./setup.sh --status   Check service status"
    echo -e "    ./setup.sh --stop     Stop all services"
    echo -e "    ./setup.sh --start    Restart services"
    echo ""
    echo -e "  Kill switch: ${BOLD}Cmd+Shift+Escape${NC} (emergency stop)"
    echo ""
}

# ─────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────
main() {
    print_banner

    case "${1:-}" in
        --stop)
            stop_services
            ;;
        --status)
            check_status
            ;;
        --start)
            configure_env
            start_services
            check_status
            ;;
        --build)
            check_prerequisites
            build_swift
            setup_python
            configure_env
            ok "Build complete. Run ./setup.sh --start to launch."
            ;;
        *)
            # Full setup
            check_prerequisites
            build_swift
            setup_python
            configure_env
            start_services
            check_status
            print_usage
            ;;
    esac
}

main "$@"
