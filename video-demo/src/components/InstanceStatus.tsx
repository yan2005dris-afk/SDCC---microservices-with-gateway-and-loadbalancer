import React from "react";
import { motion } from "framer-motion";

interface Instance {
  id: string;
  port: number;
  alive: boolean;
}

interface InstanceStatusProps {
  instances: Instance[];
  delay?: number;
}

export const InstanceStatus: React.FC<InstanceStatusProps> = ({
  instances,
  delay = 0,
}) => {
  return (
    <div
      style={{
        display: "flex",
        gap: "50px",
        justifyContent: "center",
        marginTop: "60px",
      }}
    >
      {instances.map((inst, idx) => (
        <motion.div
          key={inst.id}
          initial={{ opacity: 0, scale: 0.4, y: 60, rotateY: 90 }}
          animate={{ opacity: 1, scale: 1, y: 0, rotateY: 0 }}
          transition={{
            duration: 1.3,
            delay: delay + idx * 0.4,
            type: "spring",
            stiffness: 70,
            damping: 18
          }}
          style={{
            backgroundColor: inst.alive
              ? "linear-gradient(135deg, #10b981 0%, #059669 100%)"
              : "linear-gradient(135deg, #ef4444 0%, #dc2626 100%)",
            borderRadius: "20px",
            padding: "50px 56px",
            textAlign: "center",
            minWidth: "280px",
            boxShadow: inst.alive
              ? "0 25px 70px rgba(16, 185, 129, 0.7), inset 0 1px 0 rgba(255,255,255,0.4), 0 0 40px rgba(16, 185, 129, 0.5)"
              : "0 25px 70px rgba(239, 68, 68, 0.7), inset 0 1px 0 rgba(255,255,255,0.15), 0 0 40px rgba(239, 68, 68, 0.4)",
            border: inst.alive
              ? "3px solid rgba(255, 255, 255, 0.5)"
              : "3px solid rgba(255, 255, 255, 0.3)",
            backdropFilter: "blur(15px)",
            perspective: "1000px",
          }}
        >
          <motion.div
            animate={{
              textShadow: inst.alive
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
              marginBottom: "20px",
              fontFamily: "'Poppins', sans-serif",
              letterSpacing: "-0.02em",
            }}
          >
            {inst.id}
          </motion.div>
          <motion.div
            animate={{ opacity: [0.9, 1, 0.9] }}
            transition={{ duration: 2, repeat: Infinity }}
            style={{
              fontSize: "32px",
              color: "rgba(255, 255, 255, 0.98)",
              marginBottom: "28px",
              fontWeight: 700,
              letterSpacing: "0.1em",
              fontFamily: "'JetBrains Mono', monospace",
            }}
          >
            :{inst.port}
          </motion.div>
          <motion.div
            animate={{
              scale: inst.alive ? [1, 1.15, 1] : 1,
              textShadow: inst.alive
                ? [
                    "0 0 10px rgba(0, 0, 0, 0.3)",
                    "0 0 20px rgba(255, 255, 255, 0.5)",
                    "0 0 10px rgba(0, 0, 0, 0.3)"
                  ]
                : "0 4px 12px rgba(0, 0, 0, 0.4)"
            }}
            transition={{
              scale: { repeat: inst.alive ? Infinity : 0, duration: 2 },
              textShadow: { repeat: inst.alive ? Infinity : 0, duration: 2 }
            }}
            style={{
              fontSize: "44px",
              fontWeight: 900,
              color: "#ffffff",
              textTransform: "uppercase",
              letterSpacing: "0.1em",
              fontFamily: "'Poppins', sans-serif",
            }}
          >
            {inst.alive ? "🟢 UP" : "🔴 DOWN"}
          </motion.div>
        </motion.div>
      ))}
    </div>
  );
};
