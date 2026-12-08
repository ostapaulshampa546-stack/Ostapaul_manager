import { notFound } from "next/navigation";
import { loadClassDay } from "@/lib/attendance/data";
import { ClassDayView } from "./ClassDayView";

export const dynamic = "force-dynamic";
export const metadata = { title: "Tableau de présence — SMART PRESENCE" };

export default async function Page({ params, searchParams }: {
  params: Promise<{ id: string; classId: string }>; searchParams: Promise<{ jour?: string }>;
}) {
  const { id, classId } = await params;
  const { jour } = await searchParams;
  const d = await loadClassDay(id, classId, jour);
  if (!d) notFound();
  return <ClassDayView id={id} classId={classId} schoolName={d.v.school.name} timezone={d.v.school.timezone}
                       lateTime={d.v.school.late_time} scanMode={d.v.school.scan_mode} role={d.v.role} klass={d.klass} day={d.day} today={d.today} rows={d.rows} />;
}
