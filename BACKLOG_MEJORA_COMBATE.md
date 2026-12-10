# BACKLOG_MEJORA_COMBATE.md — Mejoras de Melee, Flujo Dinámico y Asimetría de Personajes

Lista de pendientes de diseño para **DBZVR** (`d:\Mis Documentos\dbzvr`), analizadas según el lore de *Dragon Ball Z / Super* y alineadas con la arquitectura actual de Squads.

---

## 1. Gancho Ascendente + Cadena Aérea (Uppercut ➔ Combo Aéreo ➔ Martillo)
- **Squad dueño:** `1a-melee-sequences` (`MeleeTargetDome.gd`, `FollowUpSequenceController.gd`)
- **Lore:** Secuencia clásica de *uppercut* que lanza al rival por los aires, persecución *Z-Vanish* en altura, golpes aéreos y remate con *Meteor Smash* (martillazo doble) hacia el suelo.
- **Diseño:**
  - [ ] Gesto de **Uppercut Lanzador** en `MeleeTargetDome`: golpe en zonas altas (`8`, `4`, `6` altas) con trayectoria ascendente marcada (`vel_y` positiva) lanza en diagonal-arriba (`y` alto, poca distancia horizontal).
  - [ ] **Ventana Aérea Corta** en `FollowUpSequenceController`: tras `melee_chase` ascendente, habilitar mini-cadena de **2 golpes rápidos + 1 Martillazo final** al suelo (o corte anticipado con Súper Ataque).
  - [ ] **Anti-infinito:** máximo 1 extensión aérea por cadena; el defensor conserva su ventana de *Air Brake* / *Z-Vanish* si el atacante intenta extender de más.

---

## 2. Defensor Activo en Cúpula (Pre-Cobertura Zonal de Círculos)
- **Squad dueño:** `1a-melee-sequences` (`MeleeTargetDome.gd`, `HybridCombatController.gd`) + `4a-vfx-shaders` (feedback visual sutil en zona cubierta)
- **Lore:** Los guerreros leen ángulos de ataque en tiempo real, interponen antebrazos/palmas para desviar y mitigan el daño si cubren el sector correcto.
- **Diseño:**
  - [ ] Mientras el atacante ejecuta o proyecta su secuencia, el defensor puede posicionar sus manos sobre los círculos/zonas de la cúpula para **pre-cubrirlos**.
  - [ ] **Anti-exploit:** máximo **1 zona cubierta por mano** (la más cercana a la palma/muñeca, máx. 2 activas) + micro-cooldown de reubicación (*anti-waggle*).
  - [ ] **Efecto al golpear una zona pre-cubierta:**
    - Amplía la ventana Verde de *Parry* / *Counter* / *Z-Vanish*.
    - Si falla el timing perfecto del counter, aplica **mitigación (~40–50% menos daño de BP)**, evita *stagger* completo en golpes Nv.1 y otorga un pequeño retorno de Ki por lectura.
  - [ ] **Mindgame:** el atacante percibe el brillo de cobertura y puede cambiar de ángulo o usar golpe **Cargado / Ki Break** para castigar al defensor estático.

---

## 3. Evolución de Turnos hacia Ataque y Defensa Simultáneos
- **Squad dueño:** `1a-melee-sequences` (`MeleeTargetDome.gd`, `MeleeLoreEventController.gd`)
- **Lore:** Las peleas escalan desde intercambios medidos (por turnos) hasta ráfagas simultáneas a máxima velocidad cuando la tensión sube.
- **Diseño:**
  - [ ] **Escalada orgánica:** la cúpula inicia por turnos con Pre-Cobertura Zonal (punto 2) y **evoluciona automáticamente** a `SIMULTANEOUS_EXCHANGE` mejorado tras **2 inversiones/parries seguidos** o cuando ambos entren en alto BP / Furia.
  - [ ] **Minijuego simultáneo táctico (sin agitar brazos al azar):**
    - Zonas con intención dual (Ataque vs. Cobertura/Contraataque).
    - Golpe simultáneo en la **misma zona** ➔ micro-choque de puños (resuelve por velocidad/carga o BP).
    - Golpe en zona **no cubierta** ➔ impacto limpio.
    - Aparición de **Zona Crítica** (punto 4) para romper el empate y tomar la ofensiva/lanzamiento.

---

## 4. Secuencias Controladas por el Jugador + Modificadores Aleatorios Reactivos
- **Squad dueño:** `1a-melee-sequences` (`MeleeTargetDome.gd`, `MeleeLoreEventController.gd`) + `5-environment-arena` (`ArenaDestructionManager.gd` para rebotes)
- **Lore:** Destellos, fintas *Zanzoken*, aperturas repentinas y rebotes contra pilares rompen el patrón fijo y obligan a reaccionar en décimas de segundo.
- **Diseño (sin RNG injusto; solo micro-oportunidades reactivas):**
  - [ ] **Punto Débil (Apertura Crítica):** zona aleatoria parpadea en dorado (`~0.8s`); quien la conecte primero multiplica daño de postura/BP o acelera el medidor Súper.
  - [ ] **Finta / Cambio Espejo:** en ataques cargados o estados avanzados, la zona objetivo puede saltar a su opuesta (izq ↔ der), obligando a re-apuntar la mano.
  - [ ] **Ventana de Kiai Súbito:** señal breve de doble palma abierta en medio de la cúpula; el primero que la ejecuta lanza un Kiai corto que empuja o rompe el ritmo.
  - [ ] **Rebote Ambiental:** cerca de rocas o pilares de la arena, un lanzamiento puede generar *Wall/Ground Bounce* hacia el centro para habilitar follow-up extra.

---

## 5. Diferenciación de Personajes (Arquetipos de Combate)
- **Squad dueño:** `6-lore-balance` (`scripts/resources/character_data.gd`, `resources/*.tres`) + `2-ki-bp-systems` (`character_instance.gd`)
- **Lore:** Cada luchador destaca en un estilo distinto:
  - **Goku:** Maestro marcial equilibrado y adaptativo (bonus en cadenas melee, *Z-Vanish* y parries).
  - **Vegeta:** Artillería de Ki y presión explosiva (ráfagas más eficientes, Súper Ataques devastadores y mayor castigo de *chip* / Furia sobre guardia).
  - **Futuros personajes:** *Piccolo* (control táctico y recarga), *Gohan* (picos extremos de Furia/Comeback), *Trunks* (velocidad de ráfaga), *Broly* (tanque resistente a flinch), *Freezer* (zoner rápido y golpes inbloqueables).
- **Diseño:**
  - [ ] Añadir perfil asimétrico balanceado (`±10%` a `±25%`) en `CharacterData`:
    - `melee_window_bonus` / `melee_combo_speed`
    - `ki_efficiency_mult`
    - `super_potency_mult` / `beam_charge_mult`
    - `guard_stability`

---

## 6. Habilidades Características SIN Ki ("Signature Physical Arts")
- **Squad dueño:** `6-lore-balance` (`CharacterData`) + `3a-xr-gestures` (`GesturePhaseTree.gd`) + `1a-melee-sequences` (`MeleeTargetDome.gd` / `HybridCombatController.gd`)
- **Lore:** Movimientos emblemáticos que no son rayos de Ki y dan identidad única a cada personaje (*Zanzoken*, *Golpe Rompe-Aliento*, *Taiyoken*, *Brazo Elástico*, *Salto Temporal*).
- **Diseño:**
  - [ ] Ranura en `CharacterData` para **1–2 Habilidades Físicas Características** reguladas por **cooldown táctico (`8–12s`)** y gesto VR dedicado (sin depender de barra de Ki):
    - **Goku — *Zanzoken (Imagen Residual)*:** Gesto de desvío rápido lateral deja un señuelo translúcido (`0.8s`) y reposiciona en flanco para abrir contraataque sin gastar Ki de *Z-Vanish*.
    - **Vegeta — *Golpe Rompe-Aliento (Gut Punch)*:** Golpe cargado específico en cúpula que aplica estado **"Sin Aliento"** (`2.5s`), drenando Ki directo del rival y pausando su regeneración pasiva.

---

## 7. Rutas de Combo Melee ➔ Transformación en Golpe Característico
- **Squad dueño:** `1a-melee-sequences` (`MeleeTargetDome.gd`, `MeleeLoreEventController.gd`) + `6-lore-balance` (`CharacterData`) + `3b-character-animations` / `4b-audio-voices`
- **Lore:** En *Dragon Ball Z* (y sagas como *Budokai* / *Zenkai*), encadenar una secuencia específica de golpes desemboca en un remate físico icónico del personaje (ej. *Meteor Combination* de Goku, *Final Impact / Gut-Punch Rush* de Vegeta).
- **Diseño ("Combo Route Morphing" en VR):**
  - [ ] Definir en `CharacterData` **1 a 2 rutas cortas de 3–4 golpes** basadas en **orden de zonas + intensidad** (ej. `Izq Rápido ➔ Der Rápido ➔ Centro Cargado`, sin memorizar botones).
  - [ ] **Señalización táctica en cúpula:** al completar los primeros 2 pasos de la ruta, la zona de cierre muestra un indicador visual distintivo (*"Remate de Ruta Listo"*), guiando al atacante sin forzar memoria ciega.
  - [ ] **Mutación del golpe final:** si el atacante conecta esa última zona dentro de la ventana, el impacto se transforma automáticamente en el **Golpe Característico** (animación/pose propia, VFX/SFX exclusivos, efecto físico único como *Sin Aliento* o lanzamiento especial).
  - [ ] **Sinergia con Pre-Cobertura (Punto 2):** si el defensor reconoce la ruta por los 2 primeros golpes, puede **pre-cubrir la zona final** para cortar o mitigar el golpe característico, creando un duelo real de lectura y fintas.
