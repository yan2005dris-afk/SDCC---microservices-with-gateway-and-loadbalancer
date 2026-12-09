# Plan PDD: Video Yandris con salidas reales de gRPC

Status: progress

## Objetivo
Actualizar la composición Remotion `YandrisGrpcPact` para que las terminales de P09/P10 muestren **salidas reales capturadas** del sistema integrado (ya no un `order-service` simulado) y corregir la narrativa que afirmaba que la Saga no llamaba por gRPC. La integración real `order-service` → `fulfillment-service` está mergeada en `develop` (PR #44, commit `6df2cf2`).

## Contexto
- `video-demo/src/SceneYandrisGrpcPact.tsx` define `act2Lines` (P09) y `act3Lines` (P10) con texto fijo e IDs inventados (`ORD-P09-001`, `ful-550e8400…`).
- El rótulo actual de las terminales es `REFERENCIA · NO EN VIVO`, y el guion individual afirma que no se demuestra una llamada en vivo de la Saga.
- Ahora `order-service` usa el cliente gRPC real con reconciliación, el health de fulfillment reporta `SERVING`, y el smoke test ya demuestra orden confirmada + fila en `fulfillment_db` + compensación con el servicio caído.
- La captura se hace contra el stack local de `docker compose` (Gateway en `:8080`, fulfillment gRPC en `:9090`).

## Alcance

1. **Captura reproducible**: script `scripts/capture-yandris-grpc-demo.sh` que levanta (si hace falta) el stack y registra en `docs/evidencias/yandris-grpc-real-outputs.log` la salida exacta de:
   - orden por el Gateway (`POST /api/orders`) con código HTTP y cuerpo;
   - `grpcurl` `PrepareOrder` repetido con el mismo `order_number` (idempotencia);
   - `grpcurl` `GetPreparationStatus`;
   - consulta `psql` a `fulfillment_db`;
   - `grpcurl` `grpc.health.v1.Health/Check` (`SERVING`);
   - caída de `fulfillment-service`: intento `PrepareOrder` con error de transporte y orden rechazada (`CANCELLED` / saga `COMPENSATED`) sin fila falsa;
   - reinicio: health `SERVING` y nueva orden `CONFIRMED` con fila `READY`.
   El script debe restaurar el servicio al salir (trap), igual que el smoke test.
2. **Datos reales en la escena**: reemplazar `act2Lines` y `act3Lines` por las líneas capturadas (mismos IDs, estados y mensajes), recortadas al ancho de la terminal. Nada inventado.
3. **Narrativa veraz**: sustituir las afirmaciones "la Saga no llama en vivo" por la realidad actual (integración gRPC real) y cambiar el rótulo a `SALIDA REAL CAPTURADA · NO EN VIVO` (la animación no es reproducción en vivo). Mantener `grpcurl` como cliente de demostración y `RabbitMQ` para eventos.
4. **Guion individual**: actualizar `docs/plan/GUION_VIDEO_YANDRIS_EVENT_DRIVEN.md` con la nueva narrativa y las capturas reales.
5. **No modificar** las demás composiciones (`GinoLoadBalancer`, `GinoAudioCompleto`, `AllisonTransactions`, `AndyFailover`, `Intro`, `Outro`) ni el guion grupal.

## Criterios de aceptación (S1..S6)

- **S1** — `docs/evidencias/yandris-grpc-real-outputs.log` contiene las 7 capturas listadas, con comandos y salidas reales, y el servicio queda healthy al terminar.
- **S2** — `act2Lines`/`act3Lines` usan exclusivamente IDs y estados presentes en la evidencia (orden gateada, `fulfillment_id` real, fila `READY`, error `Unavailable`, `CANCELLED`/`COMPENSATED`, `SERVING`).
- **S3** — Ningún texto de la escena afirma que la Saga no llama por gRPC; el rótulo es `SALIDA REAL CAPTURADA · NO EN VIVO` y se aclara que la animación no es en vivo.
- **S4** — El guion individual refleja la integración real y las capturas; no queda ninguna afirmación de "cliente genérico" o "no en vivo desde la Saga" desactualizada.
- **S5** — `npx tsc --noEmit` pasa y el render completo (`npm run build:yandris-grpc`) termina con exit 0 con 5400 frames a 1920×1080 · 30 fps.
- **S6** — Revisión visual de frames clave (intro, transiciones 2699/2700 y 4049/4050, fin 5399) sin solapes ni cortes; el guion grupal y las demás composiciones permanecen sin cambios (`git diff --exit-code`).

## 8. Evidencia de verificación

- **S1** — estado: `passed`. Comando: `./scripts/capture-yandris-grpc-demo.sh` (exit 0). Salida: `docs/evidencias/yandris-grpc-real-outputs.log` con las 7 capturas (stack, orden CONFIRMED, PrepareOrder + reintento idempotente, GetPreparationStatus, psql, health SERVING, caída con HTTP 422 + CANCELLED/COMPENSATED + 0 filas, reinicio SERVING y nueva orden CONFIRMED); `fulfillment-service` termina `healthy`.
- **S2** — estado: `passed`. Assertion sobre la escena: contiene `ORD-FCF06879AAD8`, `be960cf8-9f57-4763-a546-8f3849f87562`, `HTTP 201 · CONFIRMED`, `HTTP 422 · Pedido compensado (COMPENSATED)`, `CANCELLED | COMPENSATED` y `connection refused · Unavailable`; los dos últimos existen también en el log de captura.
- **S3** — estado: `passed`. Assertion: no quedan `REFERENCIA · NO EN VIVO` ni las afirmaciones "no estamos demostrando una llamada en vivo de la Saga a Fulfillment" / "no es una integración en vivo desde `order-service`"; la escena dice `SALIDA REAL CAPTURADA · NO EN VIVO` y "ya integra este cliente gRPC".
- **S4** — estado: `passed`. El guion conserva las seis ventanas `0:00 – 0:25` … `2:15 – 3:00`, menciona `SALIDA REAL CAPTURADA` y los identificadores reales; `git diff --exit-code -- docs/plan/GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md` sin cambios y `git diff --check` limpio.
- **S5** — estado: `passed`. `npx tsc --noEmit` exit 0 (sin salida). `npm run build:yandris-grpc` exit 0: `Rendered 5399/5400` y `Encoded 5400/5400`, MP4 de 5.2 MB. `ffprobe` del MP4: `codec_name=h264`, `width=1920`, `height=1080`, `r_frame_rate=30/1`, `nb_frames=5400`, `duration=180.000000`, `size=5224749`.
- **S6** — estado: `inconclusive` (revisión visual humana pendiente). Generados `pdd/progress/video-yandris-real-outputs/frames/frame-{92,110,140,175}s.png` desde el MP4. Verificación estructural: los límites de acto son exactos y excluyentes (`frame < 2700 ? 1 : frame < 4050 ? 2 : 3`) y el guion grupal no cambió (`git diff --exit-code` exit 0). La valoración visual de los frames queda para el humano.

## Notas
- Ejecución directa con el orquestador (opción elegida por el humano); no se delega.
- La captura debe correr con el stack real; si un puerto está ocupado, detener el stack previo (`docker compose down`) antes de capturar.
- Mantener el estilo visual existente (`TerminalWindow`, paleta de `SceneYandrisGrpcPact`).
- El MP4 final va a `video-demo/out/yandris_grpc_pact_p09_p10.mp4` (ignorado por Git).
