import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { manageableRoles } from "@/lib/team/roles";
import { AddMemberForm } from "./AddMemberForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Ajouter une personne — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  return <AddMemberForm school={{ id, name: v.school.name }} roles={manageableRoles(v.role)} />;
}
