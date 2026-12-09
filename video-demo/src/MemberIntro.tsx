import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";

export type MemberIntroProps = {
  /** Número del tramo/integrante: "01".."04" */
  index: string;
  /** Nombre del integrante, si ya está definido. Se omite si no. */
  member?: string;
  /** Rol o responsabilidad dentro del video. */
  role: string;
  /** Tema principal del tramo. */
  title: string;
  /** Resumen de lo que se verá en el tramo. */
  subtitle: string;
  /** Píldoras con tecnologías o pruebas clave. */
  pills: string[];
  /** Color acento del tramo. */
  accent: string;
};

/**
 * Tarjeta de intro de 5 segundos (150 frames @ 30fps) para el tramo de cada
 * integrante del video de arquitectura orientada a eventos.
 * Guion: docs/plan/GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md
 */
export const MemberIntro: React.FC<MemberIntroProps> = ({
  index,
  member,
  role,
  title,
  subtitle,
  pills,
  accent,
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const badgeIn = spring({ frame, fps, config: { damping: 14, stiffness: 90 } });
  const nameIn = spring({ frame: frame - 14, fps, config: { damping: 14, stiffness: 90 } });
  const titleIn = spring({ frame: frame - 28, fps, config: { damping: 14, stiffness: 90 } });
  const subtitleIn = spring({ frame: frame - 44, fps, config: { damping: 14, stiffness: 90 } });
  const pillsIn = spring({ frame: frame - 60, fps, config: { damping: 15, stiffness: 80 } });

  const progress = interpolate(frame, [0, 150], [0, 1], { extrapolateRight: "clamp" });
  const fadeOut = interpolate(frame, [128, 150], [1, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <div
      style={{
        position: "relative",
        flex: 1,
        overflow: "hidden",
        backgroundColor: "#080c14",
        backgroundImage: `radial-gradient(ellipse at 50% 25%, ${accent}30 0%, #080c14 65%)`,
        color: "#ffffff",
        display: "flex",
        flexDirection: "column",
        justifyContent: "center",
        alignItems: "center",
        padding: "60px",
        opacity: fadeOut,
      }}
    >
      {/* Número del tramo como marca de agua */}
      <div
        style={{
          position: "absolute",
          right: 40,
          bottom: -110,
          fontFamily: "'Space Grotesk', sans-serif",
          fontSize: "560px",
          fontWeight: 900,
          lineHeight: 1,
          color: `${accent}0f`,
          userSelect: "none",
        }}
      >
        {index}
      </div>

      <div
        style={{
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          textAlign: "center",
          zIndex: 1,
        }}
      >
        {/* Badge: tramo + rol */}
        <div
          style={{
            transform: `scale(${badgeIn})`,
            opacity: badgeIn,
            background: `${accent}1f`,
            border: `1px solid ${accent}66`,
            borderRadius: "9999px",
            padding: "10px 26px",
            fontSize: "20px",
            fontWeight: 700,
            letterSpacing: "0.12em",
            textTransform: "uppercase",
            color: accent,
          }}
        >
          Integrante {index} · {role}
        </div>

        {/* Nombre (opcional hasta que el equipo lo defina) */}
        {member ? (
          <div
            style={{
              marginTop: "26px",
              fontSize: "30px",
              color: "#94a3b8",
              opacity: nameIn,
              transform: `translateY(${interpolate(nameIn, [0, 1], [16, 0])}px)`,
            }}
          >
            {member}
          </div>
        ) : null}

        {/* Título del tema */}
        <h1
          style={{
            margin: member ? "10px 0 0" : "26px 0 0",
            maxWidth: "1400px",
            fontFamily: "'Space Grotesk', sans-serif",
            fontSize: "84px",
            fontWeight: 900,
            lineHeight: 1.05,
            letterSpacing: "-0.03em",
            background: `linear-gradient(to right, #ffffff, ${accent})`,
            WebkitBackgroundClip: "text",
            WebkitTextFillColor: "transparent",
            opacity: titleIn,
            transform: `translateY(${interpolate(titleIn, [0, 1], [30, 0])}px)`,
          }}
        >
          {title}
        </h1>

        {/* Subtítulo */}
        <p
          style={{
            marginTop: "24px",
            marginBottom: 0,
            maxWidth: "1000px",
            fontSize: "28px",
            lineHeight: 1.4,
            color: "#94a3b8",
            opacity: subtitleIn,
            transform: `translateY(${interpolate(subtitleIn, [0, 1], [20, 0])}px)`,
          }}
        >
          {subtitle}
        </p>

        {/* Píldoras de temas */}
        <div
          style={{
            display: "flex",
            gap: "16px",
            marginTop: "46px",
            opacity: pillsIn,
            transform: `translateY(${interpolate(pillsIn, [0, 1], [20, 0])}px)`,
          }}
        >
          {pills.map((pill, idx) => (
            <div
              key={idx}
              style={{
                background: "rgba(15, 23, 42, 0.75)",
                border: "1px solid rgba(255, 255, 255, 0.12)",
                borderRadius: "14px",
                padding: "14px 22px",
                fontSize: "20px",
                color: "#e2e8f0",
                fontFamily: "'JetBrains Mono', monospace",
                boxShadow: "0 10px 25px -5px rgba(0, 0, 0, 0.4)",
              }}
            >
              {pill}
            </div>
          ))}
        </div>
      </div>

      {/* Pie */}
      <div
        style={{
          position: "absolute",
          bottom: "56px",
          left: 0,
          right: 0,
          textAlign: "center",
          fontSize: "18px",
          letterSpacing: "0.08em",
          textTransform: "uppercase",
          color: "#475569",
          opacity: pillsIn,
        }}
      >
        SDCC · Arquitectura orientada a eventos · 4 integrantes
      </div>

      {/* Barra de progreso */}
      <div
        style={{
          position: "absolute",
          bottom: 0,
          left: 0,
          height: "5px",
          width: `${progress * 100}%`,
          background: `linear-gradient(to right, transparent, ${accent})`,
        }}
      />
    </div>
  );
};

/**
 * Intros de los cuatro tramos en el orden del guion:
 * docs/plan/GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md
 */
export const EVENT_INTROS = {
  tramo1: {
    index: "01",
    role: "Arquitectura y dominio",
    title: "Arquitectura y Flujo Exitoso",
    subtitle:
      "Database-per-Service, por qué se combina REST, gRPC y RabbitMQ, y la Saga completando un pedido (P01).",
    pills: ["Database-per-Service", "REST · gRPC · AMQP", "P01 · COMPLETED"],
    accent: "#38bdf8",
  },
  tramo2: {
    index: "02",
    role: "Mensajería y compensación",
    title: "Python, RabbitMQ y Compensación",
    subtitle:
      "payment-service en FastAPI, topología de colas durables y la Saga compensando un pago rechazado (P07, P02–P03).",
    pills: ["FastAPI · payments_db", "Exchange topic + DLQ", "P07 · COMPENSATED"],
    accent: "#34d399",
  },
  tramo3: {
    index: "03",
    role: "Servicio Go y contratos",
    title: "Go, gRPC y Pact V4",
    subtitle:
      "fulfillment-service hexagonal: PrepareOrder idempotente, GetPreparationStatus y contratos de eventos (P09, P10).",
    pills: ["gRPC · HTTP/2 + Protobuf", "Hexagonal · Go", "Pact V4"],
    accent: "#a78bfa",
  },
  tramo4: {
    index: "04",
    role: "Consistencia e integración",
    title: "Outbox, Idempotencia y DLQ",
    subtitle:
      "Outbox con publisher confirms, Inbox UNIQUE event_id, recuperación del broker y cierre del video (P08, P04/P06).",
    pills: ["Outbox → ACK", "Inbox · UNIQUE event_id", "P08 / P04 / P06"],
    accent: "#f472b6",
  },
} satisfies Record<string, MemberIntroProps>;
