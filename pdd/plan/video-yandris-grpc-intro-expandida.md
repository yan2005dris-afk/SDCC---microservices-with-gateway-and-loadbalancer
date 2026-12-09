# Plan PDD: Ampliar video Yandris con introducción visual (~1 min)

Status: plan

## Objetivo
Ampliar la composición Remotion `YandrisGrpcPact` de 2:00 a 3:00 minutos (5400 frames a 30 fps) añadiendo una introducción visual de ~1:30 que explique qué es Fulfillment, cómo se comunica, cómo funciona gRPC y cómo leer `fulfillment.proto`, conservando las demostraciones P09 y P10 existentes. Sincronizar además el guion individual `docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md` con la nueva secuencia.

## Contexto
- `video-demo/src/SceneYandrisGrpcPact.tsx` dura 3600 frames (2:00) y ya contiene 3 actos: contrato/arquitectura, P09 y P10.
- La composición está registrada en `video-demo/src/index.tsx` y el script `build:yandris-grpc` en `video-demo/package.json`.
- El guion individual está en `docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md`.
- Precisión obligatoria: **no afirmar que la Saga de order-service ya llama en vivo por gRPC a Fulfillment**. La demo usa `grpcurl` como cliente gRPC y RabbitMQ como mecanismo de eventos; las terminales animadas mantienen la etiqueta `REFERENCIA · NO EN VIVO`.

## Alcance

1. **Nueva introducción (0:00–1:30, frames 0–2700)** en `SceneYandrisGrpcPact`:
   - **0:00–0:25 (frames 0–750) · ¿Qué es Fulfillment?** Presentar el microservicio en Go: prepara pedidos. Ejemplo simple con `ORD-123` y resultado `READY` o `FAILED` (simulado).
   - **0:25–0:45 (frames 750–1350) · ¿Cómo se comunica?** Diagrama animado: cliente → gRPC → Fulfillment → PostgreSQL; Fulfillment ↔ RabbitMQ para eventos. Explicar que Order es dueño del pedido y Fulfillment guarda su resultado de preparación.
   - **0:45–1:10 (frames 1350–2100) · ¿Cómo funciona gRPC?** Solicitud y respuesta entre cliente y servidor Go; HTTP/2, Protobuf y contrato compartido.
   - **1:10–1:30 (frames 2100–2700) · Leer `fulfillment.proto`.** Resaltar `PrepareOrder`, `GetPreparationStatus`, datos de entrada y estados de salida, relacionándolos con `ORD-123`.
2. **Conservar las demos existentes** reubicadas:
   - P09: 1:30–2:15 (frames 2700–4050).
   - P10: 2:15–3:00 (frames 4050–5400).
3. **Sincronizar el guion individual** con la nueva secuencia y tiempos, incluyendo la salvedad del cliente simulado y el uso de `grpcurl`.
4. **Registrar la composición** con `durationInFrames={5400}`, `fps=30`, `1920x1080`, manteniendo el script `build:yandris-grpc`.
5. **No modificar** las demás composiciones del video (`GinoLoadBalancer`, `GinoAudioCompleto`, `AllisonTransactions`, `AndyFailover`, `Intro`, `Outro`) ni el guion grupal.

## Criterios de aceptación (S1..S6)

- **S1** — `SceneYandrisGrpcPact` dura 5400 frames (3:00) y el MP4 renderizado conserva 1920×1080, 30 fps y 5400 frames.
- **S2** — La introducción cubre las 4 sub-escenas con los textos y frames indicados (ORD-123, READY/FAILED, diagrama de comunicación, gRPC HTTP/2+Protobuf, lectura del proto).
- **S3** — Ningún texto del video afirma que la Saga llama en vivo por gRPC; `grpcurl` aparece como cliente de la demo y RabbitMQ como eventos; las terminales animadas conservan `REFERENCIA · NO EN VIVO`.
- **S4** — El guion individual refleja la nueva secuencia (introducción + P09 + P10) con tiempos coherentes con la composición.
- **S5** — `npx tsc --noEmit` pasa y el render completo termina con exit 0.
- **S6** — Revisión visual de frames clave de las nuevas escenas y de las transiciones hacia P09 y P10 (capturas PNG) sin solapes ni cortes.

## 8. Evidencia de verificación

*(Se completa durante la implementación.)*

- **S1** — estado: pendiente.
- **S2** — estado: pendiente.
- **S3** — estado: pendiente.
- **S4** — estado: pendiente.
- **S5** — estado: pendiente.
- **S6** — estado: pendiente.

## Notas
- Mantener el estilo visual de `SceneGinoLoadBalancer` / `VideoGinoFull` y el componente compartido `TerminalWindow`.
- La composición se renderiza con `npm run build:yandris-grpc`; el MP4 va a `video-demo/out/yandris_grpc_pact_p09_p10.mp4`.
- Si el render completo tarda demasiado, verificar primero con `npx remotion still` en los frames clave y luego el render final.
