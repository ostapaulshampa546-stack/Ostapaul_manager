import type { Metadata, Viewport } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "SMART PRESENCE",
  description: "La présence des élèves par carte à QR code.",
  manifest: "/manifest.webmanifest",
};

export const viewport: Viewport = { themeColor: "#9ad8f5", width: "device-width", initialScale: 1 };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="fr">
      <body>
        <a className="bandeau" href="/">
          <img src="/icone.svg" alt="" width={36} height={36} />
          SMART PRESENCE
        </a>
        <main>{children}</main>
      </body>
    </html>
  );
}
