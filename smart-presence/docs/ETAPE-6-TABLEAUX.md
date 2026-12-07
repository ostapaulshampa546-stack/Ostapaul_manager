# Étape 6 — Tableaux de présence (par classe, par jour) et exports

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000012_attendance_tables.sql`, `app/src/lib/attendance/`,
`app/src/app/ecole/[id]/classe/[classId]/presence/`, `app/src/app/ecole/[id]/presence/`, `app/src/components/DaySheet.tsx`.
Tests : 347 vérifications dans la base + 96 tests du code serveur, tous réussis.
Exemples (données fictives) : `design/exemple-tableau-presence.pdf`, `design/exemple-tableau-presence.xlsx`, captures 36 à 38.

## Choix validés par Paul (2026-12-07)
- Corrigent tout : secrétariat, administrateurs, propriétaire. L'enseignant de la classe écrit seulement le **motif**.
- Élève non scanné : « Pas encore arrivé » jusqu'à l'heure de retard + 2 h (09:30), puis « Absent ». Jours passés : « Absent ».
- Jours passés : corrections pendant **7 jours** ; ensuite propriétaire et administrateurs seulement.

## Le tableau
- Page d'une classe → « Tableau de présence ». Veille / lendemain / choix du jour.
- Résumé : présents, en retard, absents, pas encore arrivés.
- Une ligne par élève, dans l'ordre des matricules : nom, statut, heure, motif. Toucher une ligne pour corriger.
- Un élève inscrit après ce jour-là, ou parti avant, n'apparaît pas.
- Qui voit : direction et secrétariat (toutes les classes), enseignant (ses classes). L'agent de scan : non.

## Corrections (toutes inscrites au journal, avec « avant / après »)
- Carte oubliée : « Présent » ou « En retard » avec l'heure d'arrivée (heure de l'école).
- Absent, avec motif. « Annuler la correction » : retour au calcul automatique.
- Un scan peut être corrigé (par exemple une erreur).
- Motif : 200 caractères au plus ; pas de motif pour un élève présent.

## Exports
- **PDF / Imprimer** : feuille A4 (colonnes N°, Nom, Postnom, Prénom, Date, Heure, Statut, Motif), résumé, date
  d'impression, visa de la direction. Le PDF se fait avec « Imprimer » → « Enregistrer en PDF » (téléphone ou ordinateur).
- **Excel** : même colonnes, statut en couleur, filtres, en-tête figé.
- **Présences du jour** (direction et secrétariat, depuis la page de l'école) : résumé par classe, PDF de toutes les
  classes (une page par classe) et Excel (une feuille par classe).
- Fichiers jamais gardés en cache.

## Pas encore fait (à proposer)
- Récapitulatif par semaine, par mois ou par élève (nombre d'absences, de retards).
- Jours sans classe (week-ends, congés) : aujourd'hui, le tableau d'un dimanche montre tout le monde absent.
