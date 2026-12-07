import { notFound } from "next/navigation";
import { loadSchoolDay } from "@/lib/attendance/data";
import { absentFrom, longDate, shiftDay, summary, todayIn } from "@/lib/attendance/table";
import { classLabel } from "@/lib/school/labels";

export const dynamic = "force-dynamic";
export const metadata = { title: "Présences de l'école — SMART PRESENCE" };

/** Vue de la direction : toutes les classes pour un jour */
export default async function Page({ params, searchParams }: {
  params: Promise<{ id: string }>; searchParams: Promise<{ jour?: string }>;
}) {
  const { id } = await params;
  const { jour } = await searchParams;
  const d = await loadSchoolDay(id, jour);
  if (!d || !d.v.role || !["proprietaire", "administrateur", "secretariat"].includes(d.v.role)) notFound();
  const today = todayIn(d.v.school.timezone);
  const base = `/ecole/${id}/presence`;
  const all = summary(d.tables.flatMap((t) => t.rows));
  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{d.v.school.name}</a> › Présences</p>
      <h1>Présences de l&apos;école</h1>
      <p className="sous-titre"><strong>{longDate(d.day)}</strong>{d.day === today ? " (aujourd'hui)" : ""}</p>
      <nav className="jours" aria-label="Changer de jour">
        <a className="bouton discret" href={`${base}?jour=${shiftDay(d.day, -1)}`}>‹ Veille</a>
        <form method="get" action={base}>
          <input type="date" name="jour" defaultValue={d.day} max={today} aria-label="Choisir le jour" />
          <button className="bouton discret">Voir</button>
        </form>
        {d.day < today && <a className="bouton discret" href={`${base}?jour=${shiftDay(d.day, 1)}`}>Lendemain ›</a>}
      </nav>
      <div className="resume">
        <span className="st present">{all.present} présent(s)</span>
        <span className="st retard">{all.retard} en retard</span>
        <span className="st absent">{all.absent} absent(s)</span>
        {all.pas_encore > 0 && <span className="st pas_encore">{all.pas_encore} pas encore arrivé(s)</span>}
      </div>
      {all.pas_encore > 0 && <p className="aide">Non scannés : comptés absents à partir de {absentFrom(d.v.school.late_time.slice(0, 5))}.</p>}
      <div className="exports">
        <a className="bouton secondaire" href={`${base}/imprimer?jour=${d.day}`}>PDF / Imprimer (toutes les classes)</a>
        <a className="bouton secondaire" href={`${base}/excel?jour=${d.day}`} download>Excel (une feuille par classe)</a>
      </div>
      <section className="groupe">
        {d.tables.map(({ klass, rows }) => {
          const s = summary(rows);
          return (
            <a key={klass.id} className="classe" href={`/ecole/${id}/classe/${klass.id}/presence?jour=${d.day}`} style={{ textDecoration: "none" }}>
              <div><strong>{classLabel(klass)}</strong>
                <small>{s.present + s.retard} / {s.total} arrivés · {s.retard} retard(s) · {s.absent} absent(s)</small></div>
              <span aria-hidden="true">›</span>
            </a>
          );
        })}
      </section>
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
