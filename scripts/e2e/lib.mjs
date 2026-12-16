import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, mkdirSync, readdirSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, "../..");

export const GATEWAY_URL = process.env.GATEWAY_URL ?? "http://localhost:8080";
export const FRONTEND_URL = process.env.FRONTEND_URL ?? "http://localhost:3000";
export const EVIDENCE_DIR = process.env.EVIDENCE_DIR ?? join(REPO_ROOT, "docs", "evidencias");
export const SCREENSHOT_DIR = join(EVIDENCE_DIR, "screenshots");

let activeEvidenceFile = null;

/** Crea (truncando) un archivo de evidencia y devuelve su logger. */
export function evidence(name) {
  const file = join(EVIDENCE_DIR, name);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, `# ${name}\n# Ejecutado: ${new Date().toISOString()}\n\n`);
  activeEvidenceFile = file;
  return {
    file,
    log(line) {
      const stamped = `[${new Date().toISOString()}] ${line}`;
      console.log(stamped);
      appendFileSync(file, stamped + "\n");
    },
  };
}

/** Ruta de una captura de pantalla dentro de docs/evidencias/screenshots. */
export function screenshotPath(name) {
  mkdirSync(SCREENSHOT_DIR, { recursive: true });
  return join(SCREENSHOT_DIR, name);
}

/** Aserción con salida uniforme; lanza si falla para abortar el script. */
export function assert(condition, message) {
  const line = condition ? `  [OK]   ${message}` : `  [FAIL] ${message}`;
  console.log(line);
  if (activeEvidenceFile) appendFileSync(activeEvidenceFile, line + "\n");
  if (!condition) throw new Error(message);
}

/** Llama al gateway y devuelve estado, cuerpo parseado y cabeceras. */
export async function api(path, init = {}) {
  const response = await fetch(`${GATEWAY_URL}${path}`, {
    ...init,
    headers: { "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  const text = await response.text();
  let body = text;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    // Respuesta no JSON (texto de nginx o del gateway).
  }
  return { status: response.status, body, headers: response.headers, text };
}

/** Crea un pedido por el gateway. */
export function createOrder(payload, idempotencyKey) {
  return api("/api/orders", {
    method: "POST",
    headers: idempotencyKey ? { "Idempotency-Key": idempotencyKey } : {},
    body: JSON.stringify(payload),
  });
}

/** Consulta la Saga de un pedido. */
export function getSaga(orderNumber) {
  return api(`/api/orders/${encodeURIComponent(orderNumber)}/saga`);
}

/** Abre un stream SSE por el gateway y entrega los eventos parseados. */
export function openSse(path, { lastEventId, onEvent, onOpen } = {}) {
  const controller = new AbortController();
  const headers = { Accept: "text/event-stream" };
  if (lastEventId !== undefined && lastEventId !== null) {
    headers["Last-Event-ID"] = String(lastEventId);
  }

  const done = (async () => {
    const response = await fetch(`${GATEWAY_URL}${path}`, {
      headers,
      signal: controller.signal,
    });
    if (!response.ok || !response.body) {
      throw new Error(`SSE HTTP ${response.status}`);
    }
    onOpen?.();
    const reader = response.body.getReader();
    const decoder = new TextDecoder();
    let buffer = "";
    try {
      while (true) {
        const { value, done: finished } = await reader.read();
        if (finished) break;
        buffer += decoder.decode(value, { stream: true });
        let index;
        while ((index = buffer.indexOf("\n\n")) >= 0) {
          const frame = buffer.slice(0, index);
          buffer = buffer.slice(index + 2);
          const event = parseFrame(frame);
          if (event) onEvent?.(event);
        }
      }
    } catch (error) {
      if (!controller.signal.aborted) throw error;
    }
  })();

  return { close: () => controller.abort(), done };
}

function parseFrame(frame) {
  let event = "message";
  let id;
  const data = [];
  for (const line of frame.split("\n")) {
    if (line.startsWith(":")) continue;
    if (line.startsWith("event:")) event = line.slice(6).trim();
    else if (line.startsWith("id:")) id = line.slice(3).trim();
    else if (line.startsWith("data:")) data.push(line.slice(5).trim());
  }
  if (data.length === 0 && id === undefined) return null;
  const raw = data.join("\n");
  let parsed = raw;
  try {
    parsed = JSON.parse(raw);
  } catch {
    // data no JSON (por ejemplo, un comentario de heartbeat no llega aquí).
  }
  return { event, id, data: parsed, raw };
}

/** Espera a que una condición asíncrona devuelva un valor verdadero. */
export async function waitFor(predicate, { timeoutMs = 30000, intervalMs = 500, label = "condición" } = {}) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const value = await predicate();
    if (value) return value;
    await new Promise((resolve) => setTimeout(resolve, intervalMs));
  }
  throw new Error(`Timeout esperando ${label}`);
}

/** Ejecuta un comando en el host (docker/psql) y devuelve stdout. */
export function run(command, args) {
  return execFileSync(command, args, { encoding: "utf8" }).trim();
}

/** Consulta SQL contra el PostgreSQL primario del stack. */
export function sql(database, query) {
  const user = process.env.POSTGRES_USER ?? "admin";
  return run("docker", [
    "exec",
    "postgres-primary",
    "psql",
    "-U",
    user,
    "-d",
    database,
    "-tAc",
    query,
  ]);
}

/** Lanza Chromium: primero el navegador instalado para Playwright y, si no coincide, el cacheado. */
export async function launchBrowser(chromium) {
  try {
    return await chromium.launch();
  } catch {
    const cache = join(homedir(), ".cache", "ms-playwright");
    const candidate = existsSync(cache)
      ? readdirSync(cache)
          .filter((name) => name.startsWith("chromium-"))
          .sort()
          .at(-1)
      : null;
    const executablePath = candidate
      ? join(cache, candidate, "chrome-linux64", "chrome")
      : process.env.CHROMIUM_PATH;
    if (!executablePath || !existsSync(executablePath)) {
      throw new Error(
        "Chromium no disponible: ejecuta `npx playwright install chromium` o define CHROMIUM_PATH",
      );
    }
    return await chromium.launch({ executablePath });
  }
}

/** Espera corta reutilizable. */
export function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
