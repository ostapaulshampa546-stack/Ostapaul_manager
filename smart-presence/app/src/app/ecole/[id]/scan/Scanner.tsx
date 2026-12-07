"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { scanAction, scanCountAction } from "@/app/actions/scan";
import { scanView, type ScanView, type Tone } from "@/lib/scan/result";

type School = { id: string; name: string; timezone: string; lateTime: string };
type Shown = { view: ScanView; photo: string | null; withPhoto: boolean } | { error: string };
type Detector = { detect(src: CanvasImageSource): Promise<{ rawValue: string }[]> };

const HOLD_MS: Record<Tone, number> = { vert: 2200, orange: 2600, bleu: 2600, rouge: 5000 };
const SOUND: Record<Tone, number> = { vert: 880, orange: 660, bleu: 520, rouge: 220 };
const BUZZ: Record<Tone, number[]> = { vert: [80], orange: [80, 60, 80], bleu: [40, 40, 40], rouge: [400] };

/** Identifiant de ce téléphone (aléatoire, gardé sur l'appareil) : sert au contrôle des scans */
function deviceId(): string {
  const k = "sp-appareil";
  let id = localStorage.getItem(k);
  if (!id || !/^[A-Za-z0-9_-]{8,64}$/.test(id)) {
    const b = crypto.getRandomValues(new Uint8Array(12));
    id = "tel-" + btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
    localStorage.setItem(k, id);
  }
  return id;
}

export function Scanner({ school }: { school: School }) {
  const video = useRef<HTMLVideoElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const stream = useRef<MediaStream | null>(null);
  const busy = useRef(false);
  const last = useRef<{ text: string; at: number }>({ text: "", at: 0 });
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const audio = useRef<AudioContext | null>(null);
  const [on, setOn] = useState(false);
  const [camError, setCamError] = useState<string | null>(null);
  const [shown, setShown] = useState<Shown | null>(null);
  const [count, setCount] = useState<{ present: number; retard: number; total: number } | null>(null);
  const [photos, setPhotos] = useState(true);
  const [torch, setTorch] = useState<boolean | null>(null);   // null : pas de lampe sur ce téléphone
  const [online, setOnline] = useState(true);

  useEffect(() => {
    setPhotos(localStorage.getItem("sp-photos") !== "non");
    setOnline(navigator.onLine);
    const up = () => setOnline(true), down = () => setOnline(false);
    addEventListener("online", up); addEventListener("offline", down);
    scanCountAction(school.id).then(setCount).catch(() => undefined);
    return () => { removeEventListener("online", up); removeEventListener("offline", down); };
  }, [school.id]);

  const feedback = (tone: Tone) => {
    navigator.vibrate?.(BUZZ[tone]);
    try {
      const ctx = audio.current ?? (audio.current = new AudioContext());
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.frequency.value = SOUND[tone]; g.gain.value = 0.15;
      o.connect(g).connect(ctx.destination); o.start(); o.stop(ctx.currentTime + (tone === "rouge" ? 0.45 : 0.15));
    } catch { /* pas de son : tant pis */ }
  };

  const dismiss = useCallback(() => { clearTimeout(timer.current); setShown(null); busy.current = false; }, []);

  const handle = useCallback(async (text: string) => {
    const now = Date.now();
    if (busy.current || (text === last.current.text && now - last.current.at < 5000)) return;
    busy.current = true; last.current = { text, at: now };
    try {
      const r = await scanAction(school.id, text, deviceId(), photos);
      if (!r.ok) { feedback("rouge"); setShown({ error: r.error }); timer.current = setTimeout(dismiss, 4000); return; }
      const view = scanView(r.row, school.timezone);
      feedback(view.tone);
      setShown({ view, photo: r.photo, withPhoto: photos });
      if (view.code === "present" || view.code === "retard") scanCountAction(school.id).then(setCount).catch(() => undefined);
      timer.current = setTimeout(dismiss, HOLD_MS[view.tone]);
    } catch {
      feedback("rouge");
      setShown({ error: navigator.onLine ? "Le service ne répond pas. Réessayez." : "Pas d'internet. Le scan sans internet arrive à l'étape suivante." });
      timer.current = setTimeout(dismiss, 4000);
    }
  }, [school.id, school.timezone, photos, dismiss]);

  const start = async () => {
    setCamError(null);
    audio.current ??= new AudioContext();
    try {
      const s = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: "environment" }, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false,
      });
      stream.current = s;
      const v = video.current!; v.srcObject = s; await v.play();
      const track = s.getVideoTracks()[0];
      const caps = (track?.getCapabilities?.() ?? {}) as { torch?: boolean };
      setTorch(caps.torch ? false : null);
      setOn(true);
    } catch {
      setCamError("La caméra n'a pas pu démarrer. Autorisez la caméra pour SMART PRESENCE dans le navigateur, puis réessayez.");
    }
  };

  const stop = () => { stream.current?.getTracks().forEach((t) => t.stop()); stream.current = null; setOn(false); setTorch(null); };
  useEffect(() => () => stream.current?.getTracks().forEach((t) => t.stop()), []);

  const toggleTorch = async () => {
    const track = stream.current?.getVideoTracks()[0];
    if (!track || torch === null) return;
    try { await track.applyConstraints({ advanced: [{ torch: !torch } as MediaTrackConstraintSet] }); setTorch(!torch); } catch { setTorch(null); }
  };

  // Lecture des QR : détecteur du téléphone si présent (rapide), sinon jsQR
  useEffect(() => {
    if (!on) return;
    let stopped = false;
    let detector: Detector | null = null;
    let jsQR: typeof import("jsqr").default | null = null;
    const W = window as unknown as { BarcodeDetector?: new (o: { formats: string[] }) => Detector };
    (async () => {
      if (W.BarcodeDetector) { try { detector = new W.BarcodeDetector({ formats: ["qr_code"] }); } catch { detector = null; } }
      if (!detector) jsQR = (await import("jsqr")).default;
      while (!stopped) {
        await new Promise((r) => setTimeout(r, 120));
        const v = video.current;
        if (!v || busy.current || v.readyState < 2) continue;
        try {
          let text: string | null = null;
          if (detector) {
            text = (await detector.detect(v))[0]?.rawValue ?? null;
          } else if (jsQR && canvas.current) {
            const w = 640, h = Math.round((v.videoHeight / v.videoWidth) * w) || 360;
            const c = canvas.current; c.width = w; c.height = h;
            const ctx = c.getContext("2d", { willReadFrequently: true })!;
            ctx.drawImage(v, 0, 0, w, h);
            text = jsQR(ctx.getImageData(0, 0, w, h).data, w, h, { inversionAttempts: "dontInvert" })?.data ?? null;
          }
          if (text) await handle(text);
        } catch { /* image illisible : on continue */ }
      }
    })();
    return () => { stopped = true; };
  }, [on, handle]);

  const setPhotoPref = (v: boolean) => { setPhotos(v); localStorage.setItem("sp-photos", v ? "oui" : "non"); };

  return (
    <div className="scan">
      <div className="scan-haut">
        <a href={`/ecole/${school.id}`} aria-label="Retour à l'école">‹</a>
        <div><strong>{school.name}</strong><small>Retard après {school.lateTime}</small></div>
        {count && (
          <div className="scan-compteur" aria-label="Arrivés aujourd'hui">
            <strong>{count.present + count.retard}</strong><small>/ {count.total}</small>
          </div>
        )}
      </div>
      {!online && <p className="scan-hors-ligne">Pas d&apos;internet</p>}

      <div className="scan-camera">
        <video ref={video} playsInline muted />
        <canvas ref={canvas} hidden />
        {on && <div className="scan-viseur" aria-hidden="true" />}
        {!on && (
          <div className="scan-depart">
            <p>Placez la carte (côté QR) devant la caméra.</p>
            <button className="bouton" onClick={start}>Démarrer la caméra</button>
            {camError && <p className="message erreur" role="alert">{camError}</p>}
          </div>
        )}

        {shown && (
          <button className={`scan-resultat ${"error" in shown ? "rouge" : shown.view.tone}`} onClick={dismiss}
                  aria-live="assertive">
            {"error" in shown ? (
              <><strong className="scan-titre">Erreur</strong><span>{shown.error}</span></>
            ) : (
              <>
                <strong className="scan-titre">{shown.view.title}</strong>
                {shown.view.name && (
                  <span className="scan-eleve">
                    {shown.withPhoto && (shown.photo
                      ? <img src={shown.photo} alt="" />
                      : <span className="scan-sans-photo">Pas de photo</span>)}
                    <span><b>{shown.view.name}</b><br />{shown.view.classCode} · {shown.view.matricule}</span>
                  </span>
                )}
                {shown.view.detail && <span>{shown.view.detail}</span>}
              </>
            )}
            <small>Touchez pour scanner le suivant</small>
          </button>
        )}
      </div>

      <div className="scan-bas">
        {on && <button className="bouton discret" onClick={stop}>Arrêter</button>}
        {on && torch !== null && <button className="bouton discret" onClick={toggleTorch}>{torch ? "Éteindre la lampe" : "Lampe"}</button>}
        <label className="scan-option">
          <input type="checkbox" checked={photos} onChange={(e) => setPhotoPref(e.target.checked)} />
          Montrer la photo (environ 50 Ko par élève)
        </label>
      </div>
    </div>
  );
}
