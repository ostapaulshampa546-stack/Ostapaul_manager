import { notFound } from "next/navigation";
import { loadRollCall } from "@/lib/scan/rollcall";
import { RollCallView } from "./RollCallView";

export const dynamic = "force-dynamic";
export const metadata = { title: "Appel — SMART PRESENCE" };

export default async function Page({ params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const r = await loadRollCall(id, classId);
  if (!r) notFound();
  return <RollCallView initial={r} />;
}
