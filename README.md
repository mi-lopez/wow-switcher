# WoW Switcher

Lightweight window switcher for **World of Warcraft multiboxing** on a single Windows PC. It replaces `Alt+Tab` with direct hotkeys to each game client, adds one-key window layouts, and can focus the client under your mouse.

It **only changes the active window**. It never sends keystrokes or input to the game (no key broadcasting), so it behaves exactly like clicking on a window yourself.

- Single PowerShell script with embedded C#. Nothing to install, no dependencies.
- Tray icon with pause, layout and exit options.
- Works with any number of clients (hotkeys preconfigured for 5).

## Hotkeys

| Hotkey | Action |
|---|---|
| `Alt + 1` … `Alt + 5` | Jump to client 1, 2, 3, 4 or 5 |
| `Alt + º` / `` Alt + ` `` (key left of `1`) | Cycle to the next client |
| `Alt + 0` | Toggle layout: **big main** (client 1 full width, 2/3 height; the rest in a row below) ↔ **tiled** (2x2 with 4 clients, 3x2 with 5) |
| `Alt + 9` | Maximize the active client; press again to restore its previous size and position |
| `Alt + 8` | Toggle **focus follows mouse**: the client under the cursor becomes active without clicking (on by default) |

- Clients are numbered by **launch order** (the first one opened is `1`). The order is recalculated on every keypress, so closing or reopening clients never breaks it.
- Window titles are renamed to `WoW 1`, `WoW 2`, … so you can tell them apart in the taskbar.
- While the switcher runs, Windows captures these hotkeys and the game does not receive them.

## Requirements

- Windows 10 or 11 with Windows PowerShell 5.1 (preinstalled).
- The game in **windowed** or windowed-fullscreen mode, needed for the `Alt+0` layouts.
- By default it looks for the `Wow` process. Change `$ProcessName` if your client is named differently (for example `WowClassic`).

## Installation

1. Download this repository (**Code → Download ZIP**) and extract it anywhere, for example `%USERPROFILE%\WoWSwitcher`.
2. Double-click `Iniciar WoW Switcher.vbs`. A notification appears and an icon shows up in the system tray.
3. *(Optional)* To start it with Windows, press `Win+R`, type `shell:startup` and create a shortcut to `Iniciar WoW Switcher.vbs` in that folder.

If Windows blocks the script, right-click `WoWSwitcher.ps1` → **Properties** → check **Unblock**.

## Tray menu

Right-click the tray icon. Menu labels are currently in Spanish:

| Menu item | What it does |
|---|---|
| **Activar ventana con el raton** | Focus follows mouse on/off (same as `Alt+8`) |
| **Main grande / mosaico** | Big main / tiled layout (same as `Alt+0`) |
| **Renumerar ventanas** | Resets the `WoW 1..N` window titles |
| **Pausar** | Temporarily disables the hotkeys, for example while typing in chat |
| **Salir** | Exits the program |

Only one instance can run at a time. Launching it again does nothing.

## Configuration

Edit the **CONFIGURACION** block at the top of `WoWSwitcher.ps1`, then restart the program (tray → Salir, then launch it again):

```powershell
$Modifier     = "Alt"                         # "Alt", "Control", "Shift" or combined: "Control,Alt"
$DirectKeys   = @("D1","D2","D3","D4","D5")   # System.Windows.Forms.Keys names (D1 = key 1, F9, NumPad1, ...)
$CycleKey     = "Oemtilde"                    # cycle key (º on Spanish layouts, ` on US layouts)
$LayoutKey    = "D0"                          # toggles big main / tiled
$MainHeight   = 2/3                           # share of screen height used by the main in "big main"
$MaximizeKey  = "D9"                          # maximize / restore the active client
$HoverKey     = "D8"                          # toggles focus follows mouse
$HoverOn      = $true                         # focus follows mouse enabled at startup
$HoverDelayMs = 50                            # ms the cursor must rest over another client before switching
$ProcessName  = "Wow"                         # game process name
```

Add more entries to `$DirectKeys` to support more clients. If a hotkey is already taken by another program, the startup notification tells you which one failed to register.

## Files

| File | Purpose |
|---|---|
| `WoWSwitcher.ps1` | The program: PowerShell 5.1 with embedded C# (`Add-Type`), `RegisterHotKey` and a `NotifyIcon` tray icon. |
| `Iniciar WoW Switcher.vbs` | Launcher that runs the script without a console window. |
| `CLAUDE.md` | Context for Claude Code when working in this folder (imports this README). |

## How it works

- **Bringing a window to front:** `AttachThreadInput` + `BringWindowToTop` + `SetForegroundWindow`. Minimized clients are restored with `ShowWindow(SW_RESTORE)`.
- **Client discovery:** `Process.GetProcessesByName($ProcessName)`, keeping processes with a main window, sorted by `StartTime`.
- **Layouts:** uses the primary screen's work area (excluding the taskbar) in physical pixels (`SetThreadDpiAwarenessContext`, per-monitor v2) and `SetWindowPos`. It compensates for the invisible Windows 10/11 border with `DwmGetWindowAttribute(DWMWA_EXTENDED_FRAME_BOUNDS)`.
- **Focus follows mouse:** a 15 ms timer checks the window under the cursor (`WindowFromPoint` + `GetAncestor`). It only switches when:
  - the active window is already a game client, so it never steals focus from other programs;
  - the cursor has rested on another client for `$HoverDelayMs`;
  - no mouse button is held down, so camera rotation and drags are not interrupted.
- **Compile check without running:** extract the C# block between `-TypeDefinition @"` and `"@` and pass it to `Add-Type`.

## Changelog

- **2026-12-22:** support for a 5th client (`Alt+5`, 3x2 tiled layout).
- **2026-12-17:** focus follows mouse (`Alt+8`), tuned to 50 ms / 15 ms.
- **2026-12-16:** `Alt+0` layouts (big main / tiled) and `Alt+9` maximize/restore.
- **2026-12-15:** first version: `Alt+1..4`, cycle key, start with Windows.

## License

[MIT](LICENSE)
