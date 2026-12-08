import { describe, expect, it } from "vitest";
import { classCode, classLabel, compareClasses, currentStartYear, type ClassLike } from "./labels";

describe("noms des classes", () => {
  it("en clair", () => {
    expect(classLabel({ cycle: "P", level: 1, section: "A" })).toBe("1re primaire A");
    expect(classLabel({ cycle: "P", level: 4, section: "B" })).toBe("4e primaire B");
    expect(classLabel({ cycle: "E", level: 7, section: "B" })).toBe("7e EB B");
    expect(classLabel({ cycle: "H", level: 2, section: "A", option_code: "PED" })).toBe("2e humanités PED A");
  });
  it("en code, comme dans les matricules", () => {
    expect(classCode({ cycle: "P", level: 4, section: "B" })).toBe("4PB");
    expect(classCode({ cycle: "E", level: 7, section: "B" })).toBe("7EB");
    expect(classCode({ cycle: "H", level: 2, section: "A", option_code: "PED" })).toBe("2H-PED-A");
  });
  it("tri : primaire, EB, humanités", () => {
    const list: ClassLike[] = [
      { cycle: "H", level: 1, section: "A", option_code: "SCI" }, { cycle: "P", level: 6, section: "A" },
      { cycle: "E", level: 7, section: "A" }, { cycle: "P", level: 1, section: "B" }, { cycle: "P", level: 1, section: "A" },
    ];
    expect(list.sort(compareClasses).map(classCode)).toEqual(["1PA", "1PB", "6PA", "7EA", "1H-SCI-A"]);
  });
  it("année scolaire en cours", () => {
    expect(currentStartYear(new Date(2026, 11, 7))).toBe(2026);
    expect(currentStartYear(new Date(2027, 2, 1))).toBe(2026);
    expect(currentStartYear(new Date(2027, 7, 15))).toBe(2027);
  });
});

import { friendlyDbError } from "./errors";
describe("messages d'erreur", () => {
  it("garde nos messages, simplifie les messages techniques", () => {
    expect(friendlyDbError("Réservé au propriétaire et aux administrateurs")).toBe("Réservé au propriétaire et aux administrateurs");
    expect(friendlyDbError('new row for relation "classes" violates check constraint "x"')).toMatch(/Valeur non acceptée/);
    expect(friendlyDbError('relation "x" does not exist')).toMatch(/indisponible/);
    expect(friendlyDbError("permission denied for function create_school")).toMatch(/Reconnectez-vous/);
  });
});
