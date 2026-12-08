import { describe, expect, it } from "vitest";
import { checkPhoto, jpegSize, PHOTO_MAX_BYTES } from "./photo";

/** Petit JPEG fictif : SOI, segment APP0, SOF0 (dimensions), EOI. */
function fakeJpeg(w: number, h: number, pad = 0): Uint8Array {
  const app0 = [0xff, 0xe0, 0x00, 0x10, ...new Array(14).fill(0)];
  const sof = [0xff, 0xc0, 0x00, 0x11, 0x08, h >> 8, h & 255, w >> 8, w & 255, 0x03, ...new Array(9).fill(0)];
  return new Uint8Array([0xff, 0xd8, ...app0, ...sof, ...new Array(pad).fill(0), 0xff, 0xd9]);
}

describe("photos", () => {
  it("lit les dimensions d'un JPEG", () => {
    expect(jpegSize(fakeJpeg(450, 600))).toEqual({ width: 450, height: 600 });
  });
  it("accepte une photo 450 × 600", () => {
    expect(checkPhoto(fakeJpeg(450, 600))).toBeNull();
  });
  it("refuse ce qui n'est pas un JPEG (ex. page web déguisée)", () => {
    expect(checkPhoto(new TextEncoder().encode("<html><script>alert(1)</script>"))).toMatch(/JPEG/);
  });
  it("refuse une photo trop lourde ou aux dimensions anormales", () => {
    expect(checkPhoto(fakeJpeg(450, 600, PHOTO_MAX_BYTES))).toMatch(/lourde/);
    expect(checkPhoto(fakeJpeg(8000, 8000))).toMatch(/Dimensions/);
    expect(checkPhoto(new Uint8Array())).toMatch(/Aucune/);
  });
});
