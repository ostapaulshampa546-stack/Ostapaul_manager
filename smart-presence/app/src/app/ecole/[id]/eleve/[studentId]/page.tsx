import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { classLabel } from "@/lib/school/labels";
import { fullName, loadStudent } from "@/lib/students/data";
import { StudentActions } from "./StudentActions";
import { StudentCard } from "./StudentCard";

export const dynamic = "force-dynamic";
export const metadata = { title: "Élève — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; studentId: string }> }) {
  const { id, studentId } = await params;
  const [v, s] = await Promise.all([loadSchool(id), loadStudent(studentId)]);
  if (!v || !s) notFound();
  const klass = v.classes.find((c) => c.id === s.class_id);
  const consentDate = s.photo_consent_at
    ? new Date(s.photo_consent_at).toLocaleDateString("fr-FR", { timeZone: v.school.timezone }) : null;

  return (
    <div className="carte">
      <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › {klass
        ? <a href={`/ecole/${id}/classe/${klass.id}`}>{classLabel(klass)}</a> : "Classe"}</p>
      <div className="fiche">
        {s.has_photo
          // eslint-disable-next-line @next/next/no-img-element
          ? <img src={`/photo/${s.student_id}?v=${encodeURIComponent(s.matricule)}`} alt={`Photo de ${fullName(s)}`} className="photo" />
          : <div className="photo vide" aria-label="Pas de photo">{s.photo_consent_at ? "Pas encore de photo" : "Pas d'accord pour la photo"}</div>}
        <div>
          <h1>{fullName(s)}</h1>
          <p className="matricule">{s.matricule}</p>
          {s.status !== "actif" && <p className="message attention">A quitté l&apos;école.</p>}
        </div>
      </div>
      <div className="ligne"><span>Nom</span><strong>{s.last_name}</strong></div>
      <div className="ligne"><span>Postnom</span><strong>{s.post_name ?? "—"}</strong></div>
      <div className="ligne"><span>Prénom</span><strong>{s.first_name ?? "—"}</strong></div>
      <div className="ligne"><span>Classe</span><strong>{klass ? classLabel(klass) : "—"}</strong></div>
      <div className="ligne"><span>Carte</span>
        <strong>{s.card_issued_at
          ? `Valide, imprimée le ${new Date(s.card_issued_at).toLocaleDateString("fr-FR", { timeZone: v.school.timezone })}`
          : "Aucune carte valide"}</strong></div>
      <div className="ligne"><span>Accord photo</span>
        <strong>{s.photo_consent_by ? `${s.photo_consent_by}, le ${consentDate}` : "Non"}</strong></div>

      {v.canManageStudents && s.status === "actif" && v.year?.matricules_frozen_at && (
        <StudentCard schoolId={id} studentId={s.student_id} classId={s.class_id} hasCard={!!s.card_issued_at} />
      )}
      {v.canManageStudents && (
        <StudentActions schoolId={id} student={{ id: s.student_id, classId: s.class_id, lastName: s.last_name,
          postName: s.post_name ?? "", firstName: s.first_name ?? "", active: s.status === "actif",
          consent: !!s.photo_consent_at, hasPhoto: s.has_photo }}
          classes={v.classes.filter((c) => c.id !== s.class_id).map((c) => ({ id: c.id, label: classLabel(c) }))}
          frozen={!!v.year?.matricules_frozen_at} />
      )}
      <div className="liens"><a href={klass ? `/ecole/${id}/classe/${klass.id}` : `/ecole/${id}`}>Retour à la classe</a></div>
    </div>
  );
}
