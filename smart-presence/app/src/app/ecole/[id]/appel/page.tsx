import { notFound } from "next/navigation";
import { localTime } from "@/lib/scan/result";
import { loadCallClasses } from "@/lib/scan/rollcall";
import { loadSchool } from "@/lib/school/data";
import { classCode } from "@/lib/school/labels";

export const dynamic = "force-dynamic";
export const metadata = { title: "Faire l'appel — SMART PRESENCE" };

/** Choix de la classe pour l'appel (l'enseignant voit seulement ses classes) */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || v.school.scan_mode !== "classe") notFound();
  const classes = await loadCallClasses(id);
  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Appel</p>
      <h1>Faire l&apos;appel</h1>
      <p className="sous-titre">Quand les élèves sont assis : scannez chaque carte, puis « Terminer l&apos;appel ».</p>
      {classes.length === 0
        ? <p className="message info">Aucune classe à appeler pour vous.{v.role === "enseignant" ? " Demandez à la direction de vous attribuer vos classes." : ""}</p>
        : (
          <ul className="appel-classes">
            {classes.map((c) => (
              <li key={c.class_id}>
                <a href={`/ecole/${id}/appel/${c.class_id}`}>
                  <strong>{classCode(c)}</strong>
                  <span>{c.scanned} / {c.students} scannés</span>
                  <small className={c.closed_at ? "fait" : ""}>
                    {c.closed_at ? `Appel terminé à ${localTime(c.closed_at, v.school.timezone)}` : "Appel pas encore terminé"}
                  </small>
                </a>
              </li>
            ))}
          </ul>
        )}
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
