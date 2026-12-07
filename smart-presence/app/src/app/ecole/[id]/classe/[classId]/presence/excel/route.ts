import { loadClassDay } from "@/lib/attendance/data";
import { dayWorkbook, fileName } from "@/lib/attendance/excel";
import { classCode } from "@/lib/school/labels";

export const dynamic = "force-dynamic";

/** Excel du tableau d'une classe pour un jour (mêmes droits que l'écran) */
export async function GET(req: Request, { params }: { params: Promise<{ id: string; classId: string }> }) {
  const { id, classId } = await params;
  const d = await loadClassDay(id, classId, new URL(req.url).searchParams.get("jour") ?? undefined);
  if (!d) return new Response("Introuvable", { status: 404, headers: { "Cache-Control": "no-store" } });
  const body = await dayWorkbook(d.v.school.name, [{ klass: d.klass, rows: d.rows }], d.day, d.v.school.timezone);
  return new Response(new Uint8Array(body), {
    headers: {
      "Content-Type": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
      "Content-Disposition": `attachment; filename="${fileName(classCode(d.klass), d.day)}"`,
      "Cache-Control": "private, no-store",
    },
  });
}
