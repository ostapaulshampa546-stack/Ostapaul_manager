import { absentFrom, hourOf, longDate, rightsFor, shiftDay, SOURCE_LABEL, STATUS_LABEL, summary, type DayRow } from "@/lib/attendance/table";
import { classLabel, type ClassLike } from "@/lib/school/labels";
import { RowEditor } from "./RowEditor";

export type ClassDayProps = {
  id: string; classId: string; schoolName: string; timezone: string; lateTime: string; scanMode: "entree" | "classe"; role: string | null;
  klass: ClassLike; day: string; today: string; rows: DayRow[];
};

/** Écran du tableau d'une classe pour un jour */
export function ClassDayView({ id, classId, schoolName, timezone: tz, lateTime, scanMode, role, klass, day, today, rows }: ClassDayProps) {
  const s = summary(rows);
  const rights = rightsFor(role, day, today);
  const base = `/ecole/${id}/classe/${classId}/presence`;
  const late = lateTime.slice(0, 5);

  return (
    <div className="carte large">
      <p className="fil"><a href={`/ecole/${id}`}>{schoolName}</a> › <a href={`/ecole/${id}/classe/${classId}`}>{classLabel(klass)}</a> › Présences</p>
      <h1>Tableau de présence</h1>
      <p className="sous-titre">{classLabel(klass)} · <strong>{longDate(day)}</strong>{day === today ? " (aujourd'hui)" : ""}</p>

      <nav className="jours" aria-label="Changer de jour">
        <a className="bouton discret" href={`${base}?jour=${shiftDay(day, -1)}`}>‹ Veille</a>
        <form method="get" action={base}>
          <input type="date" name="jour" defaultValue={day} max={today} aria-label="Choisir le jour" />
          <button className="bouton discret">Voir</button>
        </form>
        {day < today && <a className="bouton discret" href={`${base}?jour=${shiftDay(day, 1)}`}>Lendemain ›</a>}
      </nav>

      <div className="resume">
        <span className="st present">{s.present} présent(s)</span>
        <span className="st absent">{s.absent} absent(s)</span>
        {s.pas_encore > 0 && <span className="st pas_encore">{s.pas_encore} pas encore arrivé(s)</span>}
      </div>
      {s.pas_encore > 0 && (
        <p className="aide">Les élèves non scannés seront comptés absents {scanMode === "classe" ? "à la fin de l'appel" : `à partir de ${absentFrom(late)}`}.</p>
      )}

      <div className="exports">
        <a className="bouton secondaire" href={`${base}/imprimer?jour=${day}`}>PDF / Imprimer</a>
        <a className="bouton secondaire" href={`${base}/excel?jour=${day}`} download>Excel</a>
      </div>

      {rows.length === 0 && <p className="message info">Aucun élève inscrit dans cette classe ce jour-là.</p>}
      <ol className="presences">
        {rows.map((r) => (
          <li key={r.student_id} className={`st-${r.status}`}>
            <details>
              <summary>
                <span className="num">{r.n}</span>
                <span className="qui"><strong>{r.last_name}</strong> {r.post_name ?? ""} {r.first_name ?? ""}
                  {r.reason && <small>Motif : {r.reason}</small>}</span>
                <span className="etat"><b>{STATUS_LABEL[r.status]}</b><small>{hourOf(r.scanned_at, tz)}</small></span>
              </summary>
              <p className="aide">Matricule {r.matricule}{r.source ? ` · ${SOURCE_LABEL[r.source] ?? r.source}` : ""}</p>
              {(rights.correct || rights.reason)
                ? <RowEditor ids={{ school: id, klass: classId, student: r.student_id, day }} status={r.status}
                             time={hourOf(r.scanned_at, tz)} reason={r.reason} rights={rights} />
                : <p className="aide">{day > today ? "Jour à venir." : "Correction réservée au propriétaire et aux administrateurs après 7 jours."}</p>}
            </details>
          </li>
        ))}
      </ol>
      <div className="liens"><a href={`/ecole/${id}/classe/${classId}`}>Retour à la classe</a></div>
    </div>
  );
}
