import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { classCode } from "@/lib/school/labels";
import { loadPending } from "@/lib/yearend/data";
import { PlaceForm } from "./PlaceForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Élèves à placer — SMART PRESENCE" };

/** Après la clôture : les élèves venus de 8e EB sont placés en 1re humanités, dans une option */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManageStudents) notFound();
  const pending = await loadPending(id);
  const targets = v.classes.filter((c) => c.cycle === "H" && c.level === 1).map((c) => ({ id: c.id, code: classCode(c) }));
  const name = (p: (typeof pending)[number]) => [p.last_name, p.post_name, p.first_name].filter(Boolean).join(" ");
  return (
    <div className="carte large">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Élèves à placer</p>
      <h1>1re humanités : élèves à placer</h1>
      <p className="sous-titre">Ces élèves ont fini la 8e EB. Choisissez la classe de leur option ; ils reçoivent le numéro suivant de la classe.</p>
      {targets.length === 0 && pending.length > 0 && (
        <p className="message attention">Créez d&apos;abord les classes de 1re humanités de chaque option
          {v.canManage ? <> (<a href={`/ecole/${id}/classes`}>Ajouter des classes</a>)</> : " (demandez à la direction)"}.</p>
      )}
      {pending.length === 0
        ? <p className="message ok">Aucun élève à placer.</p>
        : <ol className="fin-eleves">{pending.map((p) => (
            <li key={p.pending_id}>
              <div><strong>{name(p)}</strong><small>Venu(e) de {p.from_class}</small></div>
              <PlaceForm schoolId={id} pendingId={p.pending_id} targets={targets} />
            </li>))}</ol>}
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
