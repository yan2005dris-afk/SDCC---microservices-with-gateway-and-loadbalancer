# Plan PDD: Ampliar video Yandris con introducción visual (~1 min)

Status: progress

## Objetivo

Ampliar la composición Remotion `YandrisGrpcPact` de 2:00 a 3:00 minutos (5400 frames a 30 fps) añadiendo una introducción visual de 1:30 que explique qué es Fulfillment, cómo se comunica, cómo funciona gRPC y cómo leer `fulfillment.proto`, conservando las demostraciones P09 y P10 existentes. Sincronizar además el guion individual `docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md` con la nueva secuencia.

## Contexto

- `video-demo/src/SceneYandrisGrpcPact.tsx` contenía 3600 frames (2:00) con contrato/arquitectura, P09 y P10.
- La composición está registrada en `video-demo/src/index.tsx` y el script `build:yandris-grpc` en `video-demo/package.json`.
- El guion individual está en `docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md`.
- Precisión obligatoria: no afirmar que la Saga de `order-service` ya llama en vivo por gRPC a Fulfillment. La demo usa `grpcurl` como cliente gRPC y RabbitMQ como mecanismo de eventos; las terminales animadas mantienen `REFERENCIA · NO EN VIVO`.

## Alcance

1. **Nueva introducción (0:00–1:30, frames 0–2700)**:
   - **0:00–0:25 (frames 0–750) · ¿Qué es Fulfillment?** Microservicio en Go que prepara pedidos; ejemplo `ORD-123` con resultados `READY` o `FAILED` simulados.
   - **0:25–0:45 (frames 750–1350) · ¿Cómo se comunica?** Cliente → gRPC → Fulfillment → PostgreSQL; Fulfillment ↔ RabbitMQ para eventos. Order es dueño del pedido y Fulfillment guarda el resultado de preparación.
   - **0:45–1:10 (frames 1350–2100) · ¿Cómo funciona gRPC?** Solicitud y respuesta entre cliente y servidor Go; HTTP/2, Protobuf y contrato compartido.
   - **1:10–1:30 (frames 2100–2700) · Leer `fulfillment.proto`.** `PrepareOrder`, `GetPreparationStatus`, datos de entrada y estados de salida relacionados con `ORD-123`.
2. **Conservar las demos existentes** reubicadas: P09 1:30–2:15 (frames 2700–4050); P10 2:15–3:00 (frames 4050–5400).
3. Sincronizar el guion individual con la nueva secuencia, tiempos, cliente simulado y uso de `grpcurl`.
4. Registrar la composición con `durationInFrames={5400}`, `fps=30`, `1920x1080`, manteniendo `build:yandris-grpc`.
5. No modificar las demás composiciones ni el guion grupal.

## Criterios de aceptación (S1..S6)

- **S1** — Composición de 5400 frames; MP4 1920×1080, 30 fps y 5400 frames.
- **S2** — Las cuatro subescenas de introducción cubren ORD-123, READY/FAILED, diagrama de comunicación, gRPC HTTP/2 + Protobuf y lectura del proto.
- **S3** — Ningún texto del video afirma que la Saga llama en vivo por gRPC; `grpcurl` es el cliente de demo, RabbitMQ son eventos y las terminales indican `REFERENCIA · NO EN VIVO`.
- **S4** — El guion individual refleja la introducción, P09 y P10 con tiempos coherentes.
- **S5** — `npx tsc --noEmit` pasa y el render completo termina con exit 0.
- **S6** — Capturas PNG de escenas y transiciones revisadas sin solapes ni cortes.

## 8. Evidencia de verificación

- **Check S1-A — composición registrada**
  - spec IDs: S1
  - required: yes
  - state: passed
  - command: `npx remotion compositions src/index.tsx` (desde `video-demo/`)
  - exit code: 0
  - observed output: `YandrisGrpcPact 30 1920x1080 5400 (180.00 sec)`.

- **Check S1-B — metadatos del MP4 renderizado**
  - spec IDs: S1
  - required: yes
  - state: passed
  - command: `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of default=noprint_wrappers=1 out/yandris_grpc_pact_p09_p10.mp4` (desde `video-demo/`)
  - exit code: 0
  - observed output: `codec_name=h264`, `width=1920`, `height=1080`, `r_frame_rate=30/1`, `nb_frames=5400`, `duration=180.000000`, `size=5115803`.
  - output: [MP4 renderizado](../../video-demo/out/yandris_grpc_pact_p09_p10.mp4) (artefacto local ignorado por Git).

- **Check S2/S3/S4-A — contenido, precisión y sincronización**
  - spec IDs: S2, S3, S4
  - required: yes
  - state: passed
  - command: `cd .. && python3 -c 'from pathlib import Path; s=Path("video-demo/src/SceneYandrisGrpcPact.tsx").read_text(); i=Path("video-demo/src/index.tsx").read_text(); d=Path("docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md").read_text(); required=("ORD-123", "READY", "FAILED", "¿Qué es Fulfillment?", "¿Cómo se comunica?", "¿Cómo funciona gRPC?", "PrepareOrder", "GetPreparationStatus", "HTTP/2", "Protobuf", "RabbitMQ", "grpcurl", "REFERENCIA · NO EN VIVO", "no representa una llamada en vivo de la Saga", "frames 2700–4050", "frames 4050–5400"); assert all(x in s for x in required), [x for x in required if x not in s]; assert "durationInFrames={5400}" in i; assert all(x in d for x in ("0:00 – 0:25", "0:25 – 0:45", "0:45 – 1:10", "1:10 – 1:30", "1:30 – 2:15", "2:15 – 3:00", "grpcurl", "RabbitMQ", "no estamos demostrando una llamada en vivo de la Saga", "REFERENCIA · NO EN VIVO")); assert "P09 en vivo" not in d and "P10 en vivo" not in d; print("S2–S4 assertions passed: intro content and frame ranges, demo-only grpcurl/RabbitMQ reference constraints, six matching script windows; 5400-frame composition registration. No positive live-Saga claim found.")'`
  - exit code: 0
  - observed output: `S2–S4 assertions passed: intro content and frame ranges, demo-only grpcurl/RabbitMQ reference constraints, six matching script windows; 5400-frame composition registration. No positive live-Saga claim found.`

- **Check S4-A — guion grupal y formato del diff**
  - spec IDs: S4
  - required: yes
  - state: passed
  - command: `git diff --exit-code -- docs/plan/GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md && git diff --check`
  - exit code: 0
  - observed output: vacío; el guion grupal permanece sin cambios y no hay errores de whitespace.

- **Check S5-A — TypeScript**
  - spec IDs: S5
  - required: yes
  - state: passed
  - command: `npx tsc --noEmit` (desde `video-demo/`)
  - exit code: 0
  - observed output: vacío; sin errores de TypeScript.

- **Check S5-B — render completo**
  - spec IDs: S1, S5
  - required: yes
  - state: passed
  - command: `npm run build:yandris-grpc` (desde `video-demo/`)
  - exit code: 0
  - observed output: Remotion renderizó y codificó los 5400 frames H.264; MP4 de 5.1 MB en `video-demo/out/yandris_grpc_pact_p09_p10.mp4`.
  - output: [MP4 renderizado](../../video-demo/out/yandris_grpc_pact_p09_p10.mp4) (artefacto local ignorado por Git).

- **Check S6-A — capturas y revisión visual**
  - spec IDs: S2, S6
  - required: yes
  - state: passed
  - command: `mkdir -p ../pdd/progress/video-yandris-grpc-intro-expandida/frames && for spec in '375 fulfillment' '900 communication' '1650 grpc' '2400 proto' '2699 intro-end' '2700 p09-start' '4049 p09-end' '4050 p10-start' '5399 p10-end'; do frame=${spec%% *}; label=${spec#* }; npx remotion still src/index.tsx YandrisGrpcPact "../pdd/progress/video-yandris-grpc-intro-expandida/frames/frame-${frame}-${label}.png" --frame "$frame" --overwrite || exit $?; done` (desde `video-demo/`)
  - exit code: 0
  - observed output: 9/9 capturas terminaron con `Rendered 1/1`; revisión visual confirmó texto legible, ausencia de solapes/cortes y continuidad en ambos límites P09/P10.
  - outputs:
    - [Frame 375 — Fulfillment](video-yandris-grpc-intro-expandida/frames/frame-375-fulfillment.png)
    - [Frame 900 — comunicación](video-yandris-grpc-intro-expandida/frames/frame-900-communication.png)
    - [Frame 1650 — gRPC](video-yandris-grpc-intro-expandida/frames/frame-1650-grpc.png)
    - [Frame 2400 — proto](video-yandris-grpc-intro-expandida/frames/frame-2400-proto.png)
    - [Frame 2699 — fin de introducción](video-yandris-grpc-intro-expandida/frames/frame-2699-intro-end.png)
    - [Frame 2700 — inicio P09](video-yandris-grpc-intro-expandida/frames/frame-2700-p09-start.png)
    - [Frame 4049 — fin P09](video-yandris-grpc-intro-expandida/frames/frame-4049-p09-end.png)
    - [Frame 4050 — inicio P10](video-yandris-grpc-intro-expandida/frames/frame-4050-p10-start.png)
    - [Frame 5399 — fin P10](video-yandris-grpc-intro-expandida/frames/frame-5399-p10-end.png)

## Notas

- Se conserva la etiqueta `REFERENCIA · NO EN VIVO` en ambas terminales animadas; `grpcurl` se presenta como cliente de la demo, no como una llamada viva desde la Saga.
- Se mantienen intactas las demás composiciones y el guion grupal.