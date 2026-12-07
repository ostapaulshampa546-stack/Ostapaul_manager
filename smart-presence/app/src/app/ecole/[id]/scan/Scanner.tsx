"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { rosterAction, scanAction, scanCountAction, syncAction } from "@/app/actions/scan";
import { MAX_BATCH, offlineView, problemsOf, rosterIsOld, type QueuedScan, type Roster } from "@/lib/scan/offline";
import { scanView, type ScanView, type Tone } from "@/lib/scan/result";
import { loadNotes, loadQueue, loadRoster, saveNotes, saveQueue, saveRoster, sha256Hex } from "@/lib/scan/storage";

type School = { id: string; name: string; timezone: string; lateTime: string };
/** Appel d'une classe (école « en classe ») : seuls ses élèves sont acceptés */
export type CallInfo = { classId: string; code: string; closedAt: string | null };
type Shown = { view: ScanView; photo: string | null; withPhoto: boolean } | { error: string };
type Detector = { detect(src: CanvasImageSource): Promise<{ rawValue: string }[]> };

const HOLD_MS: Record<Tone, number> = { vert: 2200, orange: 2600, bleu: 2600, rouge: 5000, attente: 2600 };
const SOUND: Record<Tone, number> = { vert: 880, orange: 660, bleu: 520, rouge: 220, attente: 600 };
const BUZZ: Record<Tone, number[]> = { vert: [80], orange: [80, 60, 80], bleu: [40, 40, 40], rouge: [400], attente: [60, 60, 60] };
const NETWORK = "réseau";   // marque d'une panne de connexion (pas une réponse de la base)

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

export function Scanner({ school, call, onScanned }: { school: School; call?: CallInfo; onScanned?: () => void }) {
  const klass = call?.classId ?? null;
  const store = klass ? `${school.id}:${klass}` : school.id;   // liste et file à part pour chaque appel
  const closedAt = call?.closedAt ?? null;
  const scanned = useRef(onScanned);
  useEffect(() => { scanned.current = onScanned; }, [onScanned]);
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
  const [roster, setRoster] = useState<Roster | null>(null);
  const [queue, setQueue] = useState<QueuedScan[]>([]);
  const [notes, setNotes] = useState<string[]>([]);
  const [sending, setSending] = useState(false);
  const queueRef = useRef<QueuedScan[]>([]);
  const rosterRef = useRef<Roster | null>(null);
  const syncing = useRef(false);

  const setQ = (q: QueuedScan[]) => { queueRef.current = q; setQueue(q); saveQueue(store, q); };

  // Liste de l'école pour le mode sans internet (renouvelée à l'ouverture, puis toutes les 30 minutes)
  const refreshRoster = useCallback(async () => {
    if (!navigator.onLine) return;
    try {
      const r = await rosterAction(school.id, klass);
      if (r.ok) { const ro = { savedAt: new Date().toISOString(), entries: r.entries }; rosterRef.current = ro; setRoster(ro); saveRoster(store, ro); }
    } catch { /* pas d'internet : on garde l'ancienne liste */ }
  }, [school.id, klass, store]);

  // Envoi des scans faits sans internet, 200 à la fois
  const sync = useCallback(async () => {
    if (syncing.current || queueRef.current.length === 0 || !navigator.onLine) return;
    syncing.current = true; setSending(true);
    try {
      while (queueRef.current.length > 0) {
        const batch = queueRef.current.slice(0, MAX_BATCH);
        const r = await syncAction(school.id, deviceId(), new Date().toISOString(),
                                   batch.map(({ id, token, at }) => ({ id, token, at })), klass);
        if (!r.ok && r.retry) break;   // service momentanément absent : on réessaiera sans rien dire
        if (!r.ok) { setNotes((n) => { const m = [...n, `Envoi refusé : ${r.error}`]; saveNotes(store, m); return m; }); break; }
        const done = new Set(r.replies.map((x) => x.id));
        const found = problemsOf(r.replies, batch, school.timezone);
        if (found.length) setNotes((n) => { const m = [...n, ...found]; saveNotes(store, m); return m; });
        setQ(queueRef.current.filter((q) => !done.has(q.id)));
        if (done.size === 0) break;
      }
      if (klass) scanned.current?.(); else scanCountAction(school.id).then(setCount).catch(() => undefined);
    } catch { /* coupure pendant l'envoi : on réessaiera (la base ne compte pas deux fois) */ }
    finally { syncing.current = false; setSending(false); }
  }, [school.id, school.timezone, klass, store]);

  useEffect(() => {
    const ro = loadRoster(store); rosterRef.current = ro; setRoster(ro);
    queueRef.current = loadQueue(store); setQueue(queueRef.current);
    setNotes(loadNotes(store));
    navigator.serviceWorker?.register("/sw.js").catch(() => undefined);
    // le lecteur de QR est chargé tout de suite : il doit être sur le téléphone avant une coupure d'internet
    if (!("BarcodeDetector" in window)) import("jsqr").catch(() => undefined);
    refreshRoster();
    const t1 = setInterval(refreshRoster, 30 * 60_000);
    const t2 = setInterval(sync, 20_000);
    const back = () => { sync(); refreshRoster(); };
    addEventListener("online", back);
    sync();
    return () => { clearInterval(t1); clearInterval(t2); removeEventListener("online", back); };
  }, [store, refreshRoster, sync]);

  useEffect(() => {
    setPhotos(localStorage.getItem("sp-photos") !== "non");
    setOnline(navigator.onLine);
    const up = () => setOnline(true), down = () => setOnline(false);
    addEventListener("online", up); addEventListener("offline", down);
    if (!klass) scanCountAction(school.id).then(setCount).catch(() => undefined);
    return () => { removeEventListener("online", up); removeEventListener("offline", down); };
  }, [school.id, klass]);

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
    const offline = async () => {
      const at = new Date().toISOString();
      const hash = await sha256Hex(text.trim());
      const view = offlineView(rosterRef.current?.entries[hash], at, queueRef.current, hash, school.timezone, school.lateTime,
                               klass ? { closedAt } : undefined);
      if (view.title !== "Déjà scanné") {
        setQ([...queueRef.current, { id: crypto.randomUUID(), token: text.trim().slice(0, 200), hash, at }]);
      }
      feedback(view.tone);
      setShown({ view, photo: null, withPhoto: false });
      timer.current = setTimeout(dismiss, HOLD_MS.attente);
    };
    if (!navigator.onLine) { try { await offline(); } catch { busy.current = false; } return; }
    try {
      let r: Awaited<ReturnType<typeof scanAction>>;
      try { r = await scanAction(school.id, text, deviceId(), photos, klass); } catch { throw new Error(NETWORK); }
      if (!r.ok && r.retry) throw new Error(NETWORK);
      if (!r.ok) { feedback("rouge"); setShown({ error: r.error }); timer.current = setTimeout(dismiss, 4000); return; }
      const view = scanView(r.row, school.timezone);
      feedback(view.tone);
      setShown({ view, photo: r.photo, withPhoto: photos });
      if (view.code === "present" || view.code === "retard") {
        if (klass) scanned.current?.(); else scanCountAction(school.id).then(setCount).catch(() => undefined);
      }
      timer.current = setTimeout(dismiss, HOLD_MS[view.tone]);
    } catch {
      // Le service ne répond pas (réseau faible) : le scan est gardé sur le téléphone
      try { await offline(); } catch { busy.current = false; }
    }
  }, [school.id, school.timezone, school.lateTime, photos, dismiss, klass, closedAt]);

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
      if (!detector) {
        try { jsQR = (await import("jsqr")).default; }
        catch { setCamError("Lecteur de QR absent de ce téléphone : ouvrez la page une fois avec internet."); return; }
      }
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
    <div className={call ? "scan scan-appel" : "scan"}>
      <div className="scan-haut">
        <a href={klass ? `/ecole/${school.id}/appel` : `/ecole/${school.id}`} aria-label="Retour">‹</a>
        {call
          ? <div><strong>Appel {call.code}</strong>
              <small>{closedAt ? "Appel terminé : un élève scanné maintenant est en retard" : "Scanné avant la fin de l'appel : présent"}</small></div>
          : <div><strong>{school.name}</strong><small>Retard après {school.lateTime}</small></div>}
        {count && (
          <div className="scan-compteur" aria-label="Arrivés aujourd'hui">
            <strong>{count.present + count.retard}</strong><small>/ {count.total}</small>
          </div>
        )}
      </div>
      {(!online || queue.length > 0) && (
        <p className="scan-hors-ligne">
          {!online ? "Sans internet — " : ""}
          {queue.length > 0 ? `${queue.length} scan(s) à envoyer${sending ? " (envoi…)" : ""}` : "les scans seront gardés sur le téléphone"}
        </p>
      )}
      {rosterIsOld(roster) && (
        <p className="scan-hors-ligne alerte">
          {(klass ? "Liste de la classe" : "Liste de l'école") + (roster ? " ancienne (plus de 24 h)" : " pas encore sur ce téléphone")} : sans internet, les noms ne
          s&apos;afficheront pas.
        </p>
      )}
      {notes.length > 0 && (
        <div className="scan-signal" role="alert">
          <strong>À l&apos;envoi :</strong>
          <ul>{notes.map((n, i) => <li key={i}>{n}</li>)}</ul>
          <button className="bouton discret" onClick={() => { setNotes([]); saveNotes(store, []); }}>J&apos;ai vu</button>
        </div>
      )}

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
