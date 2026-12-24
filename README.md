# WoW Switcher

Herramienta para cambiar rápido entre varios clientes de World of Warcraft abiertos a la vez (multibox con 5 cuentas en el mismo PC). Reemplaza el `Alt+Tab`.

> **EN:** Lightweight Windows hotkey switcher for World of Warcraft multiboxing: Alt+1..5 jumps to client 1..5, Alt+0 toggles "big main" / tiled layouts, Alt+9 maximizes, Alt+8 focus-follows-mouse. It only switches the active window and never sends keystrokes to the game (no key broadcasting).

## Requisitos

- Windows 10/11 con PowerShell 5.1 (viene instalado).
- WoW en **modo ventana** (para las disposiciones de `Alt+0`). Por defecto busca el proceso `Wow`; cámbialo en `$ProcessName` si tu cliente se llama distinto (por ejemplo `WowClassic`).

## Instalación

1. Descarga el repo (**Code → Download ZIP**) y descomprímelo en una carpeta, por ejemplo `%USERPROFILE%\WoWSwitcher`.
2. Doble clic en `Iniciar WoW Switcher.vbs`. Aparece un aviso y un ícono en la bandeja del sistema.
3. *(Opcional)* Para que arranque con Windows: `Win+R` → `shell:startup` y crea ahí un acceso directo a `Iniciar WoW Switcher.vbs`.

Si Windows bloquea el script: clic derecho en `WoWSwitcher.ps1` → Propiedades → **Desbloquear**.

## Atajos

| Atajo | Acción |
|---|---|
| `Alt + 1` … `Alt + 5` | Ir al cliente 1, 2, 3, 4 o 5 |
| `Alt + º` (tecla a la izquierda del 1) | Ir al siguiente cliente (en ciclo) |
| `Alt + 0` | Alterna la disposición de las ventanas: **main grande** (WoW 1 arriba a todo el ancho, 2/3 de alto; los demás en fila abajo) ↔ **mosaico** (todos iguales: 2x2 con 4 clientes, 3x2 con 5: 1 2 3 / 4 5) |
| `Alt + 9` | Maximiza el WoW activo; pulsando otra vez vuelve a su tamaño y posición anteriores |
| `Alt + 8` | Activa/desactiva **activar ventana con el ratón**: el WoW que tiene el ratón encima pasa a ser el activo sin hacer clic (encendido al arrancar) |

- Los clientes se numeran por **orden de apertura** (el primero abierto es el 1). Se recalcula en cada pulsación, así que cerrar/abrir clientes no rompe nada.
- El título de cada ventana se cambia a `WoW 1`, `WoW 2`, ... para reconocerlas en la barra de tareas.
- Mientras corre, esos atajos los "captura" Windows: el juego no los recibe.
- Solo cambia la ventana activa; no envía teclas al juego (no hay key broadcasting).

## Archivos

| Archivo | Qué es |
|---|---|
| `WoWSwitcher.ps1` | El programa. PowerShell 5.1 + C# embebido (`Add-Type`) con `RegisterHotKey` y un ícono en la bandeja (`NotifyIcon`). La sección **CONFIGURACION** al inicio define las teclas. |
| `Iniciar WoW Switcher.vbs` | Lanzador: ejecuta el `.ps1` sin ventana de consola. |
| `README.md` | Este archivo. |
| `CLAUDE.md` | Importa este README para dar contexto a Claude Code al abrir un chat en esta carpeta. |

Fuera de esta carpeta:

- **Inicio automático con Windows (opcional):** acceso directo `WoW Switcher.lnk` en
  `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\ (`shell:startup`)`
  (apunta a `wscript.exe "<carpeta del switcher>\Iniciar WoW Switcher.vbs"`). Bórralo para que no arranque solo.
- **WoW:** cualquier cliente cuyo proceso se llame `$ProcessName` (por defecto `Wow.exe`).

## Uso

- **Iniciar:** doble clic en `Iniciar WoW Switcher.vbs` (o arranca solo al encender el PC). Aparece un aviso "WoW Switcher activo" y un ícono en la bandeja.
- **Ícono en la bandeja (clic derecho):**
  - **Pausar:** desactiva los atajos temporalmente (por ejemplo para chatear).
  - **Activar ventana con el ratón:** lo mismo que `Alt+8`.
  - **Main grande / mosaico:** lo mismo que `Alt+0`.
  - **Renumerar ventanas:** vuelve a poner los títulos `WoW 1..N`.
  - **Salir:** cierra el programa.
- Solo puede haber una instancia a la vez (mutex global); lanzarlo de nuevo no hace nada.

## Cambiar las teclas

Editar la sección CONFIGURACION de `WoWSwitcher.ps1` y reiniciar el programa (Salir + volver a iniciar):

```powershell
$Modifier   = "Alt"                     # "Alt", "Control", "Shift" o combinados: "Control,Alt"
$DirectKeys = @("D1","D2","D3","D4","D5")    # nombres de System.Windows.Forms.Keys (D1 = tecla 1, F9, NumPad1, ...)
$CycleKey   = "Oemtilde"                # tecla del ciclo (º en teclado español)
$LayoutKey  = "D0"                      # tecla que alterna main grande / mosaico
$MainHeight = 2/3                       # parte de la altura que ocupa el main en "main grande"
$MaximizeKey = "D9"                     # tecla que maximiza / restaura el WoW activo
$HoverKey     = "D8"                    # tecla que activa/desactiva el cambio con el ratón
$HoverOn      = $true                   # encendido al arrancar
$HoverDelayMs = 50                      # ms con el ratón quieto sobre otra ventana de WoW antes de cambiar
$ProcessName = "Wow"                    # nombre del proceso del juego
```

Si un atajo ya lo usa otro programa, el aviso al iniciar indica cuál no se pudo registrar.

## Detalles técnicos

- Para traer la ventana al frente se usa `AttachThreadInput` + `BringWindowToTop` + `SetForegroundWindow`. Si el cliente está minimizado se restaura (`ShowWindow SW_RESTORE`).
- Los clientes se detectan con `Process.GetProcessesByName("Wow")` filtrando los que tienen ventana principal, ordenados por `StartTime`.
- Disposición (`Alt+0`): usa el área de trabajo de la pantalla principal (sin barra de tareas) en píxeles físicos (`SetThreadDpiAwarenessContext` per-monitor v2) y `SetWindowPos`, compensando el borde invisible de Windows 10/11 con `DwmGetWindowAttribute(DWMWA_EXTENDED_FRAME_BOUNDS)`. Si el main ya ocupa todo el ancho pasa a mosaico; si no, a main grande. Requiere WoW en modo ventana.
- Ratón (`Alt+8`): un temporizador cada 15 ms mira la ventana bajo el cursor (`WindowFromPoint` + `GetAncestor`). Solo cambia si la ventana activa ya es un WoW (no roba el foco a otros programas), si el cursor lleva `$HoverDelayMs` sobre otro WoW y si no hay ningún botón del ratón pulsado (girar cámara, arrastrar). No envía teclas: solo cambia la ventana activa, igual que un clic.
- Para comprobar que compila sin ejecutarlo: extraer el bloque C# entre `-TypeDefinition @"` y `"@` y pasarlo a `Add-Type`.

## Historial

- 2026-12-15: creado. Atajos Alt+1..4 y Alt+º. Inicio automático con Windows añadido.
- 2026-12-16: el usuario pasa a jugar con 4 clientes; verificado que Alt+1..4 y la renumeración WoW 1..4 funcionan sin cambios.
- 2026-12-16: añadido `Alt+0` (y opción en la bandeja) que alterna entre "main grande" y mosaico 2x2.
- 2026-12-16: añadido `Alt+9` que maximiza el WoW activo / lo restaura (ShowWindow SW_MAXIMIZE / SW_RESTORE; Windows recuerda la posición previa).
- 2026-12-17: añadido `Alt+8`: activar la ventana de WoW que tiene el ratón encima, sin clic (encendido por defecto).
- 2026-12-17: hover más rápido (espera 50 ms, comprobación cada 15 ms).
- 2026-12-22: el usuario añade un 5º cliente: añadido `Alt+5`; con 5 clientes el mosaico es 3x2 (un hueco libre abajo a la derecha) y en "main grande" hay 4 alts en la fila de abajo.

## Licencia

MIT. Ver [LICENSE](LICENSE).
