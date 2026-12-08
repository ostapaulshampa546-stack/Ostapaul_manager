import { randomBytes } from "node:crypto";
import QRCode from "qrcode";
import { describe, expect, it } from "vitest";
import { qrPath } from "./qr";

const token = () => randomBytes(32).toString("base64url");

describe("QR de la carte", () => {
  it("un jeton de 256 bits tient dans un petit QR (version 3 ou 4 : 29 ou 33 modules), facile à scanner", () => {
    for (let i = 0; i < 200; i++) {
      const t = token();
      expect(t).toHaveLength(43);
      expect([29, 33]).toContain(qrPath(t).size);
    }
  });
  it("le tracé reproduit exactement les modules noirs du QR", () => {
    const t = token();
    const { size, d } = qrPath(t);
    const dark = QRCode.create(t, { errorCorrectionLevel: "M" }).modules.data.reduce((n: number, v: number) => n + (v ? 1 : 0), 0);
    const drawn = [...d.matchAll(/h(\d+)/g)].reduce((n, m) => n + Number(m[1]), 0);
    expect(drawn).toBe(dark);
    expect(size * size).toBeGreaterThan(dark);
  });
  it("refuse tout autre contenu (nom, lien…)", () => {
    expect(() => qrPath("https://exemple.invalid/eleve/123")).toThrow();
    expect(() => qrPath("KABONGO Grâce")).toThrow();
  });
});
