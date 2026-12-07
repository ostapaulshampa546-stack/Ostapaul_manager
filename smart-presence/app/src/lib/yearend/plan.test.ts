import { describe, expect, it } from "vitest";
import { blockers, exceptions, frenchDate, type Overview } from "./plan";

const base: Overview = { year: "2025-2026", next_year: "2026-2027", possible_from: "2026-07-02", today: "2026-07-03",
  possible: true, students: 3, passe: 2, redouble: 1, quitte: 0, a_placer: 0, termine: 0,
  classes: [{ code: "7EA", students: 2, capacity: 60, over: false }] };

describe("fin d'année", () => {
  it("date à la française", () => expect(frenchDate("2027-07-02")).toBe("02/07/2027"));
  it("rien n'empêche la clôture", () => expect(blockers(base)).toEqual([]));
  it("trop tôt : à partir du 2 juillet", () => {
    expect(blockers({ ...base, possible: false })[0]).toContain("à partir du 02/07/2026");
  });
  it("classe trop pleine l'an prochain", () => {
    expect(blockers({ ...base, classes: [{ code: "6PA", students: 61, capacity: 60, over: true }] })[0])
      .toBe("6PA aurait 61 élèves pour 60 places : ajoutez une section ou augmentez l'effectif.");
  });
  it("compte les redoublants et les départs", () => {
    const r = { student_id: "x", last_name: "A", post_name: null, first_name: null, matricule: "m", next_class: "7EA" };
    expect(exceptions([{ ...r, decision: "passe" }, { ...r, decision: "redouble" }, { ...r, decision: "quitte" }])).toBe(2);
  });
});
