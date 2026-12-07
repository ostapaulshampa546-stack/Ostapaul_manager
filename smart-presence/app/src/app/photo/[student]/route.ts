import { PHOTO_BUCKET } from "@/lib/students/photo";
import { adminClient, sessionClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

/**
 * Photo d'un élève, remise une par une. La base dit si la personne connectée a le droit
 * de voir cet élève (mêmes règles que la liste) ; sinon : « introuvable ».
 * Jamais de lien public, jamais gardée en cache.
 */
export async function GET(_: Request, { params }: { params: Promise<{ student: string }> }) {
  const { student } = await params;
  const none = () => new Response("Introuvable", { status: 404, headers: { "Cache-Control": "no-store" } });
  if (!/^[0-9a-f-]{36}$/.test(student)) return none();
  try {
    const supabase = await sessionClient();
    const { data } = await supabase.from("students").select("photo_path").eq("id", student).maybeSingle();
    if (!data?.photo_path) return none();
    const file = await adminClient().storage.from(PHOTO_BUCKET).download(data.photo_path);
    if (file.error || !file.data) return none();
    return new Response(file.data, {
      headers: {
        "Content-Type": "image/jpeg", "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff",
        "Content-Disposition": "inline",
      },
    });
  } catch {
    return none();
  }
}
