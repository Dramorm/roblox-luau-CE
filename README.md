# Roblox Luau CE (v0.1.0 Beta)

A value scanner for Roblox executors. It searches the Luau heap (tables, upvalues, and instances) to find where variables are stored and allows you to modify or freeze them.

## Execution

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Dramorm/roblox-luau-CE/refs/heads/main/main.lua"))()
```

## Features

- **Scan Modes:** Exact, Bigger than, Smaller than, Value between, Unknown initial value, Increased, Increased by, Decreased, Decreased by, Changed, Unchanged, Same.
- **Scopes:** Filter your search to Tables, Upvalues, Instances, or All.
- **Depth Levels:** Control recursion depth for tables. Level 1 is flat and fast. Level 2 checks nested tables. Level 3 goes deep.
- **Live Tracking:** Results update in real-time. Changed values flash red.
- **Context Menu:** Right-click any result to edit, freeze, copy the memory path, or dump the parent table.

## Usage

1. Select your Scan Type, Value Type, Scope, and Depth.
2. If you don't know the exact value, select **Unknown initial value** and hit **First Scan**.
3. Change the value in-game (e.g., lose health, gain coins).
4. Select **Increased value** or **Decreased value** from the Scan Type dropdown and hit **Next Scan**.
5. Repeat step 4 until you have a short list of addresses.
6. Use the right-click menu to freeze or edit the value.

### Hotkeys

- **F1:** Focus value input
- **F2:** First Scan
- **F3:** Next Scan
- **F4:** Freeze selected
- **F5:** Print selected value to console
- **End:** Unload UI

## License

Licensed under the Apache License, Version 2.0. See `LICENSE` for details.


yes this script was made by AI
if you have any issues then dm im or smth
otherwise dont expect regular updates
