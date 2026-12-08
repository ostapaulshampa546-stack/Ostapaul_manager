import { notFound } from "next/navigation";
import { DaySheet } from "@/components/DaySheet";
import { PrintButton } from "@/components/PrintButton";
import { loadClassDay } from "@/lib/attendance/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Tableau de présence (impression) — SMART PRESENCE" };

export default async function Page({ params, searchParams }: {
  params: Promise<{ id: string; classId: string }>; searchParams: Promise<{ jour?: string }>;
}) {
  const { id, classId } = await params;
  const { jour } = await searchParams;
  const d = await loadClassDay(id, classId, jour);
  if (!d) notFound();
  const tz = d.v.school.timezone;
  const printedAt = new Date().toLocaleString("fr-FR", { timeZone: tz, dateStyle: "short", timeStyle: "short" });
  return (
    <>
      <div className="carte pas-impr">
        <h1>Tableau prêt à imprimer</h1>
        <p className="aide">Pour un PDF : « Imprimer », puis choisissez « Enregistrer en PDF » comme imprimante.</p>
        <PrintButton label="Imprimer / PDF" />
        <div className="liens"><a href={`/ecole/${id}/classe/${classId}/presence?jour=${d.day}`}>Retour au tableau</a></div>
      </div>
      <div className="feuilles">
        <DaySheet school={d.v.school.name} klass={d.klass} day={d.day} rows={d.rows} timeZone={tz} printedAt={printedAt} />
      </div>
    </>
  );
}
