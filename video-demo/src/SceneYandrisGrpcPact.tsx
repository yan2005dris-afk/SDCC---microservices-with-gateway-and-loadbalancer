import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { TerminalWindow } from "./TerminalWindow";

type TerminalLine = {
  at: number;
  text: string;
  color?: string;
  dim?: boolean;
};

const colors = {
  background: "#070b12",
  panel: "rgba(15, 23, 42, 0.88)",
  border: "rgba(56, 189, 248, 0.24)",
  blue: "#38bdf8",
  muted: "#94a3b8",
  green: "#34d399",
  amber: "#fbbf24",
  red: "#fb7185",
  purple: "#c084fc",
};

const act2Lines: TerminalLine[] = [
  { at: 0, text: `$ grpcurl -plaintext -d '{"order_number":"ORD-P09-001",`, color: colors.blue },
  { at: 80, text: `  "items":[{"product_code":"SKU-001","quantity":2}]}'`, dim: true },
  { at: 145, text: "  localhost:9090 sdcc.fulfillment.v1.FulfillmentService/PrepareOrder", dim: true },
  { at: 245, text: "{ fulfillment_id: \"ful-550e8400…\", status: PREPARATION_STATUS_READY }", color: colors.green },
  { at: 390, text: "$ grpcurl …/FulfillmentService/PrepareOrder  # mismo order_number", color: colors.blue },
  { at: 510, text: "↳ idempotente: fulfillment_id sin cambios · 1 fila", color: colors.green },
  { at: 665, text: "$ grpcurl …/FulfillmentService/GetPreparationStatus", color: colors.blue },
  { at: 785, text: "{ order_number: \"ORD-P09-001\", status: PREPARATION_STATUS_READY }", color: colors.green },
  { at: 930, text: "$ psql -d fulfillment_db -c 'SELECT order_number,status FROM fulfillments;'", color: colors.blue },
  { at: 1060, text: "ORD-P09-001 | READY", color: colors.green },
  { at: 1160, text: "$ go test -v ./...  # Pact Message V4", color: colors.blue },
  { at: 1240, text: "--- PASS: TestPactConsumerPaymentAuthorized", color: colors.green },
  { at: 1270, text: "--- PASS: TestPactConsumerFulfillmentRequested", color: colors.green },
  { at: 1300, text: "--- PASS: TestPactConsumerOrderServiceFulfillmentResults", color: colors.green },
  { at: 1330, text: "--- PASS: TestPactProviderFulfillmentMessages", color: colors.green },
];

const act3Lines: TerminalLine[] = [
  { at: 0, text: "$ docker compose stop fulfillment-service", color: colors.blue },
  { at: 125, text: "✔ Container fulfillment-service Stopped", color: colors.amber },
  { at: 275, text: "$ grpcurl -max-time 1 -plaintext localhost:9090 …/PrepareOrder", color: colors.blue },
  { at: 410, text: "ERROR: code = Unavailable · connection refused", color: colors.red },
  { at: 560, text: "DeadlineExceeded si vence el plazo · nunca se informa READY", color: colors.red },
  { at: 700, text: "↳ no false READY · caller can retry with the same order_number", color: colors.amber },
  { at: 860, text: "$ docker compose start fulfillment-service", color: colors.blue },
  { at: 1010, text: "✔ Container fulfillment-service Started", color: colors.green },
  { at: 1160, text: "$ grpcurl -plaintext localhost:9090 grpc.health.v1.Health/Check", color: colors.blue },
  { at: 1310, text: "{ status: SERVING }  ✓ recovered", color: colors.green },
];

const panelStyle: React.CSSProperties = {
  background: colors.panel,
  border: `1px solid ${colors.border}`,
  borderRadius: 18,
  padding: 22,
  boxShadow: "0 20px 40px rgba(0,0,0,0.42)",
  backdropFilter: "blur(12px)",
  minWidth: 0,
};

const eyebrowStyle: React.CSSProperties = {
  color: colors.blue,
  fontSize: 13,
  fontWeight: 800,
  letterSpacing: "0.08em",
  textTransform: "uppercase",
};

const codeStyle: React.CSSProperties = {
  fontFamily: "'SFMono-Regular', Consolas, 'Liberation Mono', monospace",
};

const terminalLines = (lines: TerminalLine[], frame: number) => lines.filter((line) => frame >= line.at);

const Terminal: React.FC<{ title: string; lines: TerminalLine[]; frame: number; outage?: boolean }> = ({
  title,
  lines,
  frame,
  outage = false,
}) => {
  const visible = terminalLines(lines, frame).slice(-11);
  return (
    <TerminalWindow
      title={title}
      titlePlacement="left"
      lightSize={9}
      titleStyle={{ ...codeStyle, color: "#cbd5e1", fontSize: 13 }}
      rightContent={
        <span style={{ color: outage ? colors.red : colors.green, fontSize: 12, fontWeight: 800 }}>
          REFERENCIA · NO EN VIVO
        </span>
      }
      headerStyle={{
        padding: "15px 20px",
        borderBottom: "1px solid rgba(255,255,255,0.08)",
        background: "rgba(2, 6, 23, 0.58)",
        marginBottom: 0,
      }}
      style={{
        ...panelStyle,
        padding: 0,
        overflow: "hidden",
        borderColor: outage ? "rgba(251, 113, 133, 0.38)" : colors.border,
        height: "100%",
        display: "flex",
        flexDirection: "column",
      }}
    >
      <div style={{ ...codeStyle, padding: "18px 22px", display: "flex", flexDirection: "column", gap: 12, flex: 1 }}>
        {visible.map((line, index) => (
          <div
            key={`${line.at}-${line.text}`}
            style={{
              color: line.color || "#e2e8f0",
              opacity: line.dim ? 0.68 : 1,
              fontSize: 15,
              lineHeight: 1.35,
              whiteSpace: "nowrap",
              overflow: "hidden",
              textOverflow: "ellipsis",
              transform: `translateY(${interpolate(frame - line.at, [0, 12], [8, 0], { extrapolateRight: "clamp" })}px)`,
            }}
          >
            {line.text}
          </div>
        ))}
        {visible.length === 0 && <div style={{ color: colors.muted, fontSize: 15 }}>Esperando inicio de la prueba…</div>}
      </div>
      <div
        style={{
          padding: "10px 20px",
          borderTop: "1px solid rgba(255,255,255,0.07)",
          color: "#64748b",
          fontSize: 11,
          ...codeStyle,
        }}
      >
        salida de referencia · animación explicativa, no captura de una ejecución en vivo
      </div>
    </TerminalWindow>
  );
};

const Label: React.FC<{ children: React.ReactNode; color?: string }> = ({ children, color = colors.muted }) => (
  <span
    style={{
      display: "inline-flex",
      alignItems: "center",
      padding: "6px 10px",
      borderRadius: 999,
      background: "rgba(148, 163, 184, 0.1)",
      border: "1px solid rgba(148, 163, 184, 0.16)",
      color,
      fontSize: 12,
      fontWeight: 700,
    }}
  >
    {children}
  </span>
);

const SectionTitle: React.FC<{ title: string; detail?: string }> = ({ title, detail }) => (
  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 18 }}>
    <span style={{ ...eyebrowStyle, fontSize: 12 }}>{title}</span>
    {detail && <span style={{ color: colors.muted, fontSize: 11 }}>{detail}</span>}
  </div>
);

const ArchitectureTree: React.FC<{ active?: string }> = ({ active = "all" }) => {
  const modules = [
    { name: "domain", desc: "entidades · invariantes", color: colors.purple },
    { name: "ports", desc: "interfaces del dominio", color: colors.blue },
    { name: "app", desc: "casos de uso", color: colors.amber },
    { name: "adapters/grpc", desc: "RPC + health check", color: colors.green },
    { name: "adapters/postgres", desc: "repositorio SQL", color: colors.blue },
    { name: "adapters/rabbitmq", desc: "eventos + outbox", color: colors.purple },
  ];
  return (
    <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 9 }}>
      {modules.map((module, index) => {
        const isActive = active === "all" || active === module.name || (active === "p09" && index > 0) || (active === "p10" && index === 3);
        return (
          <div
            key={module.name}
            style={{
              padding: "12px 13px",
              borderRadius: 10,
              background: isActive ? `${module.color}18` : "rgba(15, 23, 42, 0.55)",
              border: `1px solid ${isActive ? `${module.color}70` : "rgba(148, 163, 184, 0.14)"}`,
              opacity: isActive ? 1 : 0.55,
            }}
          >
            <div style={{ ...codeStyle, color: module.color, fontSize: 13, fontWeight: 800 }}>{module.name}/</div>
            <div style={{ color: "#cbd5e1", fontSize: 11, marginTop: 4 }}>{module.desc}</div>
          </div>
        );
      })}
    </div>
  );
};

const ActOne: React.FC<{ frame: number }> = ({ frame }) => {
  const activeLayer = frame < 220 ? "domain" : frame < 450 ? "ports" : frame < 650 ? "adapters/grpc" : "adapters/postgres";
  return (
  <div style={{ display: "grid", gridTemplateColumns: "1.05fr 0.95fr", gap: 22, height: 650 }}>
    <section style={{ ...panelStyle, display: "flex", flexDirection: "column" }}>
      <SectionTitle title="Contrato · fulfillment.proto" detail="sdcc.fulfillment.v1" />
      <div style={{ ...codeStyle, padding: 18, background: "rgba(2, 6, 23, 0.65)", borderRadius: 12, color: "#cbd5e1", fontSize: 16, lineHeight: 1.75, flex: 1 }}>
        <div><span style={{ color: colors.purple }}>service</span> FulfillmentService {'{'}</div>
        <div style={{ paddingLeft: 22 }}><span style={{ color: colors.blue }}>rpc</span> PrepareOrder(PrepareOrderRequest)</div>
        <div style={{ paddingLeft: 22, color: colors.muted }}>returns (PrepareOrderResponse);</div>
        <div style={{ paddingLeft: 22 }}><span style={{ color: colors.blue }}>rpc</span> GetPreparationStatus(GetPreparationStatusRequest)</div>
        <div style={{ paddingLeft: 22, color: colors.muted }}>returns (PrepareOrderResponse);</div>
        <div>{'}'}</div>
        <div style={{ marginTop: 20, color: colors.muted }}>enum PreparationStatus {'{'}</div>
        <div style={{ paddingLeft: 22, color: colors.green }}>PREPARATION_STATUS_READY = 2;</div>
        <div style={{ color: colors.muted }}>{'}'}</div>
      </div>
      <div style={{ display: "flex", gap: 9, marginTop: 16, flexWrap: "wrap" }}>
        <Label color={colors.blue}>HTTP/2</Label><Label color={colors.purple}>Protobuf</Label><Label color={colors.amber}>Deadlines</Label>
      </div>
      <p style={{ color: colors.muted, fontSize: 13, margin: "14px 0 0", lineHeight: 1.5 }}>
        Contrato tipado y llamadas con deadline: el cliente puede detectar una dependencia lenta sin asumir un éxito.
      </p>
    </section>

    <section style={{ ...panelStyle, display: "flex", flexDirection: "column" }}>
      <SectionTitle title="Go · arquitectura hexagonal" detail="fulfillment-service" />
      <div style={{ display: "flex", gap: 12, alignItems: "center", marginBottom: 18 }}>
        <div style={{ ...codeStyle, padding: "10px 13px", borderRadius: 10, background: "rgba(56, 189, 248, 0.1)", color: colors.blue, fontWeight: 800, fontSize: 13 }}>
          cmd/server
        </div>
        <span style={{ color: colors.muted }}>→</span>
        <div style={{ ...codeStyle, padding: "10px 13px", borderRadius: 10, background: "rgba(192, 132, 252, 0.1)", color: colors.purple, fontWeight: 800, fontSize: 13 }}>
          fulfillment
        </div>
      </div>
      <ArchitectureTree active={activeLayer} />
      <div style={{ marginTop: "auto", paddingTop: 18 }}>
        <div style={{ border: "1px solid rgba(52, 211, 153, 0.45)", background: "rgba(16, 185, 129, 0.1)", borderRadius: 12, padding: "15px 17px", display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <div>
            <div style={{ color: colors.green, fontSize: 12, fontWeight: 800, letterSpacing: "0.06em" }}>PERSISTENCIA DEDICADA</div>
            <div style={{ ...codeStyle, color: "#e2e8f0", fontSize: 19, fontWeight: 800, marginTop: 5 }}>fulfillment_db</div>
          </div>
          <div style={{ ...codeStyle, color: colors.muted, fontSize: 12, textAlign: "right" }}>PostgreSQL<br />fulfillments + outbox</div>
        </div>
      </div>
    </section>
  </div>
  );
};

const ActTwo: React.FC<{ frame: number }> = ({ frame }) => (
  <div style={{ display: "grid", gridTemplateColumns: "0.82fr 1.18fr", gap: 22, height: 650 }}>
    <section style={{ ...panelStyle, display: "flex", flexDirection: "column" }}>
      <SectionTitle title="P09 · preparación idempotente" detail="frames 900–2250" />
      <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
        {[
          ["01", "PrepareOrder", "order_number = ORD-P09-001", colors.blue],
          ["02", "Retry", "mismo fulfillment_id", colors.green],
          ["03", "GetPreparationStatus", "PREPARATION_STATUS_READY", colors.purple],
          ["04", "PostgreSQL", "fulfillment_db · READY", colors.amber],
        ].map(([number, title, detail, color]) => (
          <div key={number} style={{ display: "grid", gridTemplateColumns: "36px 1fr", gap: 12, alignItems: "center", padding: "12px 13px", borderRadius: 11, background: "rgba(2, 6, 23, 0.48)", border: "1px solid rgba(148, 163, 184, 0.12)" }}>
            <span style={{ ...codeStyle, color, fontSize: 14, fontWeight: 800 }}>{number}</span>
            <div>
              <div style={{ color, fontSize: 13, fontWeight: 800 }}>{title}</div>
              <div style={{ ...codeStyle, color: "#cbd5e1", fontSize: 11, marginTop: 3 }}>{detail}</div>
            </div>
          </div>
        ))}
      </div>
      <div style={{ marginTop: 17, padding: 15, borderRadius: 12, border: "1px solid rgba(52, 211, 153, 0.35)", background: "rgba(16, 185, 129, 0.08)" }}>
        <div style={{ color: colors.green, fontSize: 12, fontWeight: 800 }}>PACT V4 · MESSAGE CONTRACTS</div>
        <div style={{ color: "#cbd5e1", fontSize: 12, lineHeight: 1.55, marginTop: 6 }}>
          Consumer y provider verifican los mensajes de fulfillment completed/failed.
        </div>
      </div>
      <div style={{ marginTop: "auto", paddingTop: 16 }}>
        <ArchitectureTree active="p09" />
      </div>
    </section>
    <Terminal title="yandris@sdcc: ~/fulfillment-service" lines={act2Lines} frame={frame} />
  </div>
);

const ActThree: React.FC<{ frame: number }> = ({ frame }) => {
  const isOffline = frame >= 125 && frame < 860;
  const isStarting = frame >= 860 && frame < 1310;
  const isRestored = frame >= 1310;
  return (
    <div style={{ display: "grid", gridTemplateColumns: "0.88fr 1.12fr", gap: 22, height: 650 }}>
      <section style={{ ...panelStyle, display: "flex", flexDirection: "column" }}>
        <SectionTitle title="P10 · fallo y recuperación" detail="frames 2250–3600" />
        <div style={{ borderRadius: 14, padding: 18, background: isOffline ? "rgba(244, 63, 94, 0.11)" : "rgba(2, 6, 23, 0.45)", border: `1px solid ${isOffline ? "rgba(251, 113, 133, 0.58)" : "rgba(148, 163, 184, 0.18)"}` }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
            <span style={{ color: "#e2e8f0", fontSize: 14, fontWeight: 800 }}>gRPC client</span>
            <span style={{ color: colors.muted }}>→</span>
            <span style={{ color: isOffline ? colors.red : isRestored ? colors.green : colors.amber, fontSize: 14, fontWeight: 800 }}>
              {isOffline ? "service offline" : isRestored ? "fulfillment-service" : isStarting ? "service starting" : "service stopping"}
            </span>
          </div>
          <div style={{ height: 3, marginTop: 16, borderRadius: 99, background: isOffline ? colors.red : isRestored ? colors.green : colors.amber, opacity: 0.8 }} />
          <div style={{ display: "flex", justifyContent: "space-between", marginTop: 9, color: colors.muted, fontSize: 11 }}>
            <span>deadline: 1s</span><span>{isOffline ? "Unavailable / DeadlineExceeded" : isRestored ? "health: SERVING" : isStarting ? "health check pending" : "fallo controlado"}</span>
          </div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 12, marginTop: 20 }}>
          <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
            <span style={{ color: colors.red, fontSize: 19, lineHeight: 1 }}>●</span>
            <div><div style={{ color: colors.red, fontSize: 13, fontWeight: 800 }}>Sin éxito falso</div><div style={{ color: colors.muted, fontSize: 12, marginTop: 4 }}>El error se propaga al caller; no se confirma la preparación.</div></div>
          </div>
          <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
            <span style={{ color: colors.amber, fontSize: 19, lineHeight: 1 }}>↻</span>
            <div><div style={{ color: colors.amber, fontSize: 13, fontWeight: 800 }}>Reintento seguro</div><div style={{ color: colors.muted, fontSize: 12, marginTop: 4 }}>Reutilizar `order_number` conserva la idempotencia.</div></div>
          </div>
          <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
            <span style={{ color: colors.green, fontSize: 19, lineHeight: 1 }}>✓</span>
            <div><div style={{ color: colors.green, fontSize: 13, fontWeight: 800 }}>Recuperación observable</div><div style={{ color: colors.muted, fontSize: 12, marginTop: 4 }}>Compose inicia el servicio y gRPC Health vuelve a SERVING.</div></div>
          </div>
        </div>
        <div style={{ marginTop: "auto", paddingTop: 18 }}>
          <ArchitectureTree active="p10" />
        </div>
      </section>
      <Terminal title="yandris@sdcc: ~/fulfillment-service" lines={act3Lines} frame={frame} outage={isOffline} />
    </div>
  );
};

export const SceneYandrisGrpcPact: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const titleIn = spring({ frame, fps, config: { damping: 16, stiffness: 85 } });
  const act = frame < 900 ? 1 : frame < 2250 ? 2 : 3;
  const actFrame = act === 1 ? frame : act === 2 ? frame - 900 : frame - 2250;
  const seconds = Math.floor(frame / fps);
  const clock = `${String(Math.floor(seconds / 60)).padStart(2, "0")}:${String(seconds % 60).padStart(2, "0")}`;
  const progress = interpolate(frame, [0, 3600], [0, 100], { extrapolateRight: "clamp" });
  const titles = [
    "gRPC + arquitectura hexagonal",
    "P09 · contrato, persistencia e idempotencia",
    "P10 · caída controlada y recuperación",
  ];
  const subtitles = [
    "Fulfillment en Go · HTTP/2 + Protobuf + Deadlines",
    "PrepareOrder → mismo resultado al reintentar → Pact V4",
    "Unavailable / DeadlineExceeded sin éxito falso → SERVING",
  ];

  return (
    <div
      style={{
        flex: 1,
        overflow: "hidden",
        backgroundColor: colors.background,
        backgroundImage: "radial-gradient(ellipse at 50% 10%, #0c4a6e 0%, #070b12 78%)",
        color: "#fff",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        padding: "28px 54px 22px",
        fontFamily: "'Inter', -apple-system, BlinkMacSystemFont, sans-serif",
      }}
    >
      <header style={{ width: "100%", maxWidth: 1740, opacity: titleIn }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 12 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 11 }}>
            <div style={{ width: 38, height: 38, borderRadius: "50%", background: "linear-gradient(135deg, #0284c7, #38bdf8)", display: "flex", alignItems: "center", justifyContent: "center", boxShadow: "0 0 20px rgba(56, 189, 248, 0.38)", fontSize: 19 }}>🎙️</div>
            <div>
              <div style={{ fontSize: 15, fontWeight: 800 }}>Yandris · Go Fulfillment</div>
              <div style={{ color: colors.blue, fontSize: 11, fontWeight: 700, marginTop: 3 }}>P09 + P10 · gRPC · Pact V4</div>
            </div>
          </div>
          <div style={{ display: "flex", alignItems: "center", gap: 13 }}>
            <Label color={act === 3 ? colors.amber : colors.green}>ACTO {act} / 3</Label>
            <span style={{ ...codeStyle, color: "#e2e8f0", fontSize: 15, fontWeight: 800 }}>{clock} / 02:00</span>
          </div>
        </div>
        <h1 style={{ margin: 0, fontSize: 32, fontWeight: 900, letterSpacing: "-0.025em", background: "linear-gradient(to right, #ffffff, #7dd3fc, #38bdf8)", WebkitBackgroundClip: "text", WebkitTextFillColor: "transparent" }}>
          {titles[act - 1]}
        </h1>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginTop: 7 }}>
          <p style={{ color: colors.muted, margin: 0, fontSize: 14 }}>{subtitles[act - 1]}</p>
          <div style={{ display: "flex", gap: 8 }}>
            <Label>1920 × 1080</Label><Label>30 fps</Label><Label>3600 frames</Label>
          </div>
        </div>
      </header>

      <main style={{ width: "100%", maxWidth: 1740, marginTop: 22, flex: 1, minHeight: 0 }}>
        {act === 1 && <ActOne frame={actFrame} />}
        {act === 2 && <ActTwo frame={actFrame} />}
        {act === 3 && <ActThree frame={actFrame} />}
      </main>

      <footer style={{ width: "100%", maxWidth: 1740, marginTop: 18 }}>
        <div style={{ height: 4, borderRadius: 999, overflow: "hidden", background: "rgba(148, 163, 184, 0.18)" }}>
          <div style={{ height: "100%", width: `${progress}%`, background: "linear-gradient(90deg, #0284c7, #38bdf8, #34d399)" }} />
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", marginTop: 8, color: "#64748b", fontSize: 11 }}>
          <span>0:00 · contrato</span><span>0:30 · P09</span><span>1:15 · P10</span><span>2:00</span>
        </div>
      </footer>
    </div>
  );
};