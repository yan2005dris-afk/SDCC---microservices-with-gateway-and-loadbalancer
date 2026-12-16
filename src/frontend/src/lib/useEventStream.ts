import { useEffect, useRef, useState } from "react";

/** Estado de la conexión SSE. */
export type StreamStatus = "connecting" | "open" | "reconnecting" | "closed";

/** Manejadores del stream; `events` mapea el nombre del evento a su consumidor. */
export type StreamHandlers = {
  onOpen?: () => void;
  onError?: (status: StreamStatus) => void;
  onEnd?: () => void;
  events?: Record<string, (data: unknown) => void>;
};

/**
 * Suscribe a un stream SSE usando `EventSource` nativo.
 *
 * El navegador reconecta solo y reenvía `Last-Event-ID`, por lo que el servidor
 * puede reproducir lo perdido. Al abrir o cerrar la conexión se avisa al
 * consumidor para que re-sincronice el estado persistido por REST.
 */
export function useEventStream(url: string | null, handlers: StreamHandlers): StreamStatus {
  const [status, setStatus] = useState<StreamStatus>("closed");
  const handlersRef = useRef(handlers);

  useEffect(() => {
    handlersRef.current = handlers;
  });

  useEffect(() => {
    if (!url) {
      setStatus("closed");
      return;
    }

    const source = new EventSource(url);
    setStatus("connecting");

    source.onopen = () => {
      setStatus("open");
      handlersRef.current.onOpen?.();
    };
    source.onerror = () => {
      const next: StreamStatus =
        source.readyState === EventSource.CLOSED ? "closed" : "reconnecting";
      setStatus(next);
      handlersRef.current.onError?.(next);
    };

    const listeners = Object.keys(handlersRef.current.events ?? {}).map((name) => {
      const listener = (event: MessageEvent<string>) => {
        const handler = handlersRef.current.events?.[name];
        if (!handler) return;
        try {
          handler(JSON.parse(event.data) as unknown);
        } catch {
          // Un evento sin JSON válido no debe romper el stream.
        }
      };
      source.addEventListener(name, listener as EventListener);
      return { name, listener };
    });

    source.addEventListener("end", () => {
      handlersRef.current.onEnd?.();
      source.close();
      setStatus("closed");
    });

    return () => {
      for (const { name, listener } of listeners) {
        source.removeEventListener(name, listener as EventListener);
      }
      source.close();
    };
  }, [url]);

  return status;
}
