import { describe, expect, it } from "vitest";
import { looksLikeCard, scanView } from "./result";

const TZ = "Africa/Kinshasa";
const eleve = { student_id: "x", last_name: "KABONGO", post_name: "MUKENDI", first_name: "Grâce",
  matricule: "7EB-001/26-27", cycle: "E" as const, level: 7, section: "B" };

describe("écran de l'agent", () => {
  it("présent : vert, nom complet, classe, heure de Kinshasa", () => {
    const v = scanView({ result: "present", ...eleve, first_at: "2026-12-08T06:30:59Z" }, TZ);
    expect(v).toMatchObject({ tone: "vert", title: "Présent", name: "KABONGO MUKENDI Grâce", classCode: "7EB", time: "07:30" });
  });
  it("plus de retard : arrivé à 09:15, toujours présent (vert) avec l'heure", () => {
    expect(scanView({ result: "present", ...eleve, first_at: "2026-12-08T08:15:00Z" }, TZ))
      .toMatchObject({ tone: "vert", title: "Présent", detail: "Arrivé à 09:15" });
  });
  it("Lubumbashi : une heure de plus", () => {
    expect(scanView({ result: "present", ...eleve, first_at: "2026-12-08T05:30:00Z" }, "Africa/Lubumbashi").time).toBe("07:30");
  });
  it("déjà enregistré : heure du premier passage", () => {
    expect(scanView({ result: "deja_enregistre", ...eleve, status: "present", first_at: "2026-12-08T06:45:00Z" }, TZ))
      .toMatchObject({ tone: "bleu", detail: "Déjà passé à 07:45" });
  });
  it("carte annulée : rouge, motif, consigne", () => {
    const v = scanView({ result: "carte_revoquee", ...eleve, revoked_reason: "volee" }, TZ);
    expect(v.tone).toBe("rouge");
    expect(v.detail).toContain("volée");
    expect(v.name).toBe("KABONGO MUKENDI Grâce");
  });
  it("carte inconnue : aucun nom", () => {
    expect(scanView({ result: "carte_inconnue" }, TZ)).toMatchObject({ tone: "rouge", name: null, title: "Carte inconnue" });
  });
  it("humanités : code avec l'option", () => {
    expect(scanView({ result: "present", ...eleve, cycle: "H", level: 2, option_code: "PED", section: "A" }, TZ).classCode).toBe("2H-PED-A");
  });
  it("reconnaît le format d'une carte", () => {
    expect(looksLikeCard("A".repeat(43))).toBe(true);
    expect(looksLikeCard("https://exemple.invalid")).toBe(false);
  });
});
