# WoW Switcher - cambia entre clientes de WoW con atajos de teclado.
# Los clientes se numeran por orden de apertura (el primero que abriste es el 1)
# y el titulo de cada ventana pasa a ser "WoW 1", "WoW 2", ... para reconocerlas.

# ------------------------- CONFIGURACION -------------------------
$Modifier  = "Alt"               # Alt, Control, Shift o combinaciones: "Control,Alt"
$DirectKeys = @("D1","D2","D3","D4","D5")  #Alt+1 -> cliente 1, Alt+2 -> cliente 2, ...
$CycleKey  = "Oemtilde"          # Alt + tecla a la izquierda del 1 (º en teclado espanol): siguiente cliente
$LayoutKey = "D0"                # Alt+0: alterna "main grande" (main arriba, alts en fila abajo) <-> mosaico 2x2
$MainHeight = 2/3                # parte de la altura de la pantalla que ocupa el main
$MaximizeKey = "D9"              # Alt+9: maximiza el WoW activo / lo devuelve a su sitio
$HoverKey  = "D8"                # Alt+8: activa/desactiva "activar ventana con el raton" (sin clic)
$HoverOn   = $true               # encendido al arrancar
$HoverDelayMs = 50               # ms que el raton debe estar quieto sobre otra ventana de WoW antes de cambiar
$ProcessName = "Wow"
# ------------------------------------------------------------------

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class WowSwitcher : Form {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool SetWindowText(IntPtr h, string text);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint action, uint param, out RECT r, uint winIni);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }

    const int WM_HOTKEY = 0x0312;
    const uint MOD_NOREPEAT = 0x4000;
    const int CYCLE_ID = 100;
    const int LAYOUT_ID = 200;
    const int MAXIMIZE_ID = 300;

    string processName;
    double mainHeight;
    NotifyIcon tray;
    bool paused;
    List<int> registered = new List<int>();
    List<string> failed = new List<string>();

    // "Hover": el WoW que tiene el raton encima pasa a ser el activo, sin clic.
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
    const int HOVER_ID = 400;
    System.Windows.Forms.Timer hoverTimer;
    bool hoverOn;
    int hoverDelay;
    string hoverKeyText;
    MenuItem hoverItem;
    IntPtr hoverCandidate = IntPtr.Zero;
    DateTime hoverSince;
    List<IntPtr> hoverCache = new List<IntPtr>();
    DateTime hoverCacheAt = DateTime.MinValue;

    public void SetupHover(uint modifiers, int key, string keyText, bool on, int delayMs) {
        hoverDelay = delayMs;
        hoverKeyText = keyText;
        Register(HOVER_ID, modifiers, key, keyText);
        hoverItem = new MenuItem("Activar ventana con el raton (" + keyText + ")");
        hoverItem.Click += delegate { SetHover(!hoverOn, true); };
        tray.ContextMenu.MenuItems.Add(0, hoverItem);
        hoverTimer = new System.Windows.Forms.Timer();
        hoverTimer.Interval = 15;
        hoverTimer.Tick += delegate { HoverTick(); };
        hoverTimer.Start();
        SetHover(on, false);
    }

    void SetHover(bool on, bool announce) {
        hoverOn = on;
        hoverCandidate = IntPtr.Zero;
        if (hoverItem != null) hoverItem.Checked = on;
        if (announce) tray.ShowBalloonTip(1500, "WoW Switcher", "Activar con el raton: " + (on ? "SI" : "NO"), ToolTipIcon.Info);
    }

    // Solo cambia entre ventanas de WoW (si estas en otro programa no roba el foco), solo con el raton quieto
    // un instante sobre la otra ventana y nunca con un boton del raton pulsado (girar camara, arrastrar).
    void HoverTick() {
        if (!hoverOn || paused) return;
        if ((GetAsyncKeyState(0x01) & 0x8000) != 0 || (GetAsyncKeyState(0x02) & 0x8000) != 0 || (GetAsyncKeyState(0x04) & 0x8000) != 0) {
            hoverCandidate = IntPtr.Zero;
            return;
        }
        if ((DateTime.Now - hoverCacheAt).TotalSeconds > 2) { hoverCache = GetWindows(); hoverCacheAt = DateTime.Now; }
        IntPtr fg = GetForegroundWindow();
        if (!hoverCache.Contains(fg)) { hoverCandidate = IntPtr.Zero; return; }
        POINT p;
        if (!GetCursorPos(out p)) return;
        IntPtr h = GetAncestor(WindowFromPoint(p), 2); // GA_ROOT
        if (h == fg || !hoverCache.Contains(h)) { hoverCandidate = IntPtr.Zero; return; }
        if (h != hoverCandidate) { hoverCandidate = h; hoverSince = DateTime.Now; return; }
        if ((DateTime.Now - hoverSince).TotalMilliseconds >= hoverDelay) {
            Activate(h);
            hoverCandidate = IntPtr.Zero;
        }
    }

    public WowSwitcher(string processName, uint modifiers, int[] directKeys, int cycleKey, int layoutKey, int maximizeKey, double mainHeight, string modText, string[] keyNames, string cycleName, string layoutName, string maximizeName) {
        this.processName = processName;
        this.mainHeight = mainHeight;
        ShowInTaskbar = false;
        FormBorderStyle = FormBorderStyle.None;
        CreateHandle();

        for (int i = 0; i < directKeys.Length; i++) {
            Register(i + 1, modifiers, directKeys[i], modText + "+" + keyNames[i]);
        }
        Register(CYCLE_ID, modifiers, cycleKey, modText + "+" + cycleName);
        Register(LAYOUT_ID, modifiers, layoutKey, modText + "+" + layoutName);
        Register(MAXIMIZE_ID, modifiers, maximizeKey, modText + "+" + maximizeName);

        tray = new NotifyIcon();
        try { tray.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { tray.Icon = SystemIcons.Application; }
        tray.Text = "WoW Switcher";
        tray.Visible = true;
        ContextMenu menu = new ContextMenu();
        menu.MenuItems.Add("Main grande / mosaico (" + modText + "+" + layoutName + ")", delegate { ArrangeWindows(); });
        menu.MenuItems.Add("Renumerar ventanas", delegate { int n = GetWindows().Count; tray.ShowBalloonTip(2000, "WoW Switcher", n + " cliente(s) numerados", ToolTipIcon.Info); });
        MenuItem pause = new MenuItem("Pausar");
        pause.Click += delegate { paused = !paused; pause.Checked = paused; tray.Text = paused ? "WoW Switcher (pausado)" : "WoW Switcher"; };
        menu.MenuItems.Add(pause);
        menu.MenuItems.Add("Salir", delegate { Application.Exit(); });
        tray.ContextMenu = menu;

        string msg = "Atajos: " + modText + "+" + string.Join("/", keyNames) + " directo, " + modText + "+" + cycleName + " siguiente, " + modText + "+" + layoutName + " colocar, " + modText + "+" + maximizeName + " maximizar";
        if (failed.Count > 0) msg += "\nNo se pudieron registrar (los usa otro programa): " + string.Join(", ", failed.ToArray());
        tray.ShowBalloonTip(4000, "WoW Switcher activo", msg, failed.Count > 0 ? ToolTipIcon.Warning : ToolTipIcon.Info);
        GetWindows();
    }

    void Register(int id, uint mod, int vk, string name) {
        if (RegisterHotKey(Handle, id, mod | MOD_NOREPEAT, (uint)vk)) registered.Add(id);
        else failed.Add(name);
    }

    protected override void SetVisibleCore(bool value) { base.SetVisibleCore(false); }

    List<IntPtr> GetWindows() {
        List<IntPtr> list = new List<IntPtr>();
        Process[] procs = Process.GetProcessesByName(processName)
            .Where(p => p.MainWindowHandle != IntPtr.Zero)
            .OrderBy(p => { try { return p.StartTime; } catch { return DateTime.MaxValue; } })
            .ToArray();
        for (int i = 0; i < procs.Length; i++) {
            list.Add(procs[i].MainWindowHandle);
            SetWindowText(procs[i].MainWindowHandle, "WoW " + (i + 1));
        }
        return list;
    }

    void Activate(IntPtr h) {
        if (IsIconic(h)) ShowWindow(h, 9); // SW_RESTORE
        uint pid;
        uint fgThread = GetWindowThreadProcessId(GetForegroundWindow(), out pid);
        uint myThread = GetCurrentThreadId();
        bool attached = fgThread != myThread && AttachThreadInput(myThread, fgThread, true);
        BringWindowToTop(h);
        SetForegroundWindow(h);
        if (attached) AttachThreadInput(myThread, fgThread, false);
    }

    // Alterna entre dos disposiciones:
    //  - "main grande": main (cliente 1) arriba a todo el ancho; el resto en una fila abajo.
    //  - "mosaico": todos del mismo tamano en cuadricula (2x2 con 4 clientes: 1 2 / 3 4; 3x2 con 5: 1 2 3 / 4 5).
    // Si el main ya ocupa todo el ancho se pasa a mosaico; si no, a main grande.
    // Se trabaja en pixeles fisicos (DPI aware) y se compensa el borde invisible de Windows 10/11
    // para que las ventanas queden pegadas sin huecos.
    void ArrangeWindows() {
        List<IntPtr> wins = GetWindows();
        if (wins.Count == 0) return;
        IntPtr oldCtx = SetThreadDpiAwarenessContext(new IntPtr(-4)); // PER_MONITOR_AWARE_V2
        try {
            RECT wa;
            SystemParametersInfo(0x30, 0, out wa, 0); // SPI_GETWORKAREA (pantalla principal, sin barra de tareas)
            int W = wa.Right - wa.Left, H = wa.Bottom - wa.Top;
            RECT cur;
            bool mainIsBig = DwmGetWindowAttribute(wins[0], 9, out cur, Marshal.SizeOf(typeof(RECT))) == 0
                && !IsIconic(wins[0]) && cur.Right - cur.Left >= W - 20;
            if (mainIsBig && wins.Count > 1) {
                int cols = (int)Math.Ceiling(Math.Sqrt(wins.Count));
                int rows = (wins.Count + cols - 1) / cols;
                for (int i = 0; i < wins.Count; i++) {
                    int c = i % cols, r = i / cols;
                    int x0 = wa.Left + W * c / cols, x1 = wa.Left + W * (c + 1) / cols;
                    int y0 = wa.Top + H * r / rows, y1 = wa.Top + H * (r + 1) / rows;
                    Place(wins[i], x0, y0, x1 - x0, y1 - y0);
                }
                return;
            }
            int mainH = wins.Count == 1 ? H : (int)Math.Round(H * mainHeight);
            Place(wins[0], wa.Left, wa.Top, W, mainH);
            int alts = wins.Count - 1;
            for (int i = 0; i < alts; i++) {
                int x0 = wa.Left + W * i / alts, x1 = wa.Left + W * (i + 1) / alts;
                Place(wins[i + 1], x0, wa.Top + mainH, x1 - x0, H - mainH);
            }
        } finally {
            if (oldCtx != IntPtr.Zero) SetThreadDpiAwarenessContext(oldCtx);
        }
    }

    void Place(IntPtr h, int x, int y, int w, int hgt) {
        if (IsIconic(h) || IsZoomed(h)) ShowWindow(h, 9); // SW_RESTORE
        RECT outer, visible;
        int l = 0, t = 0, r = 0, b = 0;
        if (GetWindowRect(h, out outer) && DwmGetWindowAttribute(h, 9, out visible, Marshal.SizeOf(typeof(RECT))) == 0) {
            l = visible.Left - outer.Left; t = visible.Top - outer.Top;
            r = outer.Right - visible.Right; b = outer.Bottom - visible.Bottom;
        }
        SetWindowPos(h, IntPtr.Zero, x - l, y - t, w + l + r, hgt + t + b, 0x0004 | 0x0010); // NOZORDER | NOACTIVATE
    }

    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_HOTKEY && !paused) {
            int id = m.WParam.ToInt32();
            List<IntPtr> wins = GetWindows();
            if (id == LAYOUT_ID) {
                ArrangeWindows();
            } else if (id == HOVER_ID) {
                SetHover(!hoverOn, true);
            } else if (id == MAXIMIZE_ID) {
                // Solo actua sobre un WoW activo; Windows recuerda la posicion anterior y la restaura.
                IntPtr fg = GetForegroundWindow();
                if (wins.Contains(fg)) ShowWindow(fg, IsZoomed(fg) ? 9 : 3); // SW_RESTORE : SW_MAXIMIZE
            } else if (wins.Count > 0) {
                if (id == CYCLE_ID) {
                    int cur = wins.IndexOf(GetForegroundWindow());
                    Activate(wins[(cur + 1) % wins.Count]);
                } else if (id - 1 < wins.Count) {
                    Activate(wins[id - 1]);
                }
            }
        }
        base.WndProc(ref m);
    }

    protected override void OnFormClosed(FormClosedEventArgs e) {
        foreach (int id in registered) UnregisterHotKey(Handle, id);
        tray.Visible = false;
        tray.Dispose();
        base.OnFormClosed(e);
    }
}
"@

# Una sola instancia
$created = $false
$mutex = New-Object System.Threading.Mutex($true, "Global\WoWSwitcher_Miguel", [ref]$created)
if (-not $created) { exit }

$mod = 0
foreach ($m in $Modifier.Split(",")) {
    switch ($m.Trim()) { "Alt" { $mod = $mod -bor 1 } "Control" { $mod = $mod -bor 2 } "Shift" { $mod = $mod -bor 4 } }
}
$vks = [int[]]($DirectKeys | ForEach-Object { [int][System.Windows.Forms.Keys]$_ })
$names = [string[]]($DirectKeys | ForEach-Object { $_ -replace '^D(\d)$', '$1' })
$cycleVk = [int][System.Windows.Forms.Keys]$CycleKey
$layoutVk = [int][System.Windows.Forms.Keys]$LayoutKey
$layoutName = $LayoutKey -replace '^D(\d)$', '$1'
$maximizeVk = [int][System.Windows.Forms.Keys]$MaximizeKey
$maximizeName = $MaximizeKey -replace '^D(\d)$', '$1'

[System.Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object WowSwitcher($ProcessName, [uint32]$mod, $vks, $cycleVk, $layoutVk, $maximizeVk, [double]$MainHeight, ($Modifier -replace ',', '+'), $names, "º", $layoutName, $maximizeName)
$hoverName = ($Modifier -replace ',', '+') + "+" + ($HoverKey -replace '^D(\d)$', '$1')
$form.SetupHover([uint32]$mod, [int][System.Windows.Forms.Keys]$HoverKey, $hoverName, [bool]$HoverOn, [int]$HoverDelayMs)
[System.Windows.Forms.Application]::Run($form)
$mutex.ReleaseMutex()
