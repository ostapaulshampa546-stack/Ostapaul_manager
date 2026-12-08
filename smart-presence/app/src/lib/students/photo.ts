/**
 * Photos d'élèves. Le téléphone recadre et réduit la photo AVANT l'envoi
 * (450 × 600, format JPEG) : pages légères, réseau mobile ménagé.
 * Le serveur revérifie tout : on ne fait jamais confiance au navigateur.
 */
export const PHOTO_BUCKET = "photos-eleves";
export const PHOTO_MAX_BYTES = 500 * 1024;
export const PHOTO_WIDTH = 450;
export const PHOTO_HEIGHT = 600;

/** Dimensions d'un JPEG (lecture des en-têtes SOF), ou null si ce n'est pas un JPEG valide. */
export function jpegSize(b: Uint8Array): { width: number; height: number } | null {
  if (b.length < 4 || b[0] !== 0xff || b[1] !== 0xd8 || b[2] !== 0xff) return null;
  let i = 2;
  while (i + 9 < b.length) {
    if (b[i] !== 0xff) return null;
    const marker = b[i + 1]!;
    if (marker === 0xd8 || (marker >= 0xd0 && marker <= 0xd7) || marker === 0x01) { i += 2; continue; }
    const len = (b[i + 2]! << 8) | b[i + 3]!;
    if (len < 2) return null;
    // SOF0..SOF15 sauf DHT (C4), JPG (C8), DAC (CC)
    if (marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc) {
      return { height: (b[i + 5]! << 8) | b[i + 6]!, width: (b[i + 7]! << 8) | b[i + 8]! };
    }
    i += 2 + len;
  }
  return null;
}

export function checkPhoto(b: Uint8Array): string | null {
  if (b.length === 0) return "Aucune photo reçue.";
  if (b.length > PHOTO_MAX_BYTES) return "Photo trop lourde. Reprenez-la depuis cet écran.";
  const size = jpegSize(b);
  if (!size) return "Ce fichier n'est pas une photo JPEG valide.";
  if (size.width < 150 || size.height < 200 || size.width > 1200 || size.height > 1600) {
    return "Dimensions de photo inattendues. Reprenez-la depuis cet écran.";
  }
  return null;
}
