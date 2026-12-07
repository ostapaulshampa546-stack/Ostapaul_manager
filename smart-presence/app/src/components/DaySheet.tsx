import { COLUMNS, exportRow, longDate, summary, type DayRow } from "@/lib/attendance/table";
import { classLabel, type ClassLike } from "@/lib/school/labels";

/** Feuille A4 imprimable (ou « Enregistrer en PDF ») : un tableau par classe */
export function DaySheet({ school, klass, day, rows, timeZone, printedAt }: {
  school: string; klass: ClassLike; day: string; rows: DayRow[]; timeZone: string; printedAt: string;
}) {
  const s = summary(rows);
  return (
    <section className="feuille-presence">
      <header>
        <div><strong>{school}</strong><span>Tableau de présence</span></div>
        <div className="droite"><strong>{classLabel(klass)}</strong><span>{longDate(day)}</span></div>
      </header>
      <p className="resume-impr">
        Présents : <b>{s.present}</b> · En retard : <b>{s.retard}</b> · Absents : <b>{s.absent}</b>
        {s.pas_encore > 0 && <> · Pas encore arrivés : <b>{s.pas_encore}</b></>} · Élèves : <b>{s.total}</b>
      </p>
      <table>
        <thead><tr>{COLUMNS.map((c) => <th key={c}>{c}</th>)}</tr></thead>
        <tbody>
          {rows.map((r) => {
            const cells = exportRow(r, day, timeZone);
            return <tr key={r.student_id} className={`st-${r.status}`}>{cells.map((c, i) => <td key={i}>{c}</td>)}</tr>;
          })}
        </tbody>
      </table>
      <footer>
        <span>Imprimé le {printedAt} · SMART PRESENCE</span>
        <span>Visa de la direction : ______________________</span>
      </footer>
    </section>
  );
}
