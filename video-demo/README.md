# Video Demo — Remotion + Framer Motion

Stack técnico para renderizar video demostrativo: sección de **Andy (Caída y Recuperación)**.

## Setup

### 1. Instalar dependencias

```bash
cd video-demo
npm install
```

### 2. Dev mode (live preview en navegador)

```bash
npm run dev
```

Abre `http://localhost:3000` → ves timeline interactive. Puedes hacer scrub, cambiar velocidad.

### 3. Build MP4

```bash
# Calidad alta (lento)
npm run build
# Output: dist/out.mp4

# Rápido (dev)
npm run build-fast
```

**Requisitos:** FFmpeg debe estar instalado (`brew install ffmpeg` en Mac, `apt install ffmpeg` en Linux).

---

## Stack

| Herramienta | Rol |
|---|---|
| **Remotion 4** | Motor React → MP4. Frame-by-frame vía Chromium + FFmpeg. Config: 1920×1080, 30 fps |
| **Framer Motion** | Animaciones React: fade-in/out, scale, x/y. Spring physics opcional |
| **React 18** | Componentes reutilizables. JSX + TypeScript |

---

## Estructura

```
video-demo/
├── package.json              # Deps + scripts
├── tsconfig.json             # TypeScript
├── remotion.config.ts        # Settings (1920x1080, 30fps, h264)
├── .gitignore
├── README.md
└── src/
    ├── Root.tsx                      # Entry point (Remotion Composition)
    ├── components/
    │   ├── Slide.tsx                 # Base slide con fade-in
    │   ├── Title.tsx                 # Título + subtítulo
    │   ├── InstanceStatus.tsx        # Visualiza instancias UP/DOWN
    │   └── ResponseCard.tsx          # Tarjeta HTTP response con headers
    └── sequences/
        └── andy-section.tsx          # Escena de Andy (1800 frames = 60 segundos)
```

---

## Contenido: Sección Andy (60 seg)

**Timeline:**

| Tiempo | Escena | Qué ocurre |
|--------|--------|-----------|
| 0:00–0:30 | Intro | "Caída y Recuperación. ¿Qué pasa cuando algo falla?" |
| 0:30–1:00 | Instancias vivas | Muestra 2 instancias de order-service en UP |
| 1:00–1:30 | Caída | `docker stop order-service-1`, instancia 1 → DOWN |
| 1:30–2:30 | Redirección | 4 peticiones, todas a `order-service-2:8083` |
| 2:30–3:00 | Recuperación | `docker start order-service-1`, instancia 1 vuelve → UP |
| 3:00–3:30 | Round-robin | Peticiones alternan: instancia 1 ↔ instancia 2 |
| 3:30–4:00 | Intro Replica | "Scenario 2: PostgreSQL REPLICA_1 cae" |
| 4:00–4:30 | Caída Replica | `docker stop postgres-replica1`, nodo → DOWN |
| 4:30–5:30 | Lecturas a REPLICA_2 | 4 peticiones, todas con `X-Database-Node: REPLICA_2` |
| 5:30–6:00 | Recuperación Replica | `docker start postgres-replica1`, REPLICA_1 UP |

---

## Intros del video event-driven (4 integrantes · 5 seg c/u)

Siguen el orden y los temas de `docs/plan/GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md`:

| Composición | Tramo | Tema |
|---|---|---|
| `IntroTramo1` | Integrante 1 | Arquitectura y Flujo Exitoso (P01) |
| `IntroTramo2` | Integrante 2 | Python, RabbitMQ y Compensación (P07, P02–P03) |
| `IntroTramo3` | Integrante 3 | Go, gRPC y Pact V4 (P09, P10) |
| `IntroTramo4` | Integrante 4 | Outbox, Idempotencia y DLQ (P08, P04/P06) |
| `IntrosEventDriven` | Las 4 seguidas | Render combinado de 20 s |

```bash
npm run build:intros-event-driven   # las 4 intros juntas
npm run build:intro-tramo1         # intro individual
```

El nombre del integrante es opcional: se define en `member` dentro de `EVENT_INTROS` (`src/MemberIntro.tsx`) cuando el equipo asigne los tramos.

---

## Personalizar

### Cambiar colores

En componentes (ej `InstanceStatus.tsx`):
```typescript
backgroundColor: inst.alive ? "#10b981" : "#ef4444", // Verde UP / Rojo DOWN
```

### Cambiar timing

En `andy-section.tsx`, los `if (frame >= X && frame < Y)` controlan qué se muestra en cada fotograma:
- 30 fps = 1 segundo = 30 fotogramas
- Para 2 segundos: `frame >= 60 && frame < 120`

### Agregar más escenas

Crea `src/sequences/[name].tsx` con estructura similar:
```typescript
export const MyScene: React.FC = () => {
  const frame = useCurrentFrame();
  if (frame < 300) return <Slide>...</Slide>;
  // ...
};
```

Luego en `Root.tsx`:
```typescript
<Sequence from={1800} durationInFrames={900}>
  <MyScene />
</Sequence>
```

---

## Skills mencionados (referencia)

Aunque el video está completo, estos skills pueden mejorar versiones futuras:
- **better-motion** → animaciones complejas, bezier curves, spring physics
- **impeccable / better-ui** → paletas de color, tipografía, estética Vercel/Linear

---

## Troubleshooting

| Problema | Solución |
|----------|----------|
| `Cannot find module 'remotion'` | `npm install` |
| FFmpeg missing | `brew install ffmpeg` (Mac) o `apt install ffmpeg` (Linux) |
| Port 3000 en uso | Remotion elige otro puerto automáticamente |
| Video muy lento | Usa `npm run build-fast` o reduce `--crf 28` en config |
