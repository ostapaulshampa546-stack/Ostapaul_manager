import { notFound } from "next/navigation";
import { loadYearEnd } from "@/lib/yearend/data";
import { YearEndView } from "./YearEndView";

export const dynamic = "force-dynamic";
export const metadata = { title: "Fin d'année — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const d = await loadYearEnd(id);
  if (!d) notFound();
  return <YearEndView id={id} schoolName={d.v.school.name} role={d.v.role} classes={d.v.classes} o={d.overview} />;
}
