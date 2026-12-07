import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { classLabel } from "@/lib/school/labels";
import { loadClassStudents } from "@/lib/students/data";
import { CardPrinter } from "./CardPrinter";

export const dynamic = "force-dynamic";
export const metadata = { title: "Cartes — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const v = await loadSchool(id);
  const klass = v?.classes.find((c) => c.id === classId);
  if (!v || !klass || !v.canManageStudents) notFound();
  const students = (await loadClassStudents(classId)).filter((s) => s.status === "actif");
  const withCard = students.filter((s) => s.card_issued_at).length;
  const noPhoto = students.filter((s) => !s.has_photo).length;
  return (
    <CardPrinter schoolId={id} classId={classId} label={classLabel(klass)} schoolName={v.school.name}
      frozen={!!v.year?.matricules_frozen_at} total={students.length} withCard={withCard} noPhoto={noPhoto} />
  );
}
