import { ImageResponse } from "next/og";
import { SHARE_IMAGE_ALT } from "@/lib/site";

// Share preview for every route. A text wordmark, not the logo image: the logo's
// tagline names Kenya Airways, which would contradict the independence notice
// (PRODUCT.md). next/og renders Geist Regular by default, so no font is loaded
// and no weight above 400 is asked for.
export const alt = SHARE_IMAGE_ALT;
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

const CRIMSON = "#ED1C24";
const COD_GRAY = "#0D0D0D";

export default function Image() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          background: COD_GRAY,
          color: "#FFFFFF",
          padding: "72px 80px 64px",
          borderLeft: `16px solid ${CRIMSON}`,
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 18, fontSize: 40, letterSpacing: -0.5 }}>
          <div style={{ width: 22, height: 22, background: CRIMSON }} />
          AlumniKonneQt
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 24 }}>
          <div style={{ fontSize: 72, lineHeight: 1.1, letterSpacing: -1.5 }}>
            Mentorship for Kenya Airways alumni
          </div>
          <div style={{ fontSize: 30, lineHeight: 1.4, color: "#C9C9C9", maxWidth: 900 }}>
            Find a Mentor who understands your field, see the skills you share and make an introduction.
          </div>
        </div>
        <div
          style={{
            display: "flex",
            fontSize: 22,
            color: "#A6A6A6",
            borderTop: "1px solid #333333",
            paddingTop: 24,
          }}
        >
          Independent academic prototype, Strathmore University. Not an official Kenya Airways product.
        </div>
      </div>
    ),
    size,
  );
}
