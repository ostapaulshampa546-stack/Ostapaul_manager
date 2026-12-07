import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { SettingsForm } from "./SettingsForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "Réglages — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.canManage) notFound();
  return <SettingsForm school={v.school} />;
}
