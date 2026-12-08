import QRCode from "qrcode";

/**
 * QR de la carte : contient SEULEMENT le jeton aléatoire (256 bits, 43 caractères).
 * Ni nom, ni matricule, ni lien. Rendu en un seul tracé SVG (net à l'impression).
 * Correction d'erreur « M » : la carte reste lisible un peu abîmée ou salie.
 */
export type QrPath = { size: number; d: string };

export const TOKEN_FORMAT = /^[A-Za-z0-9_-]{43}$/;

export function qrPath(token: string): QrPath {
  if (!TOKEN_FORMAT.test(token)) throw new Error("Jeton de carte invalide");
  const qr = QRCode.create(token, { errorCorrectionLevel: "M" });
  const { size, data } = qr.modules;
  let d = "";
  for (let y = 0; y < size; y++) {
    let x = 0;
    while (x < size) {
      if (!data[y * size + x]) { x++; continue; }
      const start = x;
      while (x < size && data[y * size + x]) x++;
      d += `M${start} ${y}h${x - start}v1h${start - x}z`;
    }
  }
  return { size, d };
}
