import React from "react";
import { useCurrentFrame, useVideoConfig, Sequence } from "remotion";
import { motion } from "framer-motion";
import { Slide } from "../components/Slide";
import { Title } from "../components/Title";
import { InstanceStatus } from "../components/InstanceStatus";
import { ResponseCard } from "../components/ResponseCard";

const fps = 30;

// Scene 1: Intro + order-service fall
const InstanceFailureScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();

  // Timeline:
  // 0-90: Intro text
  // 90-180: Show 2 instances UP
  // 180-240: Instance 1 falls (animation)
  // 240-540: Show 4 requests all going to instance 2
  // 540-600: Instance 1 recovers (animation)
  // 600-900: Show requests alternating again

  if (frame < 90) {
    return (
      <Slide bgColor="#0f172a">
        <Title
          main="Caída y Recuperación"
          sub="¿Qué pasa cuando algo falla?"
          delay={0}
        />
      </Slide>
    );
  }

  if (frame >= 90 && frame < 180) {
    return (
      <Slide bgColor="#0f172a">
        <Title main="Scenario 1: order-service-1 cae" sub="" delay={0} />
        <motion.div
          initial={{ opacity: 0, y: -20 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.8 }}
          style={{
            marginTop: "50px",
            fontSize: "36px",
            fontWeight: 600,
            color: "#e0f2fe",
            fontFamily: "'Poppins', sans-serif",
            textShadow: "0 4px 12px rgba(96, 165, 250, 0.3)",
          }}
        >
          <p style={{ margin: 0 }}>Dos instancias de order-service en UP</p>
        </motion.div>
        <InstanceStatus
          instances={[
            { id: "order-service-1", port: 8081, alive: true },
            { id: "order-service-2", port: 8083, alive: true },
          ]}
          delay={0}
        />
      </Slide>
    );
  }

  if (frame >= 180 && frame < 300) {
    const progress = (frame - 180) / 120;
    return (
      <Slide bgColor="#0f172a">
        <Title main="docker stop order-service-1" sub="" delay={0} />
        <motion.div
          initial={{ opacity: 0, y: -20 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.8 }}
          style={{
            marginTop: "50px",
            fontSize: "36px",
            fontWeight: 600,
            color: "#fecaca",
            fontFamily: "'Poppins', sans-serif",
            textShadow: "0 4px 12px rgba(239, 68, 68, 0.4)",
          }}
        >
          <p style={{ margin: 0 }}>⚠️ La instancia 1 se apaga</p>
        </motion.div>
        <InstanceStatus
          instances={[
            { id: "order-service-1", port: 8081, alive: progress < 0.7 },
            { id: "order-service-2", port: 8083, alive: true },
          ]}
          delay={0}
        />
      </Slide>
    );
  }

  if (frame >= 300 && frame < 600) {
    const requestNum = Math.floor((frame - 300) / 75) + 1;
    return (
      <Slide bgColor="#0f172a">
        <div
          style={{
            display: "flex",
            gap: "50px",
            alignItems: "center",
            justifyContent: "space-between",
            height: "100%",
            width: "100%",
            padding: "40px 60px",
            boxSizing: "border-box",
          }}
        >
          {/* Columna izquierda: Título fijo */}
          <motion.div
            initial={{ opacity: 0, x: -50 }}
            animate={{ opacity: 1, x: 0 }}
            transition={{ duration: 1, delay: 0.2 }}
            style={{
              flex: "0 0 auto",
              minWidth: "420px",
              display: "flex",
              flexDirection: "column",
              justifyContent: "center",
            }}
          >
            <div
              style={{
                fontSize: "56px",
                fontWeight: 900,
                color: "#f0f9ff",
                lineHeight: 1.15,
                marginBottom: "32px",
                fontFamily: "'Space Grotesk', sans-serif",
                background: "linear-gradient(135deg, #60a5fa 0%, #f0f9ff 50%, #e0f2fe 100%)",
                backgroundClip: "text",
                WebkitBackgroundClip: "text",
                WebkitTextFillColor: "transparent",
              }}
            >
              Enviamos 4 peticiones
            </div>
            <div
              style={{
                fontSize: "32px",
                fontWeight: 600,
                color: "#cbd5e1",
                fontFamily: "'Poppins', sans-serif",
              }}
            >
              <span style={{ color: "#fbbf24" }}>GET /api/orders</span>
              <div style={{ marginTop: "16px", fontSize: "28px" }}>
                ✓ Todas a instancia 2
              </div>
            </div>
          </motion.div>

          {/* Columna derecha: Cuadros cargando */}
          <div
            style={{
              flex: 1,
              minWidth: "380px",
              maxWidth: "520px",
              display: "flex",
              flexDirection: "column",
              gap: "10px",
            }}
          >
            {[1, 2, 3, 4].map((req) => (
              <motion.div
                key={req}
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
              >
                {req <= requestNum ? (
                  <ResponseCard
                    status={200}
                    instanceId="order-service-2:8083"
                    delay={0}
                  />
                ) : (
                  <motion.div
                    initial={{ opacity: 0, scale: 0.8 }}
                    animate={{ opacity: 0.5, scale: 1 }}
                    transition={{ duration: 0.5 }}
                    style={{
                      color: "#94a3b8",
                      marginBottom: "8px",
                      fontSize: "26px",
                      paddingLeft: "16px",
                      fontWeight: 500,
                      fontFamily: "'Poppins', sans-serif",
                      textShadow: "0 2px 8px rgba(148, 163, 184, 0.3)",
                    }}
                  >
                    ⏳ Petición {req}...
                  </motion.div>
                )}
              </motion.div>
            ))}
          </div>
        </div>
      </Slide>
    );
  }

  if (frame >= 600 && frame < 720) {
    return (
      <Slide bgColor="#0f172a">
        <Title main="docker start order-service-1" sub="" delay={0} />
        <motion.div
          initial={{ opacity: 0, y: -20 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.8 }}
          style={{
            marginTop: "50px",
            fontSize: "36px",
            fontWeight: 600,
            color: "#bfdbfe",
            fontFamily: "'Poppins', sans-serif",
            textShadow: "0 4px 12px rgba(96, 165, 250, 0.3)",
          }}
        >
          <p style={{ margin: 0 }}>✅ La instancia se recupera en Eureka</p>
        </motion.div>
        <InstanceStatus
          instances={[
            { id: "order-service-1", port: 8081, alive: true },
            { id: "order-service-2", port: 8083, alive: true },
          ]}
          delay={0}
        />
      </Slide>
    );
  }

  return (
    <Slide bgColor="#0f172a">
      <Title main="Round-robin reanudado" sub="" delay={0} />
      <motion.div
        initial={{ opacity: 0, y: -20 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.8 }}
        style={{
          marginTop: "40px",
          fontSize: "32px",
          fontWeight: 600,
          color: "#c7d2e0",
          fontFamily: "'Poppins', sans-serif",
          textShadow: "0 2px 8px rgba(96, 165, 250, 0.2)",
          marginBottom: "60px",
        }}
      >
        Las instancias alternan nuevamente
      </motion.div>
      <div style={{ marginTop: "20px", maxWidth: "700px", width: "100%", display: "flex", flexDirection: "column", gap: "24px" }}>
        <ResponseCard
          status={200}
          instanceId="order-service-1:8081"
          delay={0}
        />
        <ResponseCard
          status={200}
          instanceId="order-service-2:8083"
          delay={0.1}
        />
        <ResponseCard
          status={200}
          instanceId="order-service-1:8081"
          delay={0.2}
        />
      </div>
    </Slide>
  );
};

// Scene 2: Replica fall
const ReplicaFailureScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();

  if (frame < 90) {
    return (
      <Slide bgColor="#1a0f2e">
        <Title
          main="Scenario 2: PostgreSQL REPLICA_1 cae"
          sub=""
          delay={0}
        />
      </Slide>
    );
  }

  if (frame >= 90 && frame < 180) {
    const replicas = [
      { name: "PRIMARY", port: "5432", alive: true },
      { name: "REPLICA_1", port: "5433", alive: false },
      { name: "REPLICA_2", port: "5434", alive: true },
    ];

    return (
      <Slide bgColor="#1a0f2e">
        <Title main="docker stop postgres-replica1" sub="¿Qué pasa con las lecturas?" delay={0} />
        <div
          style={{
            marginTop: "80px",
            display: "flex",
            gap: "60px",
            justifyContent: "center",
            flexWrap: "wrap",
          }}
        >
          {replicas.map((replica, idx) => (
            <motion.div
              key={replica.name}
              initial={{ opacity: 0, scale: 0.4, y: 60 }}
              animate={{ opacity: 1, scale: 1, y: 0 }}
              transition={{
                duration: 1.3,
                delay: idx * 0.3,
                type: "spring",
                stiffness: 70,
                damping: 18
              }}
              style={{
                backgroundColor: replica.alive
                  ? "linear-gradient(135deg, #10b981 0%, #059669 100%)"
                  : "linear-gradient(135deg, #ef4444 0%, #dc2626 100%)",
                borderRadius: "20px",
                padding: "50px 60px",
                textAlign: "center",
                minWidth: "280px",
                boxShadow: replica.alive
                  ? "0 25px 70px rgba(16, 185, 129, 0.7), 0 0 40px rgba(16, 185, 129, 0.5)"
                  : "0 25px 70px rgba(239, 68, 68, 0.7), 0 0 40px rgba(239, 68, 68, 0.4)",
                border: replica.alive
                  ? "3px solid rgba(255, 255, 255, 0.5)"
                  : "3px solid rgba(255, 255, 255, 0.3)",
                backdropFilter: "blur(15px)",
                perspective: "1000px",
              }}
            >
              <motion.div
                animate={{
                  textShadow: replica.alive
                    ? [
                        "0 4px 12px rgba(0, 0, 0, 0.3)",
                        "0 8px 24px rgba(0, 0, 0, 0.5)",
                        "0 4px 12px rgba(0, 0, 0, 0.3)"
                      ]
                    : "0 4px 12px rgba(0, 0, 0, 0.3)"
                }}
                transition={{ duration: 2.5, repeat: Infinity }}
                style={{
                  fontSize: "52px",
                  fontWeight: 900,
                  color: "#ffffff",
                  marginBottom: "16px",
                  fontFamily: "'Poppins', sans-serif",
                  letterSpacing: "-0.02em",
                }}
              >
                {replica.name}
              </motion.div>

              <motion.div
                animate={{ opacity: [0.9, 1, 0.9] }}
                transition={{ duration: 2, repeat: Infinity }}
                style={{
                  fontSize: "28px",
                  color: "rgba(255, 255, 255, 0.98)",
                  marginBottom: "24px",
                  fontWeight: 700,
                  letterSpacing: "0.1em",
                  fontFamily: "'JetBrains Mono', monospace",
                }}
              >
                :{replica.port}
              </motion.div>

              <motion.div
                animate={{
                  scale: replica.alive ? [1, 1.15, 1] : 1,
                  textShadow: replica.alive
                    ? [
                        "0 0 10px rgba(0, 0, 0, 0.3)",
                        "0 0 20px rgba(255, 255, 255, 0.5)",
                        "0 0 10px rgba(0, 0, 0, 0.3)"
                      ]
                    : "0 4px 12px rgba(0, 0, 0, 0.4)"
                }}
                transition={{
                  scale: { repeat: replica.alive ? Infinity : 0, duration: 2 },
                  textShadow: { repeat: replica.alive ? Infinity : 0, duration: 2 }
                }}
                style={{
                  fontSize: "40px",
                  fontWeight: 900,
                  color: "#ffffff",
                  textTransform: "uppercase",
                  letterSpacing: "0.1em",
                  fontFamily: "'Poppins', sans-serif",
                }}
              >
                {replica.alive ? "🟢 UP" : "🔴 DOWN"}
              </motion.div>
            </motion.div>
          ))}
        </div>
      </Slide>
    );
  }

  if (frame >= 180 && frame < 420) {
    const requestNum = Math.floor((frame - 180) / 60) + 1;
    return (
      <Slide bgColor="#1a0f2e">
        <div
          style={{
            display: "flex",
            gap: "50px",
            alignItems: "center",
            justifyContent: "space-between",
            height: "100%",
            width: "100%",
            padding: "40px 60px",
            boxSizing: "border-box",
          }}
        >
          {/* Columna izquierda: Título fijo */}
          <motion.div
            initial={{ opacity: 0, x: -50 }}
            animate={{ opacity: 1, x: 0 }}
            transition={{ duration: 1, delay: 0.2 }}
            style={{
              flex: "0 0 auto",
              minWidth: "420px",
              display: "flex",
              flexDirection: "column",
              justifyContent: "center",
            }}
          >
            <div
              style={{
                fontSize: "56px",
                fontWeight: 900,
                color: "#f0f9ff",
                lineHeight: 1.15,
                marginBottom: "32px",
                fontFamily: "'Space Grotesk', sans-serif",
                background: "linear-gradient(135deg, #fbbf24 0%, #fca5a5 50%, #f0f9ff 100%)",
                backgroundClip: "text",
                WebkitBackgroundClip: "text",
                WebkitTextFillColor: "transparent",
              }}
            >
              Enviamos 4 lecturas
            </div>
            <div
              style={{
                fontSize: "32px",
                fontWeight: 600,
                color: "#cbd5e1",
                fontFamily: "'Poppins', sans-serif",
              }}
            >
              <span style={{ color: "#fbbf24" }}>SELECT * FROM</span>
              <div style={{ marginTop: "16px", fontSize: "28px" }}>
                ✓ Todas a REPLICA_2
              </div>
            </div>
          </motion.div>

          {/* Columna derecha: Cuadros cargando */}
          <div
            style={{
              flex: 1,
              minWidth: "380px",
              maxWidth: "520px",
              display: "flex",
              flexDirection: "column",
              gap: "10px",
            }}
          >
            {[1, 2, 3, 4].map((req) => (
              <motion.div
                key={req}
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
              >
                {req <= requestNum ? (
                  <ResponseCard
                    status={200}
                    instanceId="order-service-2:8083"
                    databaseNode="REPLICA_2"
                    replicationLag={2}
                    delay={0}
                  />
                ) : (
                  <motion.div
                    initial={{ opacity: 0, scale: 0.8 }}
                    animate={{ opacity: 0.5, scale: 1 }}
                    transition={{ duration: 0.5 }}
                    style={{
                      color: "#94a3b8",
                      marginBottom: "8px",
                      fontSize: "26px",
                      paddingLeft: "16px",
                      fontWeight: 500,
                      fontFamily: "'Poppins', sans-serif",
                      textShadow: "0 2px 8px rgba(148, 163, 184, 0.3)",
                    }}
                  >
                    ⏳ Petición {req}...
                  </motion.div>
                )}
              </motion.div>
            ))}
          </div>
        </div>
      </Slide>
    );
  }

  if (frame >= 420 && frame < 540) {
    return (
      <Slide bgColor="#1a0f2e">
        <Title main="docker start postgres-replica1" sub="" delay={0} />
        <motion.div
          animate={{ opacity: [0.7, 1, 0.7] }}
          transition={{ duration: 2, repeat: Infinity }}
          style={{
            marginTop: "80px",
            fontSize: "36px",
            fontWeight: 600,
            color: "#fca5a5",
            fontFamily: "'Poppins', sans-serif",
            textShadow: "0 4px 12px rgba(252, 165, 165, 0.4)",
          }}
        >
          <p style={{ margin: 0 }}>⏳ Esperando 2 health checks (≈4 segundos)...</p>
        </motion.div>
      </Slide>
    );
  }

  return (
    <Slide bgColor="#1a0f2e">
      <Title main="REPLICA_1 está de vuelta" sub="" delay={0} />
      <motion.div
        initial={{ opacity: 0, y: -20 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.8 }}
        style={{
          marginTop: "40px",
          fontSize: "32px",
          fontWeight: 600,
          color: "#c7d2e0",
          fontFamily: "'Poppins', sans-serif",
          textShadow: "0 2px 8px rgba(96, 165, 250, 0.2)",
          marginBottom: "60px",
        }}
      >
        Las réplicas alternan nuevamente
      </motion.div>
      <div style={{ marginTop: "20px", maxWidth: "700px", width: "100%", display: "flex", flexDirection: "column", gap: "24px" }}>
        <ResponseCard
          status={200}
          instanceId="order-service-1:8081"
          databaseNode="REPLICA_1"
          replicationLag={1}
          delay={0}
        />
        <ResponseCard
          status={200}
          instanceId="order-service-2:8083"
          databaseNode="REPLICA_2"
          replicationLag={2}
          delay={0.1}
        />
      </div>
    </Slide>
  );
};

export const AndySection: React.FC = () => {
  return (
    <>
      <Sequence from={0} durationInFrames={900}>
        <InstanceFailureScene />
      </Sequence>
      <Sequence from={900} durationInFrames={900}>
        <ReplicaFailureScene />
      </Sequence>
    </>
  );
};
