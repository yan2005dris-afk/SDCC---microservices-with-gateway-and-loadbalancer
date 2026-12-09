import React from "react";

type TerminalWindowProps = {
  children: React.ReactNode;
  title?: React.ReactNode;
  titlePlacement?: "left" | "center";
  rightContent?: React.ReactNode;
  lightSize?: number;
  style?: React.CSSProperties;
  headerStyle?: React.CSSProperties;
  titleStyle?: React.CSSProperties;
};

export const TerminalWindow: React.FC<TerminalWindowProps> = ({
  children,
  title,
  titlePlacement = "left",
  rightContent,
  lightSize = 12,
  style,
  headerStyle,
  titleStyle,
}) => {
  const isCentered = titlePlacement === "center";

  return (
    <div
      style={{
        background: "#05080f",
        border: "1px solid #1e293b",
        borderRadius: 18,
        padding: 18,
        display: "flex",
        flexDirection: "column",
        fontFamily: "'JetBrains Mono', 'Fira Code', monospace",
        boxShadow: "0 20px 40px rgba(0,0,0,0.6)",
        position: "relative",
        ...style,
      }}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          position: "relative",
          borderBottom: "1px solid #1e293b",
          paddingBottom: 10,
          marginBottom: 10,
          ...headerStyle,
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
          }}
        >
          {["#ef4444", "#f59e0b", "#10b981"].map((color) => (
            <div key={color} style={{ width: lightSize, height: lightSize, borderRadius: "50%", background: color }} />
          ))}
          {!isCentered && title != null && (
            <div style={{ fontSize: 11, color: "#64748b", marginLeft: 8, ...titleStyle }}>{title}</div>
          )}
        </div>
        {isCentered && title != null && (
          <div
            style={{
              position: "absolute",
              left: "50%",
              transform: "translateX(-50%)",
              maxWidth: "calc(100% - 180px)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
              fontSize: 11,
              color: "#64748b",
              textAlign: "center",
              ...titleStyle,
            }}
          >
            {title}
          </div>
        )}
        {rightContent != null && (
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "flex-end",
            }}
          >
            {rightContent}
          </div>
        )}
      </div>
      {children}
    </div>
  );
};