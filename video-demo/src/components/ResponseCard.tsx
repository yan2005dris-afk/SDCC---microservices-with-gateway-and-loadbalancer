import React from "react";
import { motion } from "framer-motion";

interface ResponseCardProps {
  status: number;
  instanceId: string;
  databaseNode?: string;
  replicationLag?: number;
  delay?: number;
}

export const ResponseCard: React.FC<ResponseCardProps> = ({
  status,
  instanceId,
  databaseNode,
  replicationLag,
  delay = 0,
}) => {
  const statusColor = status === 200 ? "#10b981" : "#ef4444";
  const statusBg = status === 200
    ? "linear-gradient(135deg, rgba(16, 185, 129, 0.15) 0%, rgba(16, 185, 129, 0.05) 100%)"
    : "linear-gradient(135deg, rgba(239, 68, 68, 0.15) 0%, rgba(239, 68, 68, 0.05) 100%)";

  return (
    <motion.div
      initial={{ opacity: 0, x: 80, scale: 0.7, rotateX: 60 }}
      animate={{ opacity: 1, x: 0, scale: 1, rotateX: 0 }}
      exit={{ opacity: 0, x: -80 }}
      transition={{
        duration: 0.8,
        delay,
        type: "spring",
        stiffness: 100,
        damping: 22
      }}
      style={{
        background: statusBg,
        border: `4px solid ${statusColor}`,
        borderRadius: "16px",
        padding: "28px 32px",
        marginBottom: "0px",
        fontSize: "16px",
        boxShadow: `0 15px 50px ${statusColor}44, inset 0 1px 0 rgba(255,255,255,0.15)`,
        backdropFilter: "blur(8px)",
        perspective: "1000px",
      }}
    >
      <div style={{ display: "grid", gap: "16px" }}>
        <motion.div
          animate={{
            scale: [1, 1.08, 1],
            textShadow: [
              `0 0 10px ${statusColor}66`,
              `0 0 25px ${statusColor}99`,
              `0 0 10px ${statusColor}66`
            ]
          }}
          transition={{
            repeat: Infinity,
            duration: 2.5,
            delay
          }}
          style={{
            color: statusColor,
            fontWeight: 900,
            fontSize: "24px",
            letterSpacing: "0.08em",
            fontFamily: "'Poppins', sans-serif",
          }}
        >
          ✓ HTTP {status} {status === 200 ? "OK" : "ERROR"}
        </motion.div>

        <motion.div
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          transition={{ delay: delay + 0.1 }}
          style={{
            color: "#e2e8f0",
            paddingLeft: "12px",
            fontSize: "18px",
            fontFamily: "'JetBrains Mono', monospace",
            fontWeight: 500,
          }}
        >
          <span style={{ color: "#94a3b8", fontWeight: 400 }}>X-Instance-Id</span>
          <span style={{ color: "#cbd5e1" }}> → </span>
          <motion.span
            animate={{
              scale: [1, 1.05, 1],
              color: ["#60a5fa", "#93c5fd", "#60a5fa"]
            }}
            transition={{ repeat: Infinity, duration: 2.5, delay }}
            style={{
              color: "#60a5fa",
              fontWeight: 700,
              backgroundColor: "rgba(96, 165, 250, 0.25)",
              padding: "6px 10px",
              borderRadius: "6px",
              display: "inline-block",
              fontSize: "18px",
              marginLeft: "8px",
              textShadow: "0 0 8px rgba(96, 165, 250, 0.4)",
            }}
          >
            {instanceId}
          </motion.span>
        </motion.div>

        {databaseNode && (
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            transition={{ delay: delay + 0.2 }}
            style={{
              color: "#e2e8f0",
              paddingLeft: "12px",
              fontSize: "18px",
              fontFamily: "'JetBrains Mono', monospace",
              fontWeight: 500,
            }}
          >
            <span style={{ color: "#94a3b8", fontWeight: 400 }}>X-Database-Node</span>
            <span style={{ color: "#cbd5e1" }}> → </span>
            <motion.span
              animate={{
                scale: [1, 1.05, 1],
                color: ["#fbbf24", "#fcd34d", "#fbbf24"]
              }}
              transition={{ repeat: Infinity, duration: 2.5, delay }}
              style={{
                color: "#fbbf24",
                fontWeight: 700,
                backgroundColor: "rgba(251, 191, 36, 0.25)",
                padding: "6px 10px",
                borderRadius: "6px",
                display: "inline-block",
                fontSize: "18px",
                marginLeft: "8px",
                textShadow: "0 0 8px rgba(251, 191, 36, 0.4)",
              }}
            >
              {databaseNode}
            </motion.span>
          </motion.div>
        )}

        {replicationLag !== undefined && (
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            transition={{ delay: delay + 0.3 }}
            style={{
              color: "#e2e8f0",
              paddingLeft: "12px",
              fontSize: "18px",
              fontFamily: "'JetBrains Mono', monospace",
              fontWeight: 500,
            }}
          >
            <span style={{ color: "#94a3b8", fontWeight: 400 }}>Lag</span>
            <span style={{ color: "#cbd5e1" }}> → </span>
            <motion.span
              animate={{
                scale: [1, 1.05, 1],
                color: ["#ec4899", "#f472b6", "#ec4899"]
              }}
              transition={{ repeat: Infinity, duration: 2.5, delay }}
              style={{
                color: "#ec4899",
                fontWeight: 700,
                backgroundColor: "rgba(236, 72, 153, 0.25)",
                padding: "6px 10px",
                borderRadius: "6px",
                display: "inline-block",
                fontSize: "18px",
                marginLeft: "8px",
                textShadow: "0 0 8px rgba(236, 72, 153, 0.4)",
              }}
            >
              {replicationLag}ms
            </motion.span>
          </motion.div>
        )}
      </div>
    </motion.div>
  );
};
