import React from "react";
import { Composition } from "remotion";
import { AndySection } from "./sequences/andy-section";
import "./fonts.css";

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="AndySection"
      component={AndySection}
      durationInFrames={1800}
      fps={30}
      width={1920}
      height={1080}
      defaultProps={{}}
    />
  );
};
