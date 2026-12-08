import { notFound } from "next/navigation";
import { classLabel } from "@/lib/school/labels";
import { loadYearEndClass } from "@/lib/yearend/data";
import { DecisionList } from "./DecisionList";

export const dynamic = "force-dynamic";
export const metadata = { title: "Fin d'année — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const d = await loadYearEndClass(id, classId);
  if (!d) notFound();
  return (
    <div className="carte large">
      <p className="fil"><a href={`/ecole/${id}`}>{d.v.school.name}</a> › <a href={`/ecole/${id}/fin-annee`}>Fin d&apos;année</a> › Classe</p>
      <h1>{classLabel(d.klass)}</h1>
      <p className="sous-titre">Touchez « Redouble » ou « Quitte l&apos;école » pour les exceptions. C&apos;est enregistré tout de suite.</p>
      <DecisionList schoolId={id} classId={classId} rows={d.rows} />
      <div className="liens"><a href={`/ecole/${id}/fin-annee`}>Retour à la fin d&apos;année</a></div>
    </div>
  );
}
