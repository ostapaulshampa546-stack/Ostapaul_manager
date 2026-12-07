import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "SMART PRESENCE",
    short_name: "Présence",
    description: "La présence des élèves par carte à QR code.",
    start_url: "/accueil",
    display: "standalone",
    background_color: "#fce4ec",
    theme_color: "#9ad8f5",
    lang: "fr",
    icons: [{ src: "/icone.svg", sizes: "any", type: "image/svg+xml", purpose: "any" }],
  };
}
