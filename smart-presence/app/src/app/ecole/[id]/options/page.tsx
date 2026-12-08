import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { OptionForm } from "./OptionForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Options des humanités — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Options</p>
      <h1>Options des humanités</h1>
      <p className="sous-titre">Liste libre : ajoutez les options de votre école. Le code apparaît dans le matricule (ex. 2H-PED-A-021).</p>
      {v.options.length === 0 && <p className="message info">Aucune option pour l&apos;instant.</p>}
      {v.options.map((o) => (
        <div className="classe" key={o.id}>
          <div><strong>{o.code}</strong><small>{o.name}{o.active ? "" : " · désactivée"}</small></div>
          <OptionForm schoolId={id} option={o} compact />
        </div>
      ))}
      <h2 style={{ fontSize: "1.15rem", marginTop: 22 }}>Ajouter une option</h2>
      <OptionForm schoolId={id} />
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
