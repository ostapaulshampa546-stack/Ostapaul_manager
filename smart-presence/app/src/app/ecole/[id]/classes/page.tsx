import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { AddClassesForm } from "./AddClassesForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Ajouter des classes — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  return <AddClassesForm schoolId={id} schoolName={v.school.name} options={v.options.filter((o) => o.active)} />;
}
