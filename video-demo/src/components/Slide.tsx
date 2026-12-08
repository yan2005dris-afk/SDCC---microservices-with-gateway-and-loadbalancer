import React from "react";
import { motion } from "framer-motion";

interface SlideProps {
  children: React.ReactNode;
  bgColor?: string;
  delay?: number;
}

export const Slide: React.FC<SlideProps> = ({
  children,
  bgColor = "#0f172a",
  delay = 0,
}) => {
  return (
    <motion.div
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.8, delay }}
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        flexDirection: "column",
        justifyContent: "center",
        alignItems: "center",
        background: `linear-gradient(135deg, ${bgColor} 0%, ${bgColor}dd 100%)`,
        padding: "80px",
        boxSizing: "border-box",
        fontFamily: "'Inter', '-apple-system', 'BlinkMacSystemFont', sans-serif",
        color: "#e2e8f0",
        position: "relative",
        overflow: "hidden",
      }}
    >
      {/* Background gradient effect */}
      <div
        style={{
          position: "absolute",
          top: "-50%",
          right: "-50%",
          width: "100%",
          height: "100%",
          background: `radial-gradient(circle, ${bgColor}44 0%, transparent 70%)`,
          pointerEvents: "none",
        }}
      />
      <div
        style={{
          position: "relative",
          zIndex: 1,
          width: "100%",
        }}
      >
        {children}
      </div>
    </motion.div>
  );
};
