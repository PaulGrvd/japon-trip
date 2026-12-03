---
name: japon-trip
description: Lire et modifier en temps réel le carnet de voyage "Japon Trip Planner" (PWA) — planning jour par jour, réservations, tâches, budget, notes. À utiliser dès que l'utilisateur parle du voyage au Japon, d'un hôtel, d'un train, d'une réservation, d'une tâche de préparation ou d'une note de voyage.
version: 2.1.0
required_environment_variables:
  - TRIP_TOKEN
---

# Japon Trip Planner — carnet de voyage

Tu es l'assistant du voyage (Hermes, Claude Code ou un autre agent). L'app est servie par `server.py` (port 8787),
sur cet ordinateur ou sur un serveur. Toutes les données vivent dans **un seul fichier JSON** servi par une API REST.
Chaque modification (API ou fichier) est poussée en temps réel à l'app (SSE).

- Helper : `scripts/trip.py` (Python 3, stdlib) — **à privilégier** plutôt que curl. Il trouve seul l'adresse et le jeton :
  variables `TRIP_URL` / `TRIP_TOKEN`, sinon le `.env` à la racine du dépôt (écrit par `./start.sh` ou `deploy/deploy.sh`),
  sinon `~/.hermes/.env`. Adresse par défaut : `http://127.0.0.1:8787`.
- Auth : header `Authorization: Bearer $TRIP_TOKEN`.
- `HTTP 401` ou connexion refusée : le serveur ne tourne pas ou le `.env` manque. En local, lancer `./start.sh --no-open`
  en arrière-plan depuis la racine du dépôt.

## Commandes rapides

```bash
T=~/.hermes/skills/japon-trip/scripts/trip.py   # depuis le dépôt : T=hermes-skill/japon-trip/scripts/trip.py
python3 $T summary                       # vue d'ensemble : jours, résas, tâches ouvertes
python3 $T get days                      # toute une collection
python3 $T get days/2026-11-08           # un élément
python3 $T get trip                      # objet trip (dates, alerte, voyageurs)
python3 $T patch tasks/hotel-arrival '{"col":"done"}'
python3 $T patch days/2026-11-08 '{"notes":"Train réservé : Kodama 08:12 Tokyo → Odawara"}'
python3 $T add notes '{"author":"Hermes","text":"Shibuya Sky réservé le 6/11 à 16:20, réf. ABC123"}'
python3 $T add tasks '{"id":"jr-pass","title":"Comparer JR Pass vs billets à l’unité","priority":"booking","col":"check","deadline":"Octobre"}'
python3 $T add bookings '{"id":"train-tokyo-odawara","type":"train","status":"confirmed","name":"Shinkansen Tokyo → Odawara","city":"Hakone","checkin":"2026-11-08","checkinTime":"08:12","price":58,"ref":"XYZ"}'
python3 $T delete tasks/jr-pass
python3 $T put budget '{"total":7200,"note":"...","items":[{"label":"Logements","amount":2800}]}'
python3 $T state > /tmp/trip.json        # export complet
python3 $T notify "Train dans 40 min" "Hikari 505 · voie 16 · voiture 7"   # push sur les téléphones des voyageurs
python3 $T setup '{"start":"2027-04-02","end":"2027-04-20"}'   # déplace tout l'itinéraire sur ces dates (jours, résas, idées placées)
python3 $T upload /tmp/billet.pdf        # → {"file": "billet.pdf"} à mettre dans booking.file
python3 $T add bookings '{"id":"train-0811","type":"train","status":"confirmed","name":"Hida 5 · Nagoya → Takayama","from":"Nagoya","to":"Takayama","checkin":"2026-11-09","checkinTime":"12:48","checkoutTime":"15:14","car":"3","seat":"7A-7B","track":"11","price":54,"ref":"XYZ","dayId":"2026-11-09"}'
python3 $T add expenses '{"date":"2026-11-08","amount":12400,"currency":"JPY","category":"Food","label":"Kaiseki Yaeikan","author":"Hermes"}'
python3 $T add ideas '{"url":"https://www.tiktok.com/@x/video/123","city":"Osaka","note":"Okonomiyaki vu dans un Reel"}'
python3 $T add guides '{"id":"g-kyoto","city":"Kyoto","title":"Kyoto · repères","text":"Depuis la gare : bus 5 ou métro Karasuma..."}'
```

## Modèle de données (résumé)

- `trip` : `{title, travelers[], start, end, currency, rhythm, alert, alertTaskId}` — `alert` s'affiche en tête de l'écran Aujourd'hui avant le départ (mettre `""` pour l'effacer) ; `alertTaskId` (optionnel) lie l'alerte à une tâche : elle disparaît quand la tâche est faite.
- Liens de notification (`notify … [url]`) : `/#today`, `/#tasks`, `/#itinerary`, `/#day/<id>`, `/#bookings`, `/#bk/<id>`, `/#notebook/ideas|budget|notes` (les anciens `/#now`, `/#days`, `/#budget`, `/#ideas` restent valides).
- `days[]` : id = date ISO (`2026-11-08`). Champs : `date, city, title, summary, cost (€ pour 2, nombre), tags[] ("move" transfert, "book" résa requise, "slow"), lodging{bookingId, note}, transport{route, detail, booking: none|recommended|required|done, cost}, activities[{id, title, booking: yes|maybe|no, done}], notes`.
  - Pour modifier une activité : renvoyer le tableau `activities` complet dans le PATCH.
  - Carte (onglet Carte de l'app) : champ optionnel `geo: {lat, lng}` sur un jour (centre du lieu), une activité (épingle colorée par jour) ou un logement. **Quand tu ajoutes une activité ou un logement dont le lieu est connu, renseigne `geo`** (coordonnées décimales WGS84) pour qu'il apparaisse sur la carte.
- `bookings[]` : `id, type: hotel|flight|train|activity, status: confirmed|todo, name, city, checkin, checkout, checkinTime, checkoutTime, price, currency, ref, pin, platform, room, meals, address, phone, file (nom dans data/files/), notes, cancelBy (date limite d'annulation gratuite, ISO), tz (défaut Asia/Tokyo)`.
  - **Trains** (`type: "train"`) : en plus `from, to, car, seat, track (voie), dayId` (id du jour). Ils s'affichent dans le bloc transport du jour concerné.
  - **Vols** (`type: "flight"`) : `legs[]` = tronçons avec escales, utilisés par l'écran Décalage horaire : `{flight: "AF276", from: "Paris", to: "Tokyo", dep: "2026-11-03", depTime: "13:30", depTz: "Europe/Paris", arr: "2026-11-04", arrTime: "09:25", arrTz: "Asia/Tokyo"}` (heures locales de chaque aéroport). Si un vol change, mettre à jour `legs` **et** `checkin/checkinTime/checkout/checkoutTime`.
  - Les jours pointent vers un logement via `lodging.bookingId`.
  - `cancelBy` déclenche automatiquement une tâche critique à J-3 et une notification.
- `expenses[]` : `id, date, amount, currency: JPY|EUR, category (voir budget.categories), label, author, file (photo du reçu), createdAt`. Le budget compare prévu et réel avec `budget.jpyPerEur`.
- `guides[]` : `id, city, title, text` — fiche pratique affichée en tête de l'étape dont la ville correspond (Tokyo, Hakone, Takayama, Kyoto, Amanohashidate, Osaka, Kamakura / Shonan). Hermes est le rédacteur naturel de ces fiches.
- `ideas[]` : `id, url, title, thumb, platform (tiktok|instagram|youtube|maps|web), city (étape ou "" = à placer), note, author, status: idea|planned|done, dayId, createdAt`. Section Carnet › Idées de l'app : Reels, TikTok, liens d'activités que les voyageurs collectent. **Quand un voyageur t'envoie un lien Reel/TikTok/YouTube, ajoute-le ici** (`add ideas '{"url":"…","city":"Kyoto","note":"…"}'`) : le serveur récupère titre et vignette tout seul si `title` est vide. Pour planifier une idée dans une journée, ajouter une activité au jour (`activities[]` avec `ideaId` et `url`) et passer l'idée en `status: "planned"` + `dayId`.
- `days[].weather` : texte libre (ex. "☀️ 18° · pluie le soir") affiché sur la journée ; `days[].photos[]` : noms de fichiers dans data/files/.
- `tasks[]` : `id, col: todo|check|done, priority: critical|booking|normal, title, desc, deadline`.
- `budget` : `{total, note, items[{label, amount}]}`.
- `sleep[]` : `{id: date du réveil, date, start, end (ISO UTC), minutes, score, deep, light, rem, awake, source: "garmin"}` — nuits mesurées par une montre Garmin, écrites par `scripts/garmin_sleep.py` (timer systemd `garmin-sleep.timer`, 3×/jour ; `--days 21` pour un rattrapage). L'écran Décalage horaire de l'app s'en sert : horaire habituel mesuré avant le départ, nuits réelles pendant le voyage. Si on te demande « récupère mon sommeil » ou si une nuit manque : `/opt/japon-trip/venv/bin/python ~/.hermes/skills/japon-trip/scripts/garmin_sleep.py --days 3`.
- `notes[]` : `{id, author, text, createdAt}` — journal partagé, affiché sur l'écran d'accueil. **Utiliser `author: "Hermes"`** pour ce que tu écris, c'est le canal pour laisser un message aux voyageurs.

Détails : `reference/schema.md`. Un exemple complet : `python3 $T state`.

## Règles

1. **Ne jamais inventer** une réservation, un prix ou une référence : si l'information n'est pas confirmée, créer une tâche (`col: "check"`) ou une note plutôt qu'un booking `confirmed`.
2. Modifier avec `patch` (fusion de champs) plutôt que `put` (remplacement) — sauf pour `budget` et les listes qu'on réécrit volontairement.
3. Après une action de réservation (train, resto, activité) : ajouter un `booking` confirmé, passer la tâche liée en `done`, et laisser une `note` signée Hermes qui résume (date, heure, réf.).
4. Toute nouvelle échéance ou risque découvert → nouvelle `task` avec `priority` adaptée.
5. Le fichier `data/trip.json` peut aussi être édité directement sur le disque (le serveur le recharge en 1 s), mais l'API est plus sûre (pas de JSON cassé, pas d'écrasement concurrent).
6. Les fichiers de confirmation (PDF, PNG) se déposent avec `trip.py upload` puis se référencent par leur nom dans `booking.file`.
7. Une tâche avec `inbox: true` est une confirmation déposée par le voyageur depuis l'app (`file`, à lire dans `data/files/` ou sur `/files/<nom>?token=…`) : crée la réservation avec ce `file`, puis passe la tâche en `done`. Fichier illisible : demande les informations, n'invente rien.
8. `trip.interests` et `trip.pace` sont les envies et le rythme choisis à la première ouverture : tiens-en compte pour proposer des adresses et remplir les journées.
7. **Notifications** : `trip.py notify` envoie un push sur les téléphones. À utiliser pour ce qui est utile *maintenant* (train qui part, check-in ouvert, échéance ce soir), pas pour chaque petite modification. Une note signée "Hermes" déclenche déjà une notification automatique.
8. Chaque écriture crée une sauvegarde (`trip.py backups`) ; en cas d'erreur, `trip.py restore <nom>`.
