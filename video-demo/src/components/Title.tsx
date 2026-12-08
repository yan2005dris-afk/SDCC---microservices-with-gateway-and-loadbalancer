import React from "react";
import { motion } from "framer-motion";

interface TitleProps {
  main: string;
  sub?: string;
  delay?: number;
}

export const Title: React.FC<TitleProps> = ({ main, sub, delay = 0 }) => {
  return (
    <div style={{ textAlign: "center", width: "100%" }}>
      <motion.h1
        initial={{ opacity: 0, y: -80, scale: 0.7, rotateX: 90 }}
        animate={{ opacity: 1, y: 0, scale: 1, rotateX: 0 }}
        transition={{
          duration: 1.2,
          delay,
          type: "spring",
          stiffness: 60,
          damping: 25,
        }}
        style={{
          fontSize: "96px",
          fontWeight: 900,
          margin: "0 0 32px 0",
          color: "#f0f9ff",
          lineHeight: 1.05,
          letterSpacing: "-0.03em",
          textShadow: "0 8px 32px rgba(15, 23, 42, 0.6), 0 0 20px rgba(96, 165, 250, 0.4)",
          background: "linear-gradient(135deg, #60a5fa 0%, #f0f9ff 50%, #e0f2fe 100%)",
          backgroundClip: "text",
          WebkitBackgroundClip: "text",
          WebkitTextFillColor: "transparent",
          fontFamily: "'Space Grotesk', sans-serif",
          perspective: "1000px",
        }}
      >
        {main}
      </motion.h1>

      {sub && (
        <motion.div
          initial={{ opacity: 0, y: -40, scale: 0.8 }}
          animate={{ opacity: 1, y: 0, scale: 1 }}
          transition={{
            duration: 1,
            delay: delay + 0.3,
            type: "spring",
            stiffness: 70,
            damping: 22,
          }}
        >
          <motion.p
            animate={{
              textShadow: [
                "0 0 10px rgba(96, 165, 250, 0.3)",
                "0 0 30px rgba(96, 165, 250, 0.6)",
                "0 0 10px rgba(96, 165, 250, 0.3)"
              ]
            }}
            transition={{ duration: 3, repeat: Infinity }}
            style={{
              fontSize: "44px",
              fontWeight: 600,
              margin: 0,
              color: "#cbd5e1",
              letterSpacing: "-0.01em",
              fontFamily: "'Poppins', sans-serif",
            }}
          >
            {sub}
          </motion.p>
        </motion.div>
      )}
    </div>
  );
};
