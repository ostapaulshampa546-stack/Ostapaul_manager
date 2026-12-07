import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { classLabel } from "@/lib/school/labels";
import { fullName, loadClassStudents } from "@/lib/students/data";
import { AddStudentForm } from "./AddStudentForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Classe — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const v = await loadSchool(id);
  const klass = v?.classes.find((c) => c.id === classId);
  if (!v || !klass) notFound();
  const students = await loadClassStudents(classId);
  const active = students.filter((s) => s.status === "actif");
  const left = students.filter((s) => s.status !== "actif");
  const withPhoto = active.filter((s) => s.has_photo).length;

  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Classe</p>
      <h1>{classLabel(klass)}</h1>
      <p className="sous-titre">
        {active.length} / {klass.capacity} élèves · {withPhoto} photo(s)<br />
        {v.year?.matricules_frozen_at ? "Matricules figés" : "Matricules provisoires (ordre d'arrivée)"}
      </p>

      {active.length > 0 && v.school.scan_mode === "classe" && (
        <a className="bouton" href={`/ecole/${id}/appel/${classId}`}>Faire l&apos;appel</a>
      )}
      {active.length > 0 && v.role && v.role !== "agent_scan" && (
        <a className="bouton" href={`/ecole/${id}/classe/${classId}/presence`}>Tableau de présence</a>
      )}
      {v.canManageStudents && active.length > 0 && (
        <a className="bouton secondaire" href={`/ecole/${id}/classe/${classId}/cartes`}>
          Imprimer les cartes ({active.filter((s) => !s.card_issued_at).length} sans carte)</a>
      )}
      {v.canManageStudents && active.some((s) => !s.photo_consent_at) && (
        <a className="bouton secondaire" href={`/ecole/${id}/classe/${classId}/accords`}>
          Formulaires d&apos;accord photo ({active.filter((s) => !s.photo_consent_at).length} sans accord)</a>
      )}
      {v.canManageStudents && active.length < klass.capacity && <AddStudentForm schoolId={id} classId={classId} />}
      {active.length >= klass.capacity && <p className="message attention">Classe complète.</p>}

      {active.length === 0
        ? <p className="message info">Aucun élève dans cette classe pour l&apos;instant.</p>
        : (
          <ol className="eleves">
            {active.map((s) => (
              <li key={s.student_id}>
                <a href={`/ecole/${id}/eleve/${s.student_id}`}>
                  <span className="rang">{String(s.rank).padStart(3, "0")}</span>
                  <span className="nom"><strong>{fullName(s)}</strong><small>{s.matricule}</small></span>
                  <span className={s.has_photo ? "photo-ok" : "photo-non"}>
                    {s.has_photo ? "Photo" : s.photo_consent_at ? "Sans photo" : "Sans accord"}</span>
                </a>
              </li>
            ))}
          </ol>
        )}
      {left.length > 0 && (
        <section className="groupe">
          <h2>Ont quitté l&apos;école</h2>
          {left.map((s) => <p key={s.student_id}><a href={`/ecole/${id}/eleve/${s.student_id}`}>{fullName(s)}</a> · {s.matricule}</p>)}
        </section>
      )}
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
