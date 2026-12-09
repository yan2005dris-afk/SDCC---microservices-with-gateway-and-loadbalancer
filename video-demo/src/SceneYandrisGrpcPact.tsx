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

// Líneas tomadas de docs/evidencias/yandris-grpc-real-outputs.log (captura real).
const act2Lines: TerminalLine[] = [
  { at: 0, text: "$ curl -X POST /api/orders · PROD-001 ×1", color: colors.blue },
  { at: 90, text: "HTTP 201 · CONFIRMED · total 1899.99", color: colors.green },
  { at: 170, text: "→ order_number = ORD-FCF06879AAD8", color: colors.green },
  { at: 260, text: "$ grpcurl -d '{order_number: \"ORD-FCF06879AAD8\", …}'", color: colors.blue },
  { at: 330, text: "  localhost:9090 · FulfillmentService/PrepareOrder", dim: true },
  { at: 430, text: "{ fulfillmentId: \"be960cf8-9f57-4763-a546-8f3849f87562\",", color: colors.green },
  { at: 470, text: "  status: PREPARATION_STATUS_READY }", color: colors.green },
  { at: 560, text: "$ grpcurl …/PrepareOrder  # mismo order_number", color: colors.blue },
  { at: 670, text: "↳ idempotente: mismo fulfillmentId · 1 fila", color: colors.green },
  { at: 760, text: "$ grpcurl …/GetPreparationStatus", color: colors.blue },
  { at: 860, text: "{ orderNumber: \"ORD-FCF06879AAD8\", status: …_READY }", color: colors.green },
  { at: 950, text: "$ psql -d fulfillment_db -c 'SELECT order_number,status …'", color: colors.blue },
  { at: 1060, text: "ORD-FCF06879AAD8 | READY", color: colors.green },
  { at: 1140, text: "$ grpcurl …/grpc.health.v1.Health/Check", color: colors.blue },
  { at: 1240, text: "{ status: SERVING }", color: colors.green },
];

const act3Lines: TerminalLine[] = [
  { at: 0, text: "$ docker compose stop fulfillment-service", color: colors.blue },
  { at: 110, text: "✔ Container fulfillment-service Stopped", color: colors.amber },
  { at: 220, text: "$ grpcurl -max-time 3 …/PrepareOrder", color: colors.blue },
  { at: 340, text: "connection refused · Unavailable", color: colors.red },
  { at: 460, text: "$ curl -X POST /api/orders  # fulfillment caído", color: colors.blue },
  { at: 570, text: "HTTP 422 · Pedido compensado (COMPENSATED)", color: colors.red },
  { at: 640, text: "↳ result is not confirmed READY after DEADLINE_EXCEEDED", color: colors.red, dim: true },
  { at: 730, text: "$ psql -d orders_db -c 'SELECT o.status, s.status …'", color: colors.blue },
  { at: 830, text: "CANCELLED | COMPENSATED · 0 filas fulfillment", color: colors.amber },
  { at: 860, text: "$ docker compose start fulfillment-service", color: colors.blue },
  { at: 970, text: "✔ Container fulfillment-service Started", color: colors.green },
  { at: 1080, text: "$ grpcurl …/grpc.health.v1.Health/Check", color: colors.blue },
  { at: 1200, text: "{ status: SERVING } · nueva orden CONFIRMED", color: colors.green },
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
          SALIDA REAL CAPTURADA · NO EN VIVO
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

const IntroAct: React.FC<{ frame: number }> = ({ frame }) => {
  const stage = frame < 750 ? 0 : frame < 1350 ? 1 : frame < 2100 ? 2 : 3;
  const stageStart = [0, 750, 1350, 2100][stage];
  const stageFrame = frame - stageStart;
  const enter = spring({ frame: stageFrame, fps: 30, config: { damping: 18, stiffness: 90 } });
  const sectionStyle: React.CSSProperties = {
    ...panelStyle,
    display: "flex",
    flexDirection: "column",
    opacity: enter,
    transform: `translateY(${interpolate(enter, [0, 1], [16, 0])}px)`,
  };
  const nodeStyle: React.CSSProperties = { padding: "20px 15px", minWidth: 0, flex: 1, textAlign: "center", borderRadius: 14, background: "rgba(2, 6, 23, 0.55)", border: "1px solid rgba(56, 189, 248, 0.26)" };

  if (stage === 0) {
    return (
      <div style={{ display: "grid", gridTemplateColumns: "1fr 0.9fr", gap: 22, height: 650 }}>
        <section style={sectionStyle}>
          <SectionTitle title="¿Qué es Fulfillment?" detail="microservicio en Go" />
          <div style={{ margin: "auto 0" }}>
            <div style={{ color: "#f8fafc", fontSize: 43, lineHeight: 1.12, fontWeight: 900, letterSpacing: "-0.03em" }}>
              Prepara pedidos
              <span style={{ display: "block", color: colors.blue }}>y registra el resultado.</span>
            </div>
            <p style={{ color: colors.muted, fontSize: 19, lineHeight: 1.55, maxWidth: 700, margin: "20px 0 0" }}>
              Recibe una orden, procesa su preparación y conserva el estado para consultarlo después.
            </p>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderTop: "1px solid rgba(148, 163, 184, 0.15)", paddingTop: 16 }}>
            <span style={{ ...codeStyle, color: colors.blue, fontSize: 16, fontWeight: 800 }}>fulfillment-service</span>
            <Label color={colors.amber}>EJEMPLO SIMULADO</Label>
          </div>
        </section>
        <section style={sectionStyle}>
          <SectionTitle title="Una orden, un resultado" detail="ORD-123" />
          <div style={{ display: "flex", flexDirection: "column", gap: 15, margin: "auto 0" }}>
            <div style={{ padding: 21, borderRadius: 14, background: "rgba(2, 6, 23, 0.62)", border: "1px solid rgba(56, 189, 248, 0.3)" }}>
              <div style={{ color: colors.muted, fontSize: 12, fontWeight: 800 }}>ORDEN DE EJEMPLO</div>
              <div style={{ ...codeStyle, color: "#f8fafc", fontSize: 28, fontWeight: 900, marginTop: 8 }}>ORD-123</div>
              <div style={{ color: colors.muted, fontSize: 14, marginTop: 5 }}>2 × SKU-001</div>
            </div>
            <div style={{ textAlign: "center", color: colors.blue, fontSize: 26 }}>↓</div>
            <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 }}>
              <div style={{ padding: 18, borderRadius: 13, background: "rgba(16, 185, 129, 0.1)", border: "1px solid rgba(52, 211, 153, 0.38)" }}>
                <div style={{ color: colors.green, fontSize: 12, fontWeight: 800 }}>RESULTADO</div>
                <div style={{ ...codeStyle, color: colors.green, fontSize: 22, fontWeight: 900, marginTop: 7 }}>READY</div>
                <div style={{ color: colors.muted, fontSize: 12, marginTop: 5 }}>preparación lista</div>
              </div>
              <div style={{ padding: 18, borderRadius: 13, background: "rgba(244, 63, 94, 0.09)", border: "1px solid rgba(251, 113, 133, 0.32)" }}>
                <div style={{ color: colors.red, fontSize: 12, fontWeight: 800 }}>O TAMBIÉN</div>
                <div style={{ ...codeStyle, color: colors.red, fontSize: 22, fontWeight: 900, marginTop: 7 }}>FAILED</div>
                <div style={{ color: colors.muted, fontSize: 12, marginTop: 5 }}>preparación fallida</div>
              </div>
            </div>
          </div>
          <div style={{ color: colors.muted, fontSize: 12, textAlign: "right" }}>Estados ilustrativos · no es una ejecución en vivo</div>
        </section>
      </div>
    );
  }

  if (stage === 1) {
    return (
      <section style={{ ...sectionStyle, height: 650 }}>
        <SectionTitle title="¿Cómo se comunica?" detail="llamada gRPC + eventos" />
        <p style={{ color: colors.muted, fontSize: 16, margin: "0 0 24px" }}>Una llamada tipada llega al servicio; el resultado se guarda y los eventos se intercambian por RabbitMQ.</p>
        <div style={{ display: "flex", alignItems: "center", gap: 12, margin: "12px 0 28px" }}>
          <div style={nodeStyle}>
            <div style={{ color: colors.blue, fontSize: 15, fontWeight: 900 }}>Cliente</div>
            <div style={{ color: colors.muted, fontSize: 12, marginTop: 7 }}>envía solicitud</div>
          </div>
          <div style={{ color: colors.blue, fontSize: 24 }}>→</div>
          <div style={{ ...nodeStyle, borderColor: "rgba(56, 189, 248, 0.42)" }}>
            <div style={{ color: colors.blue, fontSize: 15, fontWeight: 900 }}>gRPC</div>
            <div style={{ color: colors.muted, fontSize: 12, marginTop: 7 }}>HTTP/2 · Protobuf</div>
          </div>
          <div style={{ color: colors.blue, fontSize: 24 }}>→</div>
          <div style={{ ...nodeStyle, borderColor: "rgba(192, 132, 252, 0.42)" }}>
            <div style={{ color: colors.purple, fontSize: 15, fontWeight: 900 }}>Fulfillment · Go</div>
            <div style={{ color: colors.muted, fontSize: 12, marginTop: 7 }}>prepara y guarda el resultado</div>
          </div>
          <div style={{ color: colors.blue, fontSize: 24 }}>→</div>
          <div style={{ ...nodeStyle, borderColor: "rgba(52, 211, 153, 0.4)" }}>
            <div style={{ color: colors.green, fontSize: 15, fontWeight: 900 }}>PostgreSQL</div>
            <div style={{ color: colors.muted, fontSize: 12, marginTop: 7 }}>estado de preparación</div>
          </div>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "1fr 150px 1fr", alignItems: "center", gap: 14, padding: "20px 23px", borderRadius: 14, background: "rgba(2, 6, 23, 0.46)", border: "1px solid rgba(192, 132, 252, 0.23)" }}>
          <div style={{ textAlign: "center", color: colors.purple, fontWeight: 800 }}>Fulfillment</div>
          <div style={{ textAlign: "center" }}>
            <div style={{ color: colors.purple, fontSize: 23 }}>⇄</div>
            <div style={{ color: colors.muted, fontSize: 11 }}>eventos</div>
          </div>
          <div style={{ textAlign: "center", color: colors.amber, fontWeight: 800 }}>RabbitMQ</div>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14, marginTop: "auto" }}>
          <div style={{ padding: 16, borderRadius: 12, background: "rgba(56, 189, 248, 0.08)", color: "#cbd5e1", fontSize: 14 }}><strong style={{ color: colors.blue }}>Order</strong> es dueño del pedido.</div>
          <div style={{ padding: 16, borderRadius: 12, background: "rgba(192, 132, 252, 0.08)", color: "#cbd5e1", fontSize: 14 }}><strong style={{ color: colors.purple }}>Fulfillment</strong> guarda su resultado de preparación.</div>
        </div>
      </section>
    );
  }

  if (stage === 2) {
    return (
      <div style={{ display: "grid", gridTemplateColumns: "0.82fr 1.18fr", gap: 22, height: 650 }}>
        <section style={sectionStyle}>
          <SectionTitle title="¿Cómo funciona gRPC?" detail="solicitud ↔ respuesta" />
          <div style={{ margin: "auto 0" }}>
            <div style={{ color: "#f8fafc", fontSize: 28, fontWeight: 900, lineHeight: 1.25 }}>Un cliente llama un método del servidor.</div>
            <p style={{ color: colors.muted, fontSize: 16, lineHeight: 1.55, margin: "15px 0 20px" }}>El servicio Go recibe una petición con estructura conocida y devuelve una respuesta con el resultado.</p>
            <div style={{ display: "flex", gap: 9, flexWrap: "wrap" }}>
              <Label color={colors.blue}>HTTP/2</Label><Label color={colors.purple}>Protobuf</Label><Label color={colors.amber}>contrato compartido</Label>
            </div>
          </div>
          <div style={{ padding: "15px 16px", borderRadius: 12, border: "1px solid rgba(251, 191, 36, 0.28)", background: "rgba(251, 191, 36, 0.07)", color: "#cbd5e1", fontSize: 13, lineHeight: 1.5 }}>
            <strong style={{ color: colors.amber }}>Cliente de la demo: grpcurl.</strong> La Saga de order-service ya integra este cliente gRPC; esta animación reproduce salidas capturadas, no una ejecución en vivo.
          </div>
        </section>
        <section style={sectionStyle}>
          <SectionTitle title="Intercambio RPC" detail="método · datos · respuesta" />
          <div style={{ display: "flex", alignItems: "stretch", gap: 15, flex: 1 }}>
            <div style={{ ...nodeStyle, display: "flex", flexDirection: "column", justifyContent: "center", minWidth: 165 }}>
              <div style={{ color: colors.blue, fontWeight: 900, fontSize: 17 }}>grpcurl</div>
              <div style={{ color: colors.muted, fontSize: 12, marginTop: 6 }}>cliente de demo</div>
            </div>
            <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "center", gap: 19 }}>
              <div style={{ padding: 16, borderRadius: 12, background: "rgba(56, 189, 248, 0.1)", border: "1px solid rgba(56, 189, 248, 0.3)" }}>
                <div style={{ color: colors.blue, fontSize: 12, fontWeight: 800 }}>REQUEST</div>
                <div style={{ ...codeStyle, color: "#e2e8f0", fontSize: 14, marginTop: 8 }}>PrepareOrder(ORD-123)</div>
              </div>
              <div style={{ color: colors.blue, textAlign: "center", fontSize: 26 }}>⇄ gRPC · HTTP/2</div>
              <div style={{ padding: 16, borderRadius: 12, background: "rgba(52, 211, 153, 0.09)", border: "1px solid rgba(52, 211, 153, 0.28)" }}>
                <div style={{ color: colors.green, fontSize: 12, fontWeight: 800 }}>RESPONSE</div>
                <div style={{ ...codeStyle, color: "#e2e8f0", fontSize: 14, marginTop: 8 }}>fulfillment_id · READY / FAILED</div>
              </div>
            </div>
            <div style={{ ...nodeStyle, display: "flex", flexDirection: "column", justifyContent: "center", minWidth: 185, borderColor: "rgba(192, 132, 252, 0.42)" }}>
              <div style={{ color: colors.purple, fontWeight: 900, fontSize: 16 }}>Fulfillment</div>
              <div style={{ color: colors.muted, fontSize: 12, marginTop: 6 }}>servidor Go</div>
            </div>
          </div>
        </section>
      </div>
    );
  }

  return (
    <div style={{ display: "grid", gridTemplateColumns: "1.1fr 0.9fr", gap: 22, height: 650 }}>
      <section style={sectionStyle}>
        <SectionTitle title="Leer fulfillment.proto" detail="contrato compartido" />
        <div style={{ ...codeStyle, padding: 20, background: "rgba(2, 6, 23, 0.65)", borderRadius: 12, color: "#cbd5e1", fontSize: 15, lineHeight: 1.75, flex: 1 }}>
          <div><span style={{ color: colors.purple }}>service</span> FulfillmentService {'{'}</div>
          <div style={{ paddingLeft: 20 }}><span style={{ color: colors.blue }}>rpc</span> PrepareOrder(PrepareOrderRequest)</div>
          <div style={{ paddingLeft: 20, color: colors.muted }}>returns (PrepareOrderResponse);</div>
          <div style={{ paddingLeft: 20 }}><span style={{ color: colors.blue }}>rpc</span> GetPreparationStatus(GetPreparationStatusRequest)</div>
          <div style={{ paddingLeft: 20, color: colors.muted }}>returns (PrepareOrderResponse);</div>
          <div>{'}'}</div>
          <div style={{ marginTop: 16 }}><span style={{ color: colors.purple }}>message</span> PrepareOrderRequest {'{'}</div>
          <div style={{ paddingLeft: 20, color: colors.amber }}>order_number · correlation_id · items</div>
          <div>{'}'}</div>
          <div style={{ marginTop: 10, color: colors.green }}>response: fulfillment_id · READY / FAILED</div>
        </div>
      </section>
      <section style={sectionStyle}>
        <SectionTitle title="Del método al resultado" detail="ORD-123" />
        <div style={{ display: "flex", flexDirection: "column", gap: 13, margin: "auto 0" }}>
          <div style={{ padding: 17, borderRadius: 12, background: "rgba(56, 189, 248, 0.08)", border: "1px solid rgba(56, 189, 248, 0.2)" }}>
            <div style={{ color: colors.blue, fontSize: 14, fontWeight: 900 }}>PrepareOrder</div>
            <div style={{ color: colors.muted, fontSize: 13, lineHeight: 1.5, marginTop: 6 }}>Recibe el número de orden y los ítems; responde con el id de preparación y su estado.</div>
          </div>
          <div style={{ padding: 17, borderRadius: 12, background: "rgba(192, 132, 252, 0.08)", border: "1px solid rgba(192, 132, 252, 0.2)" }}>
            <div style={{ color: colors.purple, fontSize: 14, fontWeight: 900 }}>GetPreparationStatus</div>
            <div style={{ color: colors.muted, fontSize: 13, lineHeight: 1.5, marginTop: 6 }}>Consulta el estado de preparación de ORD-123.</div>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", padding: 16, borderRadius: 12, background: "rgba(16, 185, 129, 0.1)", border: "1px solid rgba(52, 211, 153, 0.28)" }}>
            <span style={{ ...codeStyle, color: "#e2e8f0", fontWeight: 800 }}>ORD-123</span><span style={{ color: colors.muted }}>→</span><span style={{ ...codeStyle, color: colors.green, fontWeight: 900 }}>READY / FAILED</span>
          </div>
        </div>
        <p style={{ color: colors.muted, fontSize: 12, lineHeight: 1.45, margin: "auto 0 0" }}>Protobuf define los mensajes; ambos extremos comparten el mismo contrato tipado.</p>
      </section>
    </div>
  );
};

const ActTwo: React.FC<{ frame: number }> = ({ frame }) => (
  <div style={{ display: "grid", gridTemplateColumns: "0.82fr 1.18fr", gap: 22, height: 650 }}>
    <section style={{ ...panelStyle, display: "flex", flexDirection: "column" }}>
      <SectionTitle title="P09 · preparación idempotente" detail="frames 2700–4050" />
      <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
        {[
          ["01", "PrepareOrder", "order_number = ORD-FCF06879AAD8", colors.blue],
          ["02", "Retry", "mismo fulfillmentId", colors.green],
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
        <SectionTitle title="P10 · fallo y recuperación" detail="frames 4050–5400" />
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
  const act = frame < 2700 ? 1 : frame < 4050 ? 2 : 3;
  const introStage = frame < 750 ? 0 : frame < 1350 ? 1 : frame < 2100 ? 2 : 3;
  const actFrame = act === 1 ? frame : act === 2 ? frame - 2700 : frame - 4050;
  const seconds = Math.floor(frame / fps);
  const clock = `${String(Math.floor(seconds / 60)).padStart(2, "0")}:${String(seconds % 60).padStart(2, "0")}`;
  const progress = interpolate(frame, [0, 5400], [0, 100], { extrapolateRight: "clamp" });
  const titles = [
    "¿Qué es Fulfillment?",
    "¿Cómo se comunica?",
    "¿Cómo funciona gRPC?",
    "Leer fulfillment.proto",
    "P09 · contrato, persistencia e idempotencia",
    "P10 · caída controlada y recuperación",
  ];
  const subtitles = [
    "Un microservicio en Go prepara pedidos y registra su resultado.",
    "gRPC para la llamada · PostgreSQL para el estado · RabbitMQ para eventos.",
    "Solicitud y respuesta tipadas entre un cliente y el servidor Go.",
    "PrepareOrder · GetPreparationStatus · datos de entrada y estados.",
    "PrepareOrder → mismo resultado al reintentar → Pact V4",
    "Unavailable / DeadlineExceeded sin éxito falso → SERVING",
  ];
  const titleIndex = act === 1 ? introStage : act === 2 ? 4 : 5;
  const sectionLabel = act === 1 ? `INTRO ${introStage + 1}/4` : act === 2 ? "P09" : "P10";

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
            <Label color={act === 3 ? colors.amber : colors.green}>{sectionLabel}</Label>
            <span style={{ ...codeStyle, color: "#e2e8f0", fontSize: 15, fontWeight: 800 }}>{clock} / 03:00</span>
          </div>
        </div>
        <h1 style={{ margin: 0, fontSize: 32, fontWeight: 900, letterSpacing: "-0.025em", background: "linear-gradient(to right, #ffffff, #7dd3fc, #38bdf8)", WebkitBackgroundClip: "text", WebkitTextFillColor: "transparent" }}>
          {titles[titleIndex]}
        </h1>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginTop: 7 }}>
          <p style={{ color: colors.muted, margin: 0, fontSize: 14 }}>{subtitles[titleIndex]}</p>
          <div style={{ display: "flex", gap: 8 }}>
            <Label>1920 × 1080</Label><Label>30 fps</Label><Label>5400 frames</Label>
          </div>
        </div>
      </header>

      <main style={{ width: "100%", maxWidth: 1740, marginTop: 22, flex: 1, minHeight: 0 }}>
        {act === 1 && <IntroAct frame={frame} />}
        {act === 2 && <ActTwo frame={actFrame} />}
        {act === 3 && <ActThree frame={actFrame} />}
      </main>

      <footer style={{ width: "100%", maxWidth: 1740, marginTop: 18 }}>
        <div style={{ height: 4, borderRadius: 999, overflow: "hidden", background: "rgba(148, 163, 184, 0.18)" }}>
          <div style={{ height: "100%", width: `${progress}%`, background: "linear-gradient(90deg, #0284c7, #38bdf8, #34d399)" }} />
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", marginTop: 8, color: "#64748b", fontSize: 11 }}>
          <span>0:00 · Fulfillment</span><span>0:25 · comunicación</span><span>0:45 · gRPC</span><span>1:10 · proto</span><span>1:30 · P09</span><span>2:15 · P10</span><span>3:00</span>
        </div>
      </footer>
    </div>
  );
};