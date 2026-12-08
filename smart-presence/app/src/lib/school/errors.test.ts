import { describe, expect, it } from "vitest";
import { friendlyDbError } from "./errors";

describe("messages d'erreur", () => {
  it("nos messages en français passent tels quels", () => {
    expect(friendlyDbError("Réservé à l'agent de scan, au secrétariat et à la direction"))
      .toBe("Réservé à l'agent de scan, au secrétariat et à la direction");
  });
  it("jamais de texte technique à l'écran", () => {
    for (const m of ["TypeError: fetch failed", "FetchError: ECONNRESET", "Network timeout", "relation x does not exist"]) {
      expect(friendlyDbError(m)).toBe("Le service est momentanément indisponible. Réessayez dans quelques minutes.");
    }
  });
});
