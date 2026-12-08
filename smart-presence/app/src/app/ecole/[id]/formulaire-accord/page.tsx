import { notFound } from "next/navigation";
import { ConsentForm } from "@/components/ConsentForm";
import { PrintButton } from "@/components/PrintButton";
import { loadSchool } from "@/lib/school/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Formulaire d'accord photo — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManageStudents) notFound();
  return (
    <>
      <div className="carte ecran">
        <p className="fil"><a href={`/ecole/${id}`}>{v.school.name}</a> › Formulaire d&apos;accord photo</p>
        <h1>Formulaire d&apos;accord photo</h1>
        <p className="sous-titre">Modèle vierge : 2 formulaires par feuille A4, à découper. Pour des formulaires déjà
          remplis avec le nom des élèves, ouvrez une classe.</p>
        <PrintButton />
      </div>
      <div className="formulaires">
        <ConsentForm school={v.school.name} year={v.year?.label ?? ""} />
        <ConsentForm school={v.school.name} year={v.year?.label ?? ""} />
      </div>
    </>
  );
}
