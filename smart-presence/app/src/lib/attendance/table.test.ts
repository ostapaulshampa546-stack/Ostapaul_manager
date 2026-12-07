import { describe, expect, it } from "vitest";
import { absentFrom, exportRow, hourOf, longDate, parseDay, rightsFor, shiftDay, summary, todayIn, type DayRow } from "./table";

const row = (o: Partial<DayRow>): DayRow => ({ n: 1, student_id: "x", last_name: "KABEYA", post_name: null, first_name: "Ruth",
  matricule: "5PA-001/26-27", scanned_at: null, status: "absent", reason: null, source: null, ...o });

describe("tableau du jour", () => {
  it("jour : celui de l'adresse s'il est valide, sinon aujourd'hui à Kinshasa", () => {
    expect(parseDay("2026-12-04", "Africa/Kinshasa")).toBe("2026-12-04");
    expect(parseDay("n'importe quoi", "Africa/Kinshasa")).toBe(todayIn("Africa/Kinshasa"));
    expect(todayIn("Africa/Kinshasa", new Date("2026-12-07T23:30:00Z"))).toBe("2026-12-08");
  });
  it("jour précédent / suivant, date en clair", () => {
    expect(shiftDay("2026-12-01", -1)).toBe("2026-11-30");
    expect(longDate("2026-12-07")).toBe("lundi 7 décembre 2026");
  });
  it("heure de Kinshasa", () => { expect(hourOf("2026-12-07T06:18:00Z", "Africa/Kinshasa")).toBe("07:18"); });
  it("résumé du jour", () => {
    expect(summary([row({ status: "present" }), row({ status: "retard" }), row({}), row({})]))
      .toEqual({ present: 1, retard: 1, absent: 2, pas_encore: 0, total: 4 });
  });
  it("droits : secrétariat 7 jours, direction toujours, enseignant motif, agent rien, jamais le futur", () => {
    const today = "2026-12-07";
    expect(rightsFor("secretariat", "2026-11-30", today)).toEqual({ correct: true, reason: true });
    expect(rightsFor("secretariat", "2026-11-29", today)).toEqual({ correct: false, reason: false });
    expect(rightsFor("administrateur", "2026-10-01", today)).toEqual({ correct: true, reason: true });
    expect(rightsFor("enseignant", "2026-12-06", today)).toEqual({ correct: false, reason: true });
    expect(rightsFor("agent_scan", today, today)).toEqual({ correct: false, reason: false });
    expect(rightsFor("proprietaire", "2026-12-08", today)).toEqual({ correct: false, reason: false });
  });
  it("ligne exportée : N°, Nom, Postnom, Prénom, Date, Heure, Statut, Motif", () => {
    expect(exportRow(row({ status: "retard", scanned_at: "2026-12-07T07:10:00Z", reason: "Carte oubliée" }), "2026-12-07", "Africa/Kinshasa"))
      .toEqual([1, "KABEYA", "", "Ruth", "07/12/2026", "08:10", "En retard", "Carte oubliée"]);
  });
});

describe("absents", () => {
  it("non scanné : absent à partir de l'heure de retard + 2 h", () => {
    expect(absentFrom("07:30")).toBe("09:30");
    expect(absentFrom("07:30:00")).toBe("09:30");
  });
});
