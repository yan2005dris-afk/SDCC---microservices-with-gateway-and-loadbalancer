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
  bg: "#070b12",
  panel: "rgba(15, 23, 42, 0.88)",
  border: "rgba(56, 189, 248, 0.24)",
  blue: "#38bdf8",
  muted: "#94a3b8",
  green: "#34d399",
  amber: "#fbbf24",
  red: "#fb7185",
  purple: "#c084fc",
  cyan: "#22d3ee",
};

const p01Lines: TerminalLine[] = [
  { at: 0, text: "$ docker compose ps --format 'table {{.Name}}\\t{{.Status}}'", color: colors.blue },
  { at: 90, text: "api-gateway (healthy) · order-service-1/2 (healthy) · inventory-service (healthy)", color: colors.green },
  { at: 150, text: "payment-service (healthy) · fulfillment-service (healthy) · rabbitmq (healthy)", color: colors.green },
  { at: 260, text: "$ curl -s -X POST http://localhost:8080/api/orders \\", color: colors.blue },
  { at: 320, text: "  -H 'X-Correlation-Id: cid-demo-p01' -H 'Idempotency-Key: key-p01' \\", dim: true },
  { at: 380, text: "  -d '{\"customerName\":\"Gino\",\"productCode\":\"PROD-001\",\"quantity\":2}'", dim: true },
  { at: 500, text: "HTTP/1.1 201 Created", color: colors.green },
  { at: 560, text: "{ \"orderNumber\": \"ORD-7A9C12\", \"status\": \"CONFIRMED\", \"totalAmount\": 3799.98 }", color: colors.green },
  { at: 720, text: "$ curl -s http://localhost:8080/api/orders/ORD-7A9C12/saga", color: colors.blue },
  { at: 830, text: "{ \"status\": \"COMPLETED\", \"currentStep\": \"COMPLETE_ORDER\", \"terminal\": true }", color: colors.green },
  { at: 980, text: "$ docker compose logs order-service-1 | grep cid-demo-p01", color: colors.blue },
  { at: 1090, text: "[cid=cid-demo-p01] saga.start -> saga.inventory_reserved -> saga.payment_authorized", color: colors.cyan },
  { at: 1210, text: "[cid=cid-demo-p01] saga.fulfillment_ready -> saga.completed orderNumber=ORD-7A9C12", color: colors.green },
];

const panelStyle: React.CSSProperties = {
  background: colors.panel,
  border: `1px solid ${colors.border}`,
  borderRadius: 18,
  padding: 24,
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

const Badge: React.FC<{ label: string; color: string }> = ({ label, color }) => (
  <span
    style={{
      padding: "6px 12px",
      borderRadius: 999,
      background: `${color}18`,
      border: `1px solid ${color}55`,
      color,
      fontSize: 13,
      fontWeight: 700,
    }}
  >
    {label}
  </span>
);

const Terminal: React.FC<{ title: string; lines: TerminalLine[]; frame: number }> = ({
  title,
  lines,
  frame,
}) => {
  const visible = lines.filter((l) => frame >= l.at).slice(-11);
  return (
    <TerminalWindow
      title={title}
      titlePlacement="left"
      lightSize={9}
      titleStyle={{ ...codeStyle, color: "#cbd5e1", fontSize: 13 }}
      rightContent={
        <span style={{ color: colors.green, fontSize: 12, fontWeight: 800 }}>
          P01 · FLUJO DISTRIBUIDO EXITOSO
        </span>
      }
      headerStyle={{
        padding: "14px 20px",
        borderBottom: "1px solid rgba(255,255,255,0.08)",
        background: "rgba(2, 6, 23, 0.58)",
      }}
      style={{
        background: "rgba(2, 6, 23, 0.94)",
        border: `1px solid ${colors.border}`,
        borderRadius: 18,
        overflow: "hidden",
        boxShadow: "0 20px 40px rgba(0,0,0,0.42)",
        padding: 0,
      }}
    >
      <div
        style={{
          padding: "18px 22px",
          ...codeStyle,
          fontSize: 16,
          lineHeight: 1.55,
          minHeight: 360,
          display: "flex",
          flexDirection: "column",
          gap: 8,
        }}
      >
        {visible.map((line, idx) => (
          <div
            key={`${line.at}-${idx}`}
            style={{
              color: line.color ?? (line.dim ? colors.muted : "#e2e8f0"),
              whiteSpace: "pre-wrap",
            }}
          >
            {line.text}
          </div>
        ))}
      </div>
    </TerminalWindow>
  );
};

export const SceneGinoEventDriven: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  // Tramos del guion (total 4500 frames = 2:30 min a 30 fps)
  // Acto 1 (0 - 900): Presentación y Arquitectura General
  // Acto 2 (900 - 1950): Database-per-Service y REST + gRPC + RabbitMQ
  // Acto 3 (1950 - 2850): Dominio y Máquina de Estados de la Saga
  // Acto 4 (2850 - 4500): Demo P01 y Trazabilidad con correlationId
  const act = frame < 900 ? 1 : frame < 1950 ? 2 : frame < 2850 ? 3 : 4;
  const actStart = act === 1 ? 0 : act === 2 ? 900 : act === 3 ? 1950 : 2850;
  const actFrame = frame - actStart;

  const enter = spring({
    frame: actFrame,
    fps,
    config: { damping: 18, stiffness: 120 },
  });
  const opacity = interpolate(enter, [0, 1], [0, 1]);
  const translateY = interpolate(enter, [0, 1], [18, 0]);

  const actMeta: Record<number, { time: string; title: string; subtitle: string }> = {
    1: {
      time: "0:00 – 0:30",
      title: "Arquitectura General Políglota",
      subtitle: "Spring Cloud Gateway + Eureka (Java) · DNS interno Compose (Python & Go)",
    },
    2: {
      time: "0:30 – 1:05",
      title: "Database-per-Service y Protocolos",
      subtitle: "Propiedad estricta de datos · Por qué combinamos REST, gRPC y RabbitMQ",
    },
    3: {
      time: "1:05 – 1:35",
      title: "Dominio y Máquina de Estados de la Saga",
      subtitle: "Orquestación en order-service: estados intermedios, éxito y compensación",
    },
    4: {
      time: "1:35 – 2:30",
      title: "Demo P01 · Flujo Exitoso y Trazabilidad",
      subtitle: "POST /api/orders → 201 Created · GET /saga → COMPLETED · Logs con correlationId",
    },
  };

  const current = actMeta[act];

  return (
    <div
      style={{
        flex: 1,
        width: "100%",
        height: "100%",
        background: `radial-gradient(circle at 18% 15%, rgba(56, 189, 248, 0.14), transparent 42%), radial-gradient(circle at 85% 80%, rgba(192, 132, 252, 0.12), transparent 40%), ${colors.bg}`,
        color: "#f8fafc",
        fontFamily: "'Inter', 'Segoe UI', system-ui, sans-serif",
        padding: "46px 64px",
        display: "flex",
        flexDirection: "column",
        justifyContent: "space-between",
        boxSizing: "border-box",
      }}
    >
      {/* Header */}
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start" }}>
        <div>
          <div style={eyebrowStyle}>
            Más allá de REST · Sistemas Distribuidos Orientados a Eventos · Gino Bermúdez
          </div>
          <h1 style={{ margin: "10px 0 6px", fontSize: 44, fontWeight: 800, letterSpacing: "-0.02em" }}>
            {current.title}
          </h1>
          <p style={{ margin: 0, fontSize: 20, color: colors.muted }}>{current.subtitle}</p>
        </div>
        <div style={{ display: "flex", gap: 10, alignItems: "center" }}>
          <Badge label={current.time} color={colors.blue} />
          <Badge label="Tramo 1 · Arquitectura & Flujo" color={colors.purple} />
        </div>
      </div>

      {/* Main Stage */}
      <div style={{ flex: 1, display: "flex", alignItems: "center", opacity, transform: `translateY(${translateY}px)` }}>
        {act === 1 && (
          <div style={{ width: "100%", display: "grid", gridTemplateColumns: "1.1fr 1fr", gap: 28 }}>
            <div style={panelStyle}>
              <div style={eyebrowStyle}>Capa de Entrada y Descubrimiento</div>
              <div style={{ marginTop: 18, display: "flex", flexDirection: "column", gap: 16 }}>
                <div style={{ padding: 16, borderRadius: 12, background: "rgba(56,189,248,0.1)", border: "1px solid rgba(56,189,248,0.3)" }}>
                  <div style={{ fontWeight: 800, fontSize: 20, color: colors.blue }}>Spring Cloud Gateway (:8080)</div>
                  <div style={{ color: colors.muted, fontSize: 16, marginTop: 4 }}>
                    Punto único HTTP · Propaga <code>X-Correlation-Id</code> hacia todos los servicios
                  </div>
                </div>
                <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 }}>
                  <div style={{ padding: 14, borderRadius: 12, background: "rgba(52,211,153,0.08)", border: "1px solid rgba(52,211,153,0.28)" }}>
                    <div style={{ fontWeight: 700, color: colors.green, fontSize: 17 }}>Eureka (:8761)</div>
                    <div style={{ color: colors.muted, fontSize: 14, marginTop: 4 }}>
                      Descubre instancias Java: <code>order-service</code> (x2) e <code>inventory-service</code>
                    </div>
                  </div>
                  <div style={{ padding: 14, borderRadius: 12, background: "rgba(192,132,252,0.08)", border: "1px solid rgba(192,132,252,0.28)" }}>
                    <div style={{ fontWeight: 700, color: colors.purple, fontSize: 17 }}>DNS Interno Compose</div>
                    <div style={{ color: colors.muted, fontSize: 14, marginTop: 4 }}>
                      <code>payment-service:8084</code> (Python) · <code>fulfillment-service:9090</code> (Go)
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div style={panelStyle}>
              <div style={eyebrowStyle}>4 Responsabilidades de Negocio</div>
              <div style={{ marginTop: 16, display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 }}>
                {[
                  { name: "order-service", lang: "Java 21 · Spring Boot", desc: "Orquesta pedidos y Saga", c: colors.blue },
                  { name: "inventory-service", lang: "Java 21 · Spring Boot", desc: "Autoridad de stock y reservas", c: colors.green },
                  { name: "payment-service", lang: "Python · FastAPI", desc: "Autorización y rechazo de pagos", c: colors.amber },
                  { name: "fulfillment-service", lang: "Go · gRPC", desc: "Preparación idempotente", c: colors.purple },
                ].map((svc) => (
                  <div
                    key={svc.name}
                    style={{
                      padding: 16,
                      borderRadius: 12,
                      background: "rgba(2, 6, 23, 0.55)",
                      border: `1px solid ${svc.c}44`,
                    }}
                  >
                    <div style={{ color: svc.c, fontWeight: 800, fontSize: 18 }}>{svc.name}</div>
                    <div style={{ color: "#e2e8f0", fontSize: 14, marginTop: 2 }}>{svc.lang}</div>
                    <div style={{ color: colors.muted, fontSize: 14, marginTop: 6 }}>{svc.desc}</div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}

        {act === 2 && (
          <div style={{ width: "100%", display: "grid", gridTemplateColumns: "1fr 1fr", gap: 28 }}>
            <div style={panelStyle}>
              <div style={eyebrowStyle}>Database-per-Service (Aislamiento estricto)</div>
              <div style={{ marginTop: 16, display: "flex", flexDirection: "column", gap: 12 }}>
                {[
                  { db: "orders_db", owner: "order-service (Java)", tables: "orders, order_items, order_sagas, outbox_events, inbox_processed_events", c: colors.blue },
                  { db: "inventory_db", owner: "inventory-service (Java)", tables: "inventory_products, stock_movement_history", c: colors.green },
                  { db: "payments_db", owner: "payment-service (Python)", tables: "payments, payment_inbox_events", c: colors.amber },
                  { db: "fulfillment_db", owner: "fulfillment-service (Go)", tables: "fulfillments, fulfillment_inbox_events, fulfillment_outbox_events", c: colors.purple },
                ].map((item) => (
                  <div
                    key={item.db}
                    style={{
                      padding: "12px 16px",
                      borderRadius: 12,
                      background: "rgba(2, 6, 23, 0.55)",
                      borderLeft: `4px solid ${item.c}`,
                    }}
                  >
                    <div style={{ display: "flex", justifyContent: "space-between", fontWeight: 700, fontSize: 17 }}>
                      <span style={{ color: item.c }}>{item.db}</span>
                      <span style={{ color: "#cbd5e1", fontSize: 14 }}>{item.owner}</span>
                    </div>
                    <div style={{ ...codeStyle, color: colors.muted, fontSize: 13, marginTop: 4 }}>{item.tables}</div>
                  </div>
                ))}
              </div>
            </div>

            <div style={panelStyle}>
              <div style={eyebrowStyle}>¿Por qué combinamos REST + gRPC + RabbitMQ?</div>
              <div style={{ marginTop: 16, display: "flex", flexDirection: "column", gap: 16 }}>
                <div style={{ padding: 16, borderRadius: 12, background: "rgba(56,189,248,0.08)", border: "1px solid rgba(56,189,248,0.25)" }}>
                  <div style={{ fontWeight: 800, color: colors.blue, fontSize: 18 }}>REST (HTTP/JSON · Síncrono)</div>
                  <div style={{ color: colors.muted, fontSize: 15, marginTop: 4 }}>
                    Borde HTTP en Gateway y operaciones síncronas inmediatas: reserva/liberación de stock y cobro Java → Python.
                  </div>
                </div>
                <div style={{ padding: 16, borderRadius: 12, background: "rgba(192,132,252,0.08)", border: "1px solid rgba(192,132,252,0.25)" }}>
                  <div style={{ fontWeight: 800, color: colors.purple, fontSize: 18 }}>gRPC (HTTP/2 + Protobuf · Síncrono)</div>
                  <div style={{ color: colors.muted, fontSize: 15, marginTop: 4 }}>
                    Java → Go con <code>fulfillment.proto</code>: contrato tipado, binario compacto, metadatos y deadlines explícitos.
                  </div>
                </div>
                <div style={{ padding: 16, borderRadius: 12, background: "rgba(251,191,36,0.08)", border: "1px solid rgba(251,191,36,0.25)" }}>
                  <div style={{ fontWeight: 800, color: colors.amber, fontSize: 18 }}>RabbitMQ (AMQP · Asíncrono Durable)</div>
                  <div style={{ color: colors.muted, fontSize: 15, marginTop: 4 }}>
                    Exchange <code>sdcc.orders.events</code>, colas por consumidor y <code>orders.dlq</code>. Desacopla y absorbe caídas.
                  </div>
                </div>
              </div>
            </div>
          </div>
        )}

        {act === 3 && (
          <div style={{ width: "100%", display: "flex", flexDirection: "column", gap: 24 }}>
            <div style={panelStyle}>
              <div style={eyebrowStyle}>Máquina de Estados de la Saga (order_sagas en orders_db)</div>
              <div style={{ marginTop: 22, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10 }}>
                {[
                  { step: "STARTED", sub: "order: PENDING", c: colors.blue },
                  { step: "INVENTORY_RESERVED", sub: "stock reservado", c: colors.cyan },
                  { step: "PAYMENT_PENDING", sub: "Java → Python", c: colors.amber },
                  { step: "PAYMENT_AUTHORIZED", sub: "pago OK", c: colors.amber },
                  { step: "FULFILLMENT_PENDING", sub: "Java → Go gRPC", c: colors.purple },
                  { step: "COMPLETED", sub: "order: CONFIRMED", c: colors.green },
                ].map((node, idx, arr) => (
                  <React.Fragment key={node.step}>
                    <div
                      style={{
                        flex: 1,
                        padding: "16px 12px",
                        borderRadius: 14,
                        background: `${node.c}14`,
                        border: `1px solid ${node.c}66`,
                        textAlign: "center",
                      }}
                    >
                      <div style={{ ...codeStyle, color: node.c, fontWeight: 800, fontSize: 14 }}>{node.step}</div>
                      <div style={{ color: colors.muted, fontSize: 13, marginTop: 6 }}>{node.sub}</div>
                    </div>
                    {idx < arr.length - 1 && (
                      <div style={{ color: colors.muted, fontSize: 22, fontWeight: 800 }}>→</div>
                    )}
                  </React.Fragment>
                ))}
              </div>
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 24 }}>
              <div style={panelStyle}>
                <div style={{ fontWeight: 800, color: colors.green, fontSize: 19 }}>Regla de Consistencia</div>
                <p style={{ color: "#cbd5e1", fontSize: 17, lineHeight: 1.5, margin: "10px 0 0" }}>
                  Cada transición actualiza <code>order_sagas</code> y guarda su evento en <code>outbox_events</code> dentro de la misma transacción local en PostgreSQL <code>PRIMARY</code>.
                </p>
              </div>
              <div style={panelStyle}>
                <div style={{ fontWeight: 800, color: colors.red, fontSize: 19 }}>Ruta de Compensación</div>
                <p style={{ color: "#cbd5e1", fontSize: 17, lineHeight: 1.5, margin: "10px 0 0" }}>
                  Si falla el pago o la preparación tras reservar stock, la Saga pasa a <code>COMPENSATING</code>, invoca <code>POST /api/inventory/release</code> y cierra en <code>COMPENSATED</code> (<code>CANCELLED</code>).
                </p>
              </div>
            </div>
          </div>
        )}

        {act === 4 && (
          <div style={{ width: "100%", display: "grid", gridTemplateColumns: "1.45fr 0.85fr", gap: 26, alignItems: "stretch" }}>
            <Terminal title="bash · Demo P01 (Gateway :8080 + Saga + Logs)" lines={p01Lines} frame={actFrame} />
            <div style={{ ...panelStyle, display: "flex", flexDirection: "column", justifyContent: "space-between" }}>
              <div>
                <div style={eyebrowStyle}>Evidencia P01 verificada</div>
                <ul style={{ margin: "16px 0 0", paddingLeft: 20, color: "#e2e8f0", fontSize: 17, lineHeight: 1.7 }}>
                  <li><code>POST /api/orders</code> vía Gateway devuelve <strong>201 Created</strong>.</li>
                  <li>Precio fijado autoritativamente por <code>inventory-service</code>.</li>
                  <li><code>GET /api/orders/&#123;id&#125;/saga</code> confirma <strong>COMPLETED</strong> (<code>terminal: true</code>).</li>
                  <li>El mismo <code>X-Correlation-Id</code> aparece en los logs de extremo a extremo.</li>
                </ul>
              </div>
              <div style={{ padding: 14, borderRadius: 12, background: "rgba(52,211,153,0.1)", border: "1px solid rgba(52,211,153,0.35)", color: colors.green, fontWeight: 700, fontSize: 15 }}>
                Siguiente tramo: RabbitMQ, pagos en Python y compensación Saga (P07).
              </div>
            </div>
          </div>
        )}
      </div>

      {/* Footer timeline */}
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderTop: "1px solid rgba(255,255,255,0.08)", paddingTop: 14 }}>
        <div style={{ color: colors.muted, fontSize: 14 }}>
          Guion: <code>docs/plan/GUION_VIDEO_GINO_EVENT_DRIVEN.md</code> · Duración: 2:30 (4500 frames @ 30fps)
        </div>
        <div style={{ display: "flex", gap: 8 }}>
          {[1, 2, 3, 4].map((step) => (
            <div
              key={step}
              style={{
                width: step === act ? 42 : 16,
                height: 6,
                borderRadius: 999,
                background: step === act ? colors.blue : "rgba(148,163,184,0.3)",
              }}
            />
          ))}
        </div>
      </div>
    </div>
  );
};
