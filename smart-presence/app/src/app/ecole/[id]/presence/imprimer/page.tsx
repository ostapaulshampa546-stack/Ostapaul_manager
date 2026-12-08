import { notFound } from "next/navigation";
import { DaySheet } from "@/components/DaySheet";
import { PrintButton } from "@/components/PrintButton";
import { loadSchoolDay } from "@/lib/attendance/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Présences de l'école (impression) — SMART PRESENCE" };

export default async function Page({ params, searchParams }: {
  params: Promise<{ id: string }>; searchParams: Promise<{ jour?: string }>;
}) {
  const { id } = await params;
  const { jour } = await searchParams;
  const d = await loadSchoolDay(id, jour);
  if (!d || !d.v.role || !["proprietaire", "administrateur", "secretariat"].includes(d.v.role)) notFound();
  const tz = d.v.school.timezone;
  const printedAt = new Date().toLocaleString("fr-FR", { timeZone: tz, dateStyle: "short", timeStyle: "short" });
  return (
    <>
      <div className="carte pas-impr">
        <h1>Toutes les classes, prêtes à imprimer</h1>
        <p className="aide">Une page par classe. Pour un PDF : « Imprimer », puis « Enregistrer en PDF ».</p>
        <PrintButton label="Imprimer / PDF" />
        <div className="liens"><a href={`/ecole/${id}/presence?jour=${d.day}`}>Retour</a></div>
      </div>
      <div className="feuilles">
        {d.tables.map((t) => (
          <DaySheet key={t.klass.id} school={d.v.school.name} klass={t.klass} day={d.day} rows={t.rows} timeZone={tz} printedAt={printedAt} />
        ))}
      </div>
    </>
  );
}
