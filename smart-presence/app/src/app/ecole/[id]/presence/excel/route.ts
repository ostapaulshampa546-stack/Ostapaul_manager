import { loadSchoolDay } from "@/lib/attendance/data";
import { dayWorkbook, fileName } from "@/lib/attendance/excel";

export const dynamic = "force-dynamic";

/** Excel de toute l'école pour un jour : une feuille par classe (classes visibles par la personne) */
export async function GET(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const d = await loadSchoolDay(id, new URL(req.url).searchParams.get("jour") ?? undefined);
  if (!d || !d.v.role || !["proprietaire", "administrateur", "secretariat"].includes(d.v.role)) {
    return new Response("Introuvable", { status: 404, headers: { "Cache-Control": "no-store" } });
  }
  const body = await dayWorkbook(d.v.school.name, d.tables, d.day, d.v.school.timezone);
  return new Response(new Uint8Array(body), {
    headers: {
      "Content-Type": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
      "Content-Disposition": `attachment; filename="${fileName("ecole", d.day)}"`,
      "Cache-Control": "private, no-store",
    },
  });
}
