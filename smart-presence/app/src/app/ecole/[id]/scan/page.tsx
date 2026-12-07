import { notFound } from "next/navigation";
import { loadSchool } from "@/lib/school/data";
import { SCAN_ROLES } from "@/lib/scan/result";
import { Scanner } from "./Scanner";

export const dynamic = "force-dynamic";
export const metadata = { title: "Scanner — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const v = await loadSchool(id);
  if (!v || !v.role || !SCAN_ROLES.includes(v.role)) notFound();
  return <Scanner school={{ id, name: v.school.name, timezone: v.school.timezone, lateTime: v.school.late_time.slice(0, 5) }} />;
}
