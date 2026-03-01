"""Tool definitions exposed to the LLM.

Each entry follows the Anthropic tool-use schema so it can be passed directly
to ``messages.create(tools=TOOLS)``.
"""

from __future__ import annotations

TOOLS: list[dict] = [
    {
        "name": "open_app",
        "description": (
            "Opens a macOS application by name. Use this to launch "
            "applications like Safari, Chrome, Terminal, etc."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "app_name": {
                    "type": "string",
                    "description": (
                        "The name of the application to open "
                        "(e.g., 'Safari', 'Google Chrome', 'Terminal')"
                    ),
                }
            },
            "required": ["app_name"],
        },
    },
    {
        "name": "focus_app",
        "description": (
            "Brings a running macOS application to the foreground. "
            "Use this when an app is already open but you need to switch to it."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "app_name": {
                    "type": "string",
                    "description": (
                        "The name of the application to focus "
                        "(e.g., 'Safari', 'Finder', 'Terminal')"
                    ),
                }
            },
            "required": ["app_name"],
        },
    },
    {
        "name": "get_active_window",
        "description": (
            "Returns information about the currently active (frontmost) window, "
            "including the application name, window title, and process ID. "
            "Use this to check which application is currently in focus."
        ),
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": [],
        },
    },
    {
        "name": "list_ui_elements",
        "description": (
            "Lists the UI elements (buttons, text fields, labels, etc.) of the "
            "currently active application or a specified app. Returns a tree of "
            "elements with IDs that can be used with the click tool. Always call "
            "this before clicking to get fresh element IDs."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "app_name": {
                    "type": "string",
                    "description": (
                        "Optional app name. If not provided, uses the frontmost app."
                    ),
                }
            },
            "required": [],
        },
    },
    {
        "name": "click",
        "description": (
            "Clicks a UI element by its ID (from list_ui_elements) or at a "
            "specific screen position. Prefer using element_id when available "
            "as it's more reliable."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "element_id": {
                    "type": "string",
                    "description": (
                        "The element ID from list_ui_elements "
                        "(e.g., '1234/AXWindow[0]/AXButton[Back]')"
                    ),
                },
                "position": {
                    "type": "object",
                    "properties": {
                        "x": {"type": "number"},
                        "y": {"type": "number"},
                    },
                    "description": (
                        "Screen coordinates to click at. Use only if "
                        "element_id is not available."
                    ),
                },
                "click_type": {
                    "type": "string",
                    "enum": ["left", "right", "double", "triple"],
                    "description": (
                        "Type of click (default: left). Use 'right' for context menu, "
                        "'double' to open/select, 'triple' to select line."
                    ),
                },
            },
            "required": [],
        },
    },
    {
        "name": "type_text",
        "description": (
            "Types text using keyboard simulation. The text will be typed "
            "character by character into whatever field/app currently has focus. "
            "Make sure the right field is focused (by clicking it first) before typing."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string",
                    "description": "The text to type (max 500 characters)",
                },
                "delay_ms": {
                    "type": "integer",
                    "description": (
                        "Delay in milliseconds between keystrokes (default 50)"
                    ),
                },
            },
            "required": ["text"],
        },
    },
    {
        "name": "read_clipboard",
        "description": (
            "Reads the current contents of the macOS clipboard/pasteboard."
        ),
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": [],
        },
    },
    {
        "name": "set_clipboard",
        "description": (
            "Sets the macOS clipboard/pasteboard to the given text."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string",
                    "description": "Text to place on the clipboard",
                }
            },
            "required": ["text"],
        },
    },
    {
        "name": "run_shortcut",
        "description": (
            "Runs a macOS Shortcut by name. Optionally passes a text input "
            "to the shortcut and returns its output."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "name": {
                    "type": "string",
                    "description": "The name of the macOS Shortcut to run",
                },
                "input": {
                    "type": "string",
                    "description": "Optional text input to pass to the shortcut",
                },
            },
            "required": ["name"],
        },
    },
    {
        "name": "screenshot",
        "description": (
            "Captures a screenshot of the screen or a specific window. "
            "Returns base64-encoded PNG image data. Use this when you need "
            "to see what's on screen, especially for web content or visual "
            "elements that aren't accessible via the UI element tree."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "mode": {
                    "type": "string",
                    "enum": ["screen", "window"],
                    "description": "Capture the full screen or a specific window (default: screen)",
                },
                "pid": {
                    "type": "integer",
                    "description": "Process ID of the window to capture (required if mode is 'window')",
                },
            },
            "required": [],
        },
    },
    # ------------------------------------------------------------------
    # Phase 5 tools
    # ------------------------------------------------------------------
    {
        "name": "key_press",
        "description": (
            "Presses a single key, optionally with modifier keys held down. "
            "Valid key names include: return, tab, escape, delete, space, "
            "up, down, left, right, f1-f12, home, end, pageup, pagedown, "
            "and single characters (a-z, 0-9)."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "key": {
                    "type": "string",
                    "description": (
                        "The key to press (e.g., 'return', 'tab', 'escape', "
                        "'delete', 'a', 'space', 'f5')"
                    ),
                },
                "modifiers": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": (
                        "Optional modifier keys to hold (e.g., ['command'], "
                        "['command', 'shift'])"
                    ),
                },
            },
            "required": ["key"],
        },
    },
    {
        "name": "hotkey",
        "description": (
            "Presses a keyboard shortcut/hotkey combination. The combo is "
            "specified as modifier+key pairs joined by '+'. Examples: "
            "'command+c', 'command+v', 'command+shift+4', 'control+alt+delete'."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "combo": {
                    "type": "string",
                    "description": (
                        "The hotkey combination (e.g., 'command+c', "
                        "'command+shift+4', 'control+alt+delete')"
                    ),
                },
            },
            "required": ["combo"],
        },
    },
    {
        "name": "scroll",
        "description": (
            "Scrolls at the current mouse position or at a specified screen "
            "coordinate. Positive delta_y scrolls down, negative scrolls up. "
            "Positive delta_x scrolls right, negative scrolls left."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "delta_x": {
                    "type": "integer",
                    "description": "Horizontal scroll amount (default: 0)",
                },
                "delta_y": {
                    "type": "integer",
                    "description": "Vertical scroll amount (default: 0)",
                },
                "x": {
                    "type": "number",
                    "description": "Optional x coordinate to scroll at",
                },
                "y": {
                    "type": "number",
                    "description": "Optional y coordinate to scroll at",
                },
            },
            "required": [],
        },
    },
    {
        "name": "mouse_move",
        "description": (
            "Moves the mouse cursor to the specified screen coordinates "
            "without clicking."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "x": {
                    "type": "number",
                    "description": "The x coordinate to move to",
                },
                "y": {
                    "type": "number",
                    "description": "The y coordinate to move to",
                },
            },
            "required": ["x", "y"],
        },
    },
    {
        "name": "drag",
        "description": (
            "Drags from one screen coordinate to another. Useful for "
            "moving windows, selecting text, or drag-and-drop operations."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "from_x": {
                    "type": "number",
                    "description": "Starting x coordinate",
                },
                "from_y": {
                    "type": "number",
                    "description": "Starting y coordinate",
                },
                "to_x": {
                    "type": "number",
                    "description": "Ending x coordinate",
                },
                "to_y": {
                    "type": "number",
                    "description": "Ending y coordinate",
                },
                "duration": {
                    "type": "number",
                    "description": "Duration of the drag in seconds (default: 0.5)",
                },
            },
            "required": ["from_x", "from_y", "to_x", "to_y"],
        },
    },
    {
        "name": "list_windows",
        "description": (
            "Lists all visible windows, optionally filtered by application name. "
            "Returns window titles, positions, sizes, and process IDs."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "app_name": {
                    "type": "string",
                    "description": "Optional application name to filter windows by",
                },
            },
            "required": [],
        },
    },
    {
        "name": "manage_window",
        "description": (
            "Manages a window by process ID. Supports actions: move, resize, "
            "minimize, close, fullscreen, raise. For move/resize actions, "
            "provide x, y, width, height as needed."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "pid": {
                    "type": "integer",
                    "description": "Process ID of the window to manage",
                },
                "action": {
                    "type": "string",
                    "enum": ["move", "resize", "minimize", "close", "fullscreen", "raise"],
                    "description": "The action to perform on the window",
                },
                "x": {
                    "type": "number",
                    "description": "New x position (for move action)",
                },
                "y": {
                    "type": "number",
                    "description": "New y position (for move action)",
                },
                "width": {
                    "type": "number",
                    "description": "New width (for resize action)",
                },
                "height": {
                    "type": "number",
                    "description": "New height (for resize action)",
                },
            },
            "required": ["pid", "action"],
        },
    },
    {
        "name": "list_processes",
        "description": (
            "Lists running GUI applications with their process IDs, names, "
            "and whether they are currently active."
        ),
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": [],
        },
    },
    {
        "name": "kill_process",
        "description": (
            "Terminates a running process by its process ID. Use force=true "
            "for unresponsive applications."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "pid": {
                    "type": "integer",
                    "description": "Process ID of the application to terminate",
                },
                "force": {
                    "type": "boolean",
                    "description": "Force kill the process (default: false)",
                },
            },
            "required": ["pid"],
        },
    },
    {
        "name": "run_shell",
        "description": (
            "Runs a shell command and returns stdout, stderr, and exit code. "
            "Commands run in a non-interactive shell. Use for automation "
            "tasks, file operations, or running scripts."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "command": {
                    "type": "string",
                    "description": "The shell command to execute",
                },
                "timeout": {
                    "type": "number",
                    "description": "Timeout in seconds (default: 30)",
                },
            },
            "required": ["command"],
        },
    },
    {
        "name": "file_read",
        "description": (
            "Reads the contents of a file at the specified path. "
            "Returns the file content as text."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "path": {
                    "type": "string",
                    "description": "Absolute path to the file to read",
                },
            },
            "required": ["path"],
        },
    },
    {
        "name": "file_write",
        "description": (
            "Writes content to a file at the specified path. Can create "
            "new files or overwrite existing ones. Use append=true to "
            "add to the end of an existing file."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "path": {
                    "type": "string",
                    "description": "Absolute path to the file to write",
                },
                "content": {
                    "type": "string",
                    "description": "The content to write to the file",
                },
                "append": {
                    "type": "boolean",
                    "description": "Append to file instead of overwriting (default: false)",
                },
            },
            "required": ["path", "content"],
        },
    },
    {
        "name": "file_list",
        "description": (
            "Lists files and directories at the specified path. Returns "
            "names, sizes, types, and modification dates."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "path": {
                    "type": "string",
                    "description": "Absolute path to the directory to list",
                },
            },
            "required": ["path"],
        },
    },
    {
        "name": "file_info",
        "description": (
            "Returns detailed information about a file or directory, "
            "including size, permissions, creation date, and modification date."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "path": {
                    "type": "string",
                    "description": "Absolute path to the file or directory",
                },
            },
            "required": ["path"],
        },
    },
    {
        "name": "system_info",
        "description": (
            "Returns system information including macOS version, hostname, "
            "CPU, memory, disk usage, and display resolution."
        ),
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": [],
        },
    },
    {
        "name": "menu_click",
        "description": (
            "Clicks a menu item in the currently active application's menu bar. "
            "Specify the menu path using ' > ' as separator. "
            "Example: 'File > New', 'Edit > Paste', 'View > Show Sidebar'."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "path": {
                    "type": "string",
                    "description": (
                        "Menu path using ' > ' as separator "
                        "(e.g., 'File > New', 'Edit > Find > Find...')"
                    ),
                },
            },
            "required": ["path"],
        },
    },
    {
        "name": "list_apps",
        "description": (
            "Lists all installed applications on the system. Returns "
            "application names and bundle identifiers."
        ),
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": [],
        },
    },
]
