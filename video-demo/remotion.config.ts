import { Config } from "@remotion/cli/config";

Config.setVideoImageFormat("jpeg");
Config.setCodec("h264");
Config.setCrf(18);
Config.setPixelFormat("yuv420p");

export const fps = 30;
export const durationInFrames = 9000; // 5 minutos
export const width = 1920;
export const height = 1080;
