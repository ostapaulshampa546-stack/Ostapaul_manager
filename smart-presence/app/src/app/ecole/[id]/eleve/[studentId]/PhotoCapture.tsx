"use client";
import { useActionState, useRef, useState, startTransition } from "react";
import { uploadPhotoAction, type StudentFormState } from "../../../../actions/students";
import { FormError } from "@/components/Field";
import { PHOTO_HEIGHT, PHOTO_WIDTH } from "@/lib/students/photo";

/** Recadre au format portrait 3:4 (centre) et réduit à 450 × 600, en JPEG. Aucune donnée GPS ne reste. */
async function toCardPhoto(file: File): Promise<Blob> {
  const bmp = await createImageBitmap(file, { imageOrientation: "from-image" });
  const target = PHOTO_WIDTH / PHOTO_HEIGHT;
  let sw = bmp.width, sh = bmp.height;
  if (sw / sh > target) sw = Math.round(sh * target); else sh = Math.round(sw / target);
  const canvas = document.createElement("canvas");
  canvas.width = PHOTO_WIDTH; canvas.height = PHOTO_HEIGHT;
  const ctx = canvas.getContext("2d")!;
  ctx.drawImage(bmp, (bmp.width - sw) / 2, (bmp.height - sh) / 2, sw, sh, 0, 0, PHOTO_WIDTH, PHOTO_HEIGHT);
  bmp.close();
  return new Promise((ok, ko) => canvas.toBlob((b) => (b ? ok(b) : ko(new Error("photo"))), "image/jpeg", 0.85));
}

export function PhotoCapture({ schoolId, studentId, hasPhoto }: { schoolId: string; studentId: string; hasPhoto: boolean }) {
  const [state, action, pending] = useActionState<StudentFormState, FormData>(uploadPhotoAction, {});
  const [preview, setPreview] = useState<{ url: string; blob: Blob } | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const input = useRef<HTMLInputElement>(null);

  async function pick(file: File | undefined) {
    setErr(null);
    if (!file) return;
    try {
      const blob = await toCardPhoto(file);
      if (preview) URL.revokeObjectURL(preview.url);
      setPreview({ url: URL.createObjectURL(blob), blob });
    } catch { setErr("Impossible de lire cette photo. Réessayez."); }
  }

  function send() {
    if (!preview) return;
    const fd = new FormData();
    fd.set("school", schoolId); fd.set("student", studentId);
    fd.set("photo", preview.blob, "photo.jpg");
    startTransition(() => action(fd));
    URL.revokeObjectURL(preview.url);
    setPreview(null);
  }

  return (
    <div>
      <input ref={input} type="file" accept="image/*" capture="environment" className="visuellement-cache"
             onChange={(e) => { void pick(e.target.files?.[0]); e.target.value = ""; }} />
      {preview ? (
        <>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={preview.url} alt="Aperçu de la photo" className="photo apercu" />
          <p className="aide">Le visage est-il net, bien éclairé et centré ?</p>
          <button type="button" className="bouton" onClick={send}>Enregistrer cette photo</button>
          <button type="button" className="bouton discret" onClick={() => input.current?.click()}>Reprendre</button>
        </>
      ) : (
        <button type="button" className="bouton secondaire" disabled={pending} onClick={() => input.current?.click()}>
          {pending ? "Envoi…" : hasPhoto ? "Changer la photo" : "Prendre la photo"}</button>
      )}
      <FormError error={err ?? state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
    </div>
  );
}
