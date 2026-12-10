# Manual del Jugador PC — DBZ: D-Chain (Modo Free-Aim)

Guía completa de controles, ataques, defensas por tipo de técnica y eventos de combate para la versión de **PC (Teclado y Mouse)**.

---

## 1. Inicio Rápido y Menú Táctico

- **Cómo iniciar:** Ejecuta `Jugar_PC.bat` (lanza `DBZ_D_Chain.exe --xr-mode off` para entrar directo en modo PC sin intentar abrir un visor VR).
- **Menú inicial (en pausa):** Al abrir el juego aparece el **Menú Táctico** con el combate pausado. Desde ahí puedes elegir tu luchador (**Goku / Vegeta / Raditz**), el rival IA, escenario (**Arena de Cell / Palacio de Kami**), dificultad, velocidad de juego, modo saco de pruebas o cooldown libre.
- **Controles dentro del Menú:**
  - `W` / `S`, `↑` / `↓` o **Rueda del mouse**: navegar opciones.
  - `Enter`, `Espacio` o `Click Izq`: confirmar / cambiar opción.
  - `Esc` o `P` (o elegir **`▶ COMENZAR / CONTINUAR COMBATE`**): salir del menú y reanudar el combate.
- **Utilidades de pantalla:**
  - `Tab`: liberar o recapturar el cursor del mouse.
  - `F1`: mostrar u ocultar la guía compacta de controles en pantalla.

---

## 2. Reglas Fundamentales del Combate

1. **Sin barra de HP (Ki y Nivel de Poder):**
   - **Ki:** tu energía para disparar, bloquear, hacer Vanish y lanzar Súper Poderes. Se recarga con `R` y al conectar/absorber golpes.
   - **NP (Nivel de Poder):** refleja tu dominio en la pelea y desbloquea técnicas y transformaciones. Tiene **umbrales irreversibles (`25%`, `50%`, `75%`, `100%`)**: una vez superado un umbral, tu NP nunca baja de ese porcentaje.
2. **Apuntado Libre PC (Cero Auto-Aim):**
   - En PC **no hay auto-aim ni homing**: tus Ki Blasts, Súper Poderes, Lluvia de Ki y golpes en Melee van exactamente hacia tu **retícula central (crosshair)**.
3. **Furia, Estado Zenkai y Victoria (K.O.):**
   - **Furia (Comeback):** si quedas >30% atrás en NP, recibes bonos masivos de recarga de Ki y ganancia de NP para remontar.
   - **Victoria:** se gana ejecutando un **Finisher K.O. en Estado Zenkai** (por dominio >40% NP, Comeback Heroico o Choque Definitivo) o por **agotamiento total de Ki** del rival.

---

## 3. Controles Generales (Fase Libre)

| Acción | Control | Detalle |
|---|---|---|
| **Apuntar / Mover cabeza** | **Movimiento del mouse** | Mira libre 360° sin auto-aim (crosshair central). |
| **Moverse** | `W` `A` `S` `D` | Pasos tácticos en 4 direcciones relativos a tu mira. |
| **Subir / Bajar vuelo** | `Espacio` / `C` | Elevación y descenso vertical. |
| **Vanish / Shunkan Idō** | `Shift + W/A/S/D` | Teletransporte táctico al flanco en Fase Libre; **Z-Vanish** en defensa. |
| **Ki Blast Izq / Der** | `Click Izq (LMB)` / `Click Der (RMB)` | **Tap** = Ki Blast rápido; **Mantener y soltar** = Ki Blast cargado hacia la mira. |
| **Súper Poderes** | `1`, `2`, `3` | **Mantener** para cargar (ver banner superior); **Soltar** al estar `LISTO` para disparar; `Ctrl` mientras cargas cancela. |
| **Bloqueo X (Guardia)** | `Ctrl` (mantenido) | Guardia cruzada al pecho (reduce daño severamente a cambio de Ki). |
| **Desvío Izq / Der** | `Q` / `E` | Barrido rápido de mano para desviar proyectiles y haces. |
| **Aguante a 2 manos** | `Q + E` (juntos) | Sostener un Súper Haz enemigo, Forcejeo de Genkidama o escape de Guard Break. |
| **Carga de Ki** | `R` (mantenido) | Recarga progresiva de Ki (cuidado: te deja vulnerable si el rival ataca). |
| **Transformación (+ / -)** | `Z` / `X` | `Z` sube de fase (ej. Base ➔ SSJ ➔ SSJ2...); `X` revierte transformación. |
| **Melee Rush / Remate Zenkai** | `F` | Lanza ataque de entrada a Melee en rango; en Follow-Up con Zenkai ejecuta el **Remate Meteoro K.O.** |
| **Escaneo Saiyan (Scouter)** | `T` | Muestra lectura temporal de BP/KI del rival en el micro-HUD. |
| **Determinación / Furia** | `H` (mantenido) | Postura de concentración de Furia. |
| **Estabilizarse en caída** | **Mover el mouse rápido** | Agitar el mouse durante un lanzamiento aéreo llena la barra de frenado (*Air-Brake*). |

---

## 4. Súper Poderes por Personaje (`1`–`3`)

El banner superior central muestra en vivo qué poder estás cargando, el porcentaje y cuándo está **`LISTO`** para soltar la tecla (o el motivo si está bloqueado por NP/cooldown).

| Personaje | `[1]` | `[2]` | `[3]` |
|---|---|---|---|
| **Goku** | **Kamehameha** *(Super Kamehameha en Zenkai)* | **Genkidama** *(se carga en el cielo por tramos; lanzable desde 50% en Base)* | — |
| **Vegeta** | **Galick Ho** | **Big Bang Attack** *(Final Explosion en Zenkai SSJ+)* | **Final Flash** *(SSJ o Zenkai)* |
| **Raditz** | **Double Sunday** *(0% NP)* | **Saturday Crush** *(25% NP)* | **Shining Friday** *(50% NP / Finisher Zenkai)* |

---

## 5. Cómo Atacar

### A. Combate a Distancia
- **Presión rápida:** alterna taps de `LMB` y `RMB` apuntando a la trayectoria del rival.
- **Abrir guardia / iniciar cadena:** mantén `LMB` o `RMB` (`≥ 0.45s`) y suelta para lanzar un **Ki Blast Cargado**.
- **Súper Poderes:** mantén `1`, `2` o `3` hasta que el banner superior se ponga dorado (`LISTO`), apunta con tu mira donde estará el rival y **suelta la tecla**. Si te arrepientes, pulsa `Ctrl` antes de soltar.

### B. Combate Cuerpo a Cuerpo (Cúpula Melee — Ataque)
Al acercarte o conectar `F` (Melee Rush), se abre la **Cúpula Melee** con círculos objetivo alrededor del rival:
1. **Apunta exactamente dentro del círculo** (el crosshair cambia a **verde** cuando estás dentro; si haces clic fuera, fallas el golpe).
2. **`LMB` = Brazo Izquierdo** / **`RMB` = Brazo Derecho**:
   - **`👊` Rápido / Jab (Nv.1) — Tap rápido (`< 0.40s`):** veloz, **inmune a Parry y Z-Vanish**, y devuelve más Ki. Ideal para acumular energía. *(También existe `~👊` Jab Suave si el golpe fue sin impulso).*
   - **`⚡` Cargado (Nv.2) — Mantener `0.40s – 0.89s` y soltar:** crosshair **amarillo**; **rompe bloqueos de 1 mano** y suma mucho NP.
   - **`🔥` V3 Máximo (Nv.3) — Mantener `≥ 0.90s` y soltar:** crosshair **rojo**; **lanza al rival al aire al instante** para abrir Secuencia Melee.
3. **`🔨` Martillo — `Ctrl + LMB` o `Ctrl + RMB`:** golpe demoledor (púrpura/magenta) que **rompe 1 Mano, Guardia X y Parry** y lanza al rival de inmediato (solo evitable con Z-Vanish en Verde).

### C. Secuencia Melee (Follow-Up Bullet-Time)
Cuando lanzas al rival al aire (con V3, Martillo o fin de combo), el tiempo se ralentiza y eliges tu continuación:

| Continuación | Control | Cómo se ejecuta |
|---|---|---|
| **Vanish + Martillo** | `Ctrl + Click` | Te teletransportas encima del rival; haz `Click` para estrellarlo contra el suelo y crear cráter. |
| **Súper Poder Rápido (`2.4×`)** | Mantener `1`, `2` o `3` y soltar | Carga a `2.4×` velocidad y dispara directo al rival (cierra la cadena). |
| **Lluvia de Ki (Renzoku)** | `Shift + Click` | Dispara ráfagas con `LMB`/`RMB` siguiendo al rival con tu mira. Mantén **`Ctrl`** para lanzar la esfera final derribadora (*relaunch*). |
| **Otro Melee (Meteor Chase)** | `Click` solo (sin `Ctrl` ni `Shift`) | Vuelas hacia el rival para encadenar otra Cúpula Melee aérea. |
| **Remate Meteoro Zenkai (K.O.)** | `F` | Disponible si estás en **Estado Zenkai** y el rival está estampado en cráter. |

---

## 6. Cómo Defenderse Según el Ataque Enemigo

### A. Semáforo de Defensa en Melee (Iconos y Color del Halo)
Cuando te atacan en la **Cúpula Melee**, cada caja cuadrada muestra el **icono del golpe entrante** y un **halo/anillo que se encoge y cambia de color** indicándote **en qué momento exacto** reaccionar:

- 🔴 **Halo Rojo / Púrpura (`> 0.38s` o `> 0.28s` en Martillo):** **ESPERA.** Todavía está lejos; si pulsas `Shift + WASD` aquí activas *early lockout* y pierdes el Z-Vanish.
- 🟠 **Halo Ámbar / Amarillo (`0.28s – 0.38s`):** Ventana temprana. Sirve para **Bloqueo 1 Mano** (en `~👊`/`👊`) o **Guardia X (`Ctrl`)**.
- 🟢 **Halo Verde (`≤ 0.28s`):** **¡VENTANA DE Z-VANISH!** Pulsa **`Shift + WASD`** en golpes `⚡`, `🔥` o `🔨` para teletransportarte, cortar la ráfaga e invertir el turno. También da bloqueo óptimo en `~👊`/`👊`.
- 🟡 **Halo Dorado (`±0.11s` justo al impacto):** **¡VENTANA DE PARRY PERFECTO!** Apunta a la caja y pulsa **`LMB + RMB`** en golpes `⚡` o `🔥` para desviar el puño e invertir el turno al instante.

| Icono | Tipo de Golpe | En qué Halo actuar y cómo defenderte | Qué se rompe / evitar |
|---|---|---|---|
| **`~👊`** | **Jab Suave** *(Celeste)* | **Ámbar / Verde:** Apunta a la caja + `LMB` o `RMB` (1 mano) o `Ctrl` (Guardia X, +Ki). Absorbe y te devuelve el turno. | — |
| **`👊`** | **Rápido Nv.1** *(Cian)* | **Ámbar / Verde:** Apunta a la caja + `LMB` o `RMB` (1 mano) o `Ctrl` (Guardia X, +Ki). | ❌ Inmune a Parry, Choque y Z-Vanish. |
| **`⚡`** | **Cargado Nv.2** *(Naranja)* | **🟢 Verde:** `Shift + WASD` (**Z-Vanish**, invierte turno) • **🟡 Dorado:** Mira + `LMB + RMB` (**Parry Perfecto**, invierte turno) • **🟠 Ámbar:** `Ctrl` (Guardia X, +Ki). | ❌ **Bloqueo 1 Mano se rompe.** No pulses Z-Vanish en 🔴 Rojo. |
| **`🔥`** | **V3 Máximo Nv.3** *(Rojo fuego)* | **🟢 Verde:** `Shift + WASD` (**Z-Vanish**, invierte turno) • **🟡 Dorado:** Mira + `LMB + RMB` (**Parry Perfecto**, invierte turno) • **🟠 Ámbar:** `Ctrl` (Guardia X frena el lanzamiento pero cuesta `-10 Ki`, 50% chip y 75% riesgo de *Guard Break*). | ❌ **Bloqueo 1 Mano se rompe.** No pulses Z-Vanish en 🔴 Rojo. |
| **`🔨`** | **Martillo** *(Púrpura/Magenta)* | **🟢 Verde:** **¡SOLO `Shift + WASD` (Z-Vanish)!** Corta el martillazo e invierte el turno. | ❌ **1 Mano, Guardia X, Parry y Choque SE ROMPEN.** Espera en 🟣 Púrpura/Rojo y pulsa en 🟢 Verde. |

### B. Defensa contra Proyectiles, Súper Poderes y Follow-Up

| Ataque del Rival | Respuesta Óptima (Contraataque) | Alternativa Segura | Qué evitar |
|---|---|---|---|
| **Ki Blast Rápido** | `Q` o `E` (desvío físico rápido) | `WASD` (paso lateral) o `Ctrl` (Bloqueo X) | Quedarte cargando Ki (`R`). |
| **Ki Blast Cargado** | `Q` o `E` en el momento exacto (desvía/devuelve) | `Shift + WASD` (Shunkan Idō) o `Ctrl` (Bloqueo X) | Bloquear sin Ki suficiente. |
| **Súper Haz** *(Kamehameha, Galick Ho, Final Flash, Double Sunday, Shining Friday)* | **Z-Vanish:** `Shift + WASD` durante el Bullet-Time **o** **Choque de Poderes:** mantén tu Súper (`1`–`3`) y suelta para chocar | `Q` o `E` (desvío físico si tu NP alcanza) / `Q + E` (aguante a 2 manos si el rival te supera ampliamente) | Moverte con `WASD` sin `Shift` (no activa Z-Vanish). |
| **Esfera Súper** *(Big Bang, Saturday Crush)* | **`Shift + WASD`** (Z-Vanish) | `Q` o `E` (desvío si tu NP alcanza) | Intentar Choque de Haces (las esferas no chocan haces). |
| **Genkidama** | **`Shift + WASD`** (Z-Vanish) **o** **`Q + E`** (Forcejeo de Empuje si tienes `NP ≥ 90%` o Zenkai) | — | Intentar desviarla con un solo manotazo `Q`/`E` (prohibido en Genkidama). |
| **Te lanzaron al aire (caída)** | **Mueve el mouse rápido** de lado a lado para completar la barra de estabilización (*Air-Brake*) | — | Quedarte quieto: te estrellas en cráter y quedas vulnerable a Súper o Remate Zenkai. |
| **Follow-Up: `🔨` Martillo enemigo** | **🟢 Halo Verde:** **`Shift + WASD`** *(invierte Defensa ➔ Ataque y abre Cúpula Melee ofensiva)* | `Ctrl` (Guardia X) | Pulsar Z-Vanish antes de 🟢 Verde (*early lockout*). |
| **Follow-Up: Lluvia de Ki enemiga** | **`Q` / `E`** para desviar esferas *(Devolución Perfecta en la esfera cargada relanza al atacante)* **o** **`Shift + WASD` en 🟢 Verde** | `Ctrl` (Guardia X) | Recibir la esfera cargada final sin defenderte. |

---

## 7. Eventos Especiales y Choque de Poderes

- **Choque de Poderes (Beam Clash):**
  - Mantén `LMB + RMB` (o `Q + E`) para sostener la postura del haz y pulsa/mantén `Espacio` para empujar con máximo Ki hasta llevar la barra al extremo del rival.
- **Eventos Lore dentro de Melee:**
  - **Choque de Puños (`FIST_FLURRY_CLASH`):** haz clic alterno rapidísimo con `LMB` / `RMB` (o `F`) para ganar el intercambio.
  - **Guardia Agrietada (`GUARD_PRESSURE_BREAK`):** mantén `Q + E` (abrir brazos) o `Shift + WASD` (escape Z-Vanish).
  - **Meteor Smash:** mantén `Ctrl` (Guardia X) al caer y apunta con el mouse.
  - **Guerra de Z-Vanish (`Z_VANISH_WAR`):** pulsa `Shift + WASD` exactamente en el timing Verde.
  - **Onda Explosiva (`EXPLOSIVE_WAVE`):** pulsa `H` o `Q + E`.
