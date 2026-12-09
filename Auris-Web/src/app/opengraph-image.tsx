import { ImageResponse } from "next/og";
import { site } from "@/content/site";

export const alt = `${site.name}: ${site.headline}`;
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

export default function OpenGraphImage() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "center",
          padding: "0 90px",
          background: "#171513",
          color: "#f3eee8",
          fontFamily: "Georgia, serif",
        }}
      >
        <div style={{ fontSize: 40, fontStyle: "italic", color: "#d07a63" }}>{site.name}</div>
        <div style={{ fontSize: 84, lineHeight: 1.05, marginTop: 28, letterSpacing: -2 }}>
          Turn any book into an audiobook, on your Mac.
        </div>
        <div style={{ fontSize: 30, marginTop: 36, color: "#b4aaa0", fontFamily: "sans-serif" }}>
          Free · Private · Runs entirely on-device
        </div>
      </div>
    ),
    size,
  );
}
