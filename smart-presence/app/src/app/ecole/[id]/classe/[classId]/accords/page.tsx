import { notFound } from "next/navigation";
import { ConsentForm } from "@/components/ConsentForm";
import { PrintButton } from "@/components/PrintButton";
import { loadSchool } from "@/lib/school/data";
import { classLabel } from "@/lib/school/labels";
import { fullName, loadClassStudents } from "@/lib/students/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Formulaires d'accord photo — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const v = await loadSchool(id);
  const klass = v?.classes.find((c) => c.id === classId);
  if (!v || !klass || !v.canManageStudents) notFound();
  const missing = (await loadClassStudents(classId)).filter((s) => s.status === "actif" && !s.photo_consent_at);
  const label = classLabel(klass);
  return (
    <>
      <div className="carte ecran">
        <p className="fil"><a href={`/ecole/${id}/classe/${classId}`}>{label}</a> › Formulaires d&apos;accord</p>
        <h1>Formulaires d&apos;accord photo</h1>
        <p className="sous-titre">{missing.length} élève(s) sans accord enregistré · 2 formulaires par feuille A4.</p>
        {missing.length > 0 ? <PrintButton /> : <p className="message ok">Tous les accords sont enregistrés.</p>}
        <div className="liens"><a href={`/ecole/${id}/formulaire-accord`}>Modèle vierge</a></div>
      </div>
      {missing.length > 0 && (
        <div className="formulaires">
          {missing.map((s) => <ConsentForm key={s.student_id} school={v.school.name} year={v.year?.label ?? ""}
            student={fullName(s)} klass={label} />)}
        </div>
      )}
    </>
  );
}
