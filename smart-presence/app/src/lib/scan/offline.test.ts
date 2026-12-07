import { describe, expect, it } from "vitest";
import { isLate, offlineView, problemsOf, rosterIsOld, type QueuedScan, type RosterEntry } from "./offline";

const TZ = "Africa/Kinshasa";
const entry: RosterEntry = { last_name: "ILUNGA", post_name: null, first_name: "Marie", matricule: "4PB-003/26-27",
  cycle: "P", level: 4, section: "B", option_code: null, expires_at: "2027-07-02T23:00:00Z" };

describe("scan sans internet", () => {
  it("même règle de retard que la base (07:30:59 présent, 07:31 retard)", () => {
    expect(isLate("2026-12-08T06:30:59Z", TZ, "07:30:00")).toBe(false);
    expect(isLate("2026-12-08T06:31:00Z", TZ, "07:30:00")).toBe(true);
  });
  it("élève de la liste : nom, classe, « à confirmer »", () => {
    const v = offlineView(entry, "2026-12-08T06:20:00Z", [], "h1", TZ, "07:30");
    expect(v).toMatchObject({ tone: "attente", title: "À confirmer", name: "ILUNGA Marie", classCode: "4PB", time: "07:20" });
    expect(v.detail).toContain("Présent à 07:20");
  });
  it("deuxième passage le même jour : déjà scanné", () => {
    const q: QueuedScan[] = [{ id: "1", token: "t", hash: "h1", at: "2026-12-08T06:20:00Z" }];
    expect(offlineView(entry, "2026-12-08T07:00:00Z", q, "h1", TZ, "07:30")).toMatchObject({ title: "Déjà scanné", time: "07:20" });
    expect(offlineView(entry, "2026-12-09T06:00:00Z", q, "h1", TZ, "07:30").title).toBe("À confirmer");
  });
  it("carte absente de la liste : à confirmer, sans nom", () => {
    expect(offlineView(undefined, "2026-12-08T06:20:00Z", [], "zz", TZ, "07:30")).toMatchObject({ name: null, title: "À confirmer" });
  });
  it("liste de plus de 24 h : à renouveler", () => {
    expect(rosterIsOld({ savedAt: "2026-12-07T05:00:00Z", entries: {} }, new Date("2026-12-08T06:00:00Z"))).toBe(true);
    expect(rosterIsOld(null)).toBe(true);
  });
  it("à l'envoi : cartes annulées signalées avec le nom", () => {
    const q: QueuedScan[] = [{ id: "a", token: "t", hash: "h", at: "2026-12-08T06:20:00Z" }];
    const p = problemsOf([{ id: "a", result: "carte_revoquee", last_name: "TSHIBANDA", first_name: "Jean", revoked_reason: "volee" },
                          { id: "b", result: "present" }], q, TZ);
    expect(p).toEqual(["TSHIBANDA Jean (07:20) : carte annulée (déclarée volée). Récupérez la carte."]);
  });
});
