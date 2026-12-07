import "server-only";
import ExcelJS from "exceljs";
import { classCode, classLabel, type ClassLike } from "../school/labels";
import { COLUMNS, exportRow, longDate, summary, type DayRow } from "./table";

const FILL: Record<string, string> = { "Présent": "FFDCFCE7", "En retard": "FFFFEDD5", "Absent": "FFFEE2E2", "Pas encore arrivé": "FFF1F5F9" };
const WIDTHS = [6, 22, 18, 18, 12, 8, 18, 40];

/** Une feuille par classe : titre, résumé, puis le tableau (colonnes validées par Paul) */
function addSheet(wb: ExcelJS.Workbook, school: string, klass: ClassLike, day: string, rows: DayRow[], timeZone: string) {
  const ws = wb.addWorksheet(classCode(klass).slice(0, 31), {
    pageSetup: { paperSize: 9, orientation: "portrait", fitToPage: true, fitToWidth: 1, fitToHeight: 0 },
  });
  ws.columns = WIDTHS.map((width) => ({ width }));
  ws.addRow([school]).font = { bold: true, size: 14, color: { argb: "FF0B3A6E" } };
  ws.addRow([`Tableau de présence — ${classLabel(klass)} — ${longDate(day)}`]).font = { bold: true };
  const s = summary(rows);
  ws.addRow([`${s.present} présent(s) · ${s.retard} en retard · ${s.absent} absent(s)${s.pas_encore ? ` · ${s.pas_encore} pas encore arrivé(s)` : ""} · ${s.total} élève(s)`]);
  ws.addRow([]);
  const head = ws.addRow([...COLUMNS]);
  head.font = { bold: true, color: { argb: "FFFFFFFF" } };
  head.eachCell((c) => { c.fill = { type: "pattern", pattern: "solid", fgColor: { argb: "FF0B3A6E" } }; });
  ws.views = [{ state: "frozen", ySplit: 5 }];
  for (const r of rows) {
    const line = ws.addRow(exportRow(r, day, timeZone));
    const st = line.getCell(7);
    st.fill = { type: "pattern", pattern: "solid", fgColor: { argb: FILL[String(st.value)] ?? "FFFFFFFF" } };
    line.getCell(8).alignment = { wrapText: true, vertical: "top" };
  }
  ws.autoFilter = { from: { row: 5, column: 1 }, to: { row: 5 + rows.length, column: COLUMNS.length } };
}

export async function dayWorkbook(school: string, tables: { klass: ClassLike; rows: DayRow[] }[], day: string, timeZone: string) {
  const wb = new ExcelJS.Workbook();
  wb.creator = "SMART PRESENCE";
  wb.created = new Date();
  for (const t of tables) addSheet(wb, school, t.klass, day, t.rows, timeZone);
  if (tables.length === 0) wb.addWorksheet("Vide").addRow(["Aucune classe"]);
  return Buffer.from(await wb.xlsx.writeBuffer());
}

/** Nom de fichier sans caractère gênant : presence-5PA-2026-12-07.xlsx */
export function fileName(label: string, day: string): string {
  return `presence-${label.normalize("NFD").replace(/[^\w-]+/g, "")}-${day}.xlsx`;
}
