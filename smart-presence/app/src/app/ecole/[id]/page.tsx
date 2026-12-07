import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { ClassList } from "./ClassList";
import { MatriculesPanel } from "./MatriculesPanel";
import { ROLE_LABELS } from "@/lib/school/labels";
import { SCAN_ROLES } from "@/lib/scan/result";
import { loadPending } from "@/lib/yearend/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Mon école — SMART PRESENCE" };

export default async function Page({ params, searchParams }: {
  params: Promise<{ id: string }>; searchParams: Promise<{ annee?: string }>;
}) {
  const { id } = await params;
  const { annee } = await searchParams;
  const v = await loadSchool(id);
  if (!v) notFound();
  const pending = v.canManageStudents ? await loadPending(id) : [];
  const total = v.classes.reduce((n, c) => n + c.students, 0);
  return (
    <div className="carte">
      <p className="fil"><a href="/accueil">Mon compte</a> › École</p>
      <h1>{v.school.name}</h1>
      <p className="sous-titre">
        Année {v.year?.label ?? "—"} · {v.role ? ROLE_LABELS[v.role] : ""}<br />
        {v.school.scan_mode === "classe" ? "Contrôle en classe (appel)" : `Contrôle à l'entrée · cours à ${v.school.late_time.slice(0, 5)}`}
        {" · "}{v.school.max_class_size} élèves maximum par classe
      </p>
      {annee === "nouvelle" && (
        <p className="message ok" role="status">Nouvelle année {v.year?.label} créée. Imprimez les nouvelles cartes de chaque classe.</p>
      )}
      {pending.length > 0 && (
        <a className="bouton secondaire" href={`/ecole/${id}/a-placer`}>1re humanités : {pending.length} élève(s) à placer</a>
      )}
      {v.role && SCAN_ROLES.includes(v.role) && (
        <a className="bouton" href={`/ecole/${id}/scan`}>Scanner les cartes</a>
      )}
      {v.school.scan_mode === "classe" && v.role && (SCAN_ROLES.includes(v.role) || v.role === "enseignant") && (
        <a className="bouton" href={`/ecole/${id}/appel`}>Faire l&apos;appel</a>
      )}
      {v.canManageStudents && v.classes.length > 0 && (
        <a className="bouton secondaire" href={`/ecole/${id}/presence`}>Présences du jour</a>
      )}
      <div className="ligne"><span>Classes</span><strong>{v.classes.length}</strong></div>
      <div className="ligne"><span>Élèves</span><strong>{total}</strong></div>

      {v.canManage && (
        <div className="tuiles">
          <a href={`/ecole/${id}/classes`}>Ajouter des classes</a>
          <a href={`/ecole/${id}/options`}>Options des humanités</a>
          <a href={`/ecole/${id}/reglages`}>Réglages</a>
          <a href={`/ecole/${id}/equipe`}>Équipe</a>
          <a href={`/ecole/${id}/fin-annee`}>Fin d&apos;année</a>
        </div>
      )}
      {!v.canManage && v.canManageStudents && (
        <div className="tuiles"><a href={`/ecole/${id}/fin-annee`}>Fin d&apos;année</a></div>
      )}

      {v.canManage && v.year && total > 0 && (
        <MatriculesPanel schoolId={id} frozenAt={v.year.matricules_frozen_at} isOwner={v.role === "proprietaire"}
                         yearLabel={v.year.label} />
      )}

      {v.classes.length === 0
        ? <p className="message info">Aucune classe pour l&apos;instant.{v.canManage ? " Commencez par « Ajouter des classes »." : ""}</p>
        : <ClassList schoolId={id} classes={v.classes} canManage={v.canManage} />}
    </div>
  );
}
