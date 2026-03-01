# AgentPilot

**LLM-powered macOS computer control.** AgentPilot lets AI agents see your screen, move the mouse, type text, press hotkeys, manage windows, run shell commands, and more — all through a native macOS app with a chat interface.

Built with **Swift** (native macOS UI + system executor) and **Python** (LLM agent orchestration). Supports **Anthropic Claude**, **OpenAI GPT-4o**, and **local models via Ollama**.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange)
![Python 3.11+](https://img.shields.io/badge/Python-3.11%2B-green)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow)

---

## Features

- **27 native macOS tools** — full computer control from application management to file system operations
- **Chat UI** — built-in SwiftUI chat interface with real-time SSE streaming
- **Multi-provider LLM** — Claude, GPT-4o, or any local Ollama model
- **ReAct agent loop** — observe → think → act → verify, with automatic retries
- **Safety first** — policy engine blocks dangerous commands, kill switch (Cmd+Shift+Escape), action logging
- **Long-term memory** — SQLite-backed task recipes so the agent learns from past actions
- **Zero cloud dependency** — runs fully local with Ollama (no API keys needed)

## Architecture

```
┌─────────────────────────────────┐
│   AgentPilot (Swift macOS App)  │
│  ┌───────────┐  ┌────────────┐  │
│  │  Chat UI  │  │  Settings  │  │
│  └─────┬─────┘  └────────────┘  │
│        │                        │
│  ┌─────▼─────────────────────┐  │
│  │   HTTP Server (:8420)     │  │
│  │   28 REST endpoints       │  │
│  └─────┬─────────────────────┘  │
│        │                        │
│  ┌─────▼─────────────────────┐  │
│  │   System Executors        │  │
│  │   CGEvent · AX API ·     │  │
│  │   Process · FileManager   │  │
│  └───────────────────────────┘  │
└─────────────────────────────────┘
          ▲
          │ HTTP
          ▼
┌─────────────────────────────────┐
│   Python Agent (:8421)          │
│  ┌───────────────────────────┐  │
│  │  LLM Provider             │  │
│  │  (Claude/GPT-4o/Ollama)   │  │
│  └─────┬─────────────────────┘  │
│        │                        │
│  ┌─────▼─────────────────────┐  │
│  │  ReAct Agent Loop         │  │
│  │  Tool Registry (27 tools) │  │
│  │  Policy Engine            │  │
│  │  Verification · Memory    │  │
│  └───────────────────────────┘  │
└─────────────────────────────────┘
```

## Tools (27)

| Category | Tools | Description |
|----------|-------|-------------|
| **Apps** | `open_app`, `focus_app`, `list_apps` | Launch, focus, and list running applications |
| **UI Inspection** | `get_active_window`, `list_ui_elements` | Read window info and accessibility tree |
| **Mouse** | `click`, `mouse_move`, `drag`, `scroll` | Click (left/right/double/triple), move, drag, scroll |
| **Keyboard** | `type_text`, `key_press`, `hotkey` | Type text, press named keys, keyboard shortcuts |
| **Clipboard** | `read_clipboard`, `set_clipboard` | Read/write system clipboard |
| **Windows** | `list_windows`, `manage_window` | List windows, move/resize/minimize/close/fullscreen |
| **Processes** | `list_processes`, `kill_process` | List and terminate running processes |
| **Shell** | `run_shell` | Execute shell commands with timeout and safety checks |
| **Files** | `file_read`, `file_write`, `file_list`, `file_info` | Read, write, list, and inspect files |
| **Screenshots** | `screenshot` | Capture full screen or specific window |
| **System** | `system_info` | OS version, memory, displays, uptime |
| **Menus** | `menu_click` | Click menu bar items by path (e.g., "File > New") |
| **Shortcuts** | `run_shortcut` | Execute macOS Shortcuts automations |

## Quick Start

### Prerequisites

- **macOS 14+** (Sonoma or later)
- **Xcode Command Line Tools** (`xcode-select --install`)
- **Python 3.11+** (`brew install python@3.11`)
- **Ollama** (optional, for local models) — `brew install ollama`

### One-command setup

```bash
git clone https://github.com/CyberSecurityUP/AgentPilot.git
cd AgentPilot
chmod +x setup.sh
./setup.sh
```

This will:
1. Check prerequisites (Swift, Python, Ollama)
2. Build the Swift macOS app
3. Create a Python virtual environment and install dependencies
4. Auto-detect your LLM provider (Anthropic → OpenAI → Ollama)
5. Launch both services
6. Display status

### Manual setup

```bash
# 1. Build Swift app
cd swift && swift build

# 2. Setup Python
cd python
python3.11 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev,all]"

# 3. Configure
cp .env.example .env
# Edit .env with your API keys

# 4. Launch Swift app
cd swift && swift run AgentPilot &

# 5. Launch Python agent
cd python && source .venv/bin/activate
python -m agentpilot --serve
```

### Grant Permissions

On first launch, macOS will ask for:
- **Accessibility** — required for mouse/keyboard control and UI inspection
- **Screen Recording** — required for screenshots

Grant both in **System Settings → Privacy & Security**.

## Usage

### Chat UI (recommended)

Open the **Chat** tab in the AgentPilot window and type a natural language command:

```
"Open Safari and navigate to github.com"
"Take a screenshot and describe what you see"
"Create a new folder on the Desktop called Projects"
"Open Terminal and run ls -la"
"Close all Finder windows"
```

### CLI mode

```bash
cd python && source .venv/bin/activate

# Single command
python -m agentpilot "Open Safari and go to apple.com"

# Start agent server
python -m agentpilot --serve
```

### API

```bash
# Send a task (SSE streaming)
curl -N http://127.0.0.1:8421/agent/run \
  -H "Content-Type: application/json" \
  -d '{"task": "Open Calculator"}'

# Execute a single tool
curl http://127.0.0.1:8421/tools/screenshot

# Health check
curl http://127.0.0.1:8421/health
```

## Configuration

Copy `.env.example` to `python/.env` and configure:

```bash
# Swift executor API (auto-configured by setup.sh)
SWIFT_API_URL=http://127.0.0.1:8420
SWIFT_API_TOKEN=  # Copy from AgentPilot app Settings tab

# LLM Provider — set at least one
ANTHROPIC_API_KEY=sk-ant-...
OPENAI_API_KEY=sk-...
OLLAMA_BASE_URL=http://localhost:11434

# Defaults
DEFAULT_PROVIDER=anthropic   # anthropic | openai | ollama
DEFAULT_MODEL=claude-sonnet-4-20250514
```

### LLM Providers

| Provider | Setup | Best for |
|----------|-------|----------|
| **Anthropic** | Set `ANTHROPIC_API_KEY` | Best tool-use accuracy |
| **OpenAI** | Set `OPENAI_API_KEY` | GPT-4o alternative |
| **Ollama** | `brew install ollama && ollama pull llama3:8b` | Fully local, no API keys |

## Service Management

```bash
./setup.sh              # Full setup + launch
./setup.sh --build      # Build only
./setup.sh --start      # Launch services
./setup.sh --stop       # Stop all services
./setup.sh --status     # Check status
```

**Kill switch:** Press **Cmd+Shift+Escape** at any time to immediately stop all agent actions.

## Safety

AgentPilot includes multiple safety layers:

- **Policy engine** — blocks dangerous shell commands (`sudo`, `rm -rf /`, `mkfs`, etc.)
- **Path restrictions** — file operations blocked on `/System`, `/Library`, `/usr`, `/bin`, `/sbin`
- **Text limits** — prevents typing excessively long strings
- **Kill switch** — Cmd+Shift+Escape emergency stop
- **Action logging** — all tool executions logged to SQLite with timestamps
- **Auth tokens** — API endpoints require bearer token authentication

## Project Structure

```
AgentPilot/
├── swift/                      # Swift macOS app
│   ├── Package.swift
│   └── AgentPilot/
│       ├── App/                # SwiftUI app, AppState, GlobalHotkey
│       ├── Server/             # HTTP server (28 endpoints)
│       ├── Executor/           # System executors
│       │   ├── InputExecutor        # Keyboard: type, key_press, hotkey
│       │   ├── AccessibilityExecutor # Mouse, UI tree, menus, drag
│       │   ├── WindowExecutor       # Window listing & management
│       │   ├── AppExecutor          # App launch, focus, listing
│       │   ├── ProcessExecutor      # Process listing & termination
│       │   ├── ShellExecutor        # Shell command execution
│       │   ├── FileExecutor         # File system operations
│       │   ├── ScreenshotExecutor   # Screen capture
│       │   ├── ClipboardExecutor    # Clipboard read/write
│       │   ├── ShortcutExecutor     # macOS Shortcuts bridge
│       │   └── SystemExecutor       # System information
│       ├── Views/              # ChatView, LogView, SettingsView
│       ├── Security/           # ActionLogger, PersistentLogStore, TokenManager
│       ├── Models/             # Data models
│       └── Permissions/        # Accessibility & Screen Recording
├── python/                     # Python agent
│   ├── pyproject.toml
│   ├── agentpilot/
│   │   ├── agent/              # ReAct loop, memory, policy, verification
│   │   ├── tools/              # Client, registry (27 tools), schemas
│   │   ├── providers/          # Anthropic, OpenAI, Ollama
│   │   ├── api/                # Starlette server with SSE
│   │   └── prompts/            # System prompt
│   └── tests/                  # 61 tests
├── setup.sh                    # One-command setup & service management
├── Makefile                    # Build targets
└── .env.example                # Configuration template
```

## Development

```bash
# Run tests
cd python && source .venv/bin/activate
python -m pytest tests/ -v

# Build Swift
cd swift && swift build

# Run with Makefile
make build          # Build both
make run-swift      # Launch Swift app
make run-agent      # Launch Python agent
make test           # Run Python tests
```

## Requirements

- macOS 14.0+ (Sonoma)
- Swift 5.9+ (included with Xcode 15+)
- Python 3.11+
- At least one LLM provider (Anthropic, OpenAI, or Ollama)

## License

MIT License. See [LICENSE](LICENSE) for details.

## Acknowledgments

- Built with [Swifter](https://github.com/httpswift/swifter) for the embedded HTTP server
- Uses the macOS Accessibility API and CGEvent for system control
- LLM orchestration via [Anthropic](https://docs.anthropic.com/), [OpenAI](https://platform.openai.com/), and [Ollama](https://ollama.ai/)
