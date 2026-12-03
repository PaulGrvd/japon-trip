# Schéma complet de trip.json

```json
{
  "version": 12,                      // incrémenté par le serveur à chaque écriture
  "updatedAt": "2026-09-13T13:00:00+00:00",
  "trip": {
    "title": "Japon Trip Planner", "travelers": ["Alice", "Bob"],
    "start": "2026-11-03", "end": "2026-11-27", "currency": "EUR",
    "rhythm": "Slow travel + travail + vie locale",
    "alert": "Texte affiché en rouge sur l'accueil avant le départ ('' pour masquer)",
    "alertTaskId": "hotel-arrival",     // optionnel : l'alerte disparaît quand cette tâche passe en done
    "onboarded": true,                  // posé à la fin de la configuration de première ouverture ; absent = l'app affiche l'accueil (dates, réservations, envies)
    "interests": ["food", "temple"],    // envies choisies à l'accueil : food, cafe, temple, nature, onsen, pop, shop, art, night, craft (filtre « Pour toi » des idées)
    "pace": "slow",                     // rythme souhaité : slow | balanced | full
    "home": "Paris", "homeTz": "Europe/Paris", "tz": "Asia/Tokyo"   // optionnels (valeurs par défaut) : maison et fuseaux du plan anti-jet lag (#jetlag) ; toutes ses heures sont affichées à l'heure de la maison
  },
  "days": [{
    "id": "2026-11-08", "date": "2026-11-08", "city": "Hakone",
    "title": "Tokyo → Hakone", "summary": "Transfert, Fuji si météo, ryokan + onsen.",
    "cost": 465,                        // € pour 2, estimation
    "tags": ["move", "book"],           // move = transfert, book = résa requise, slow = journée lente
    "lodging": {"bookingId": "hotel-hakone-yaeikan", "note": "Check-in 15:00–19:00"},
    "transport": {"route": "Tokyo → Odawara → Hakone-Yumoto", "detail": "...", "booking": "required", "cost": "≈ 55–70 € pour 2"},
    "geo": {"lat": 35.2323, "lng": 139.1069},   // optionnel : centre du lieu sur la carte (onglet Carte)
    "activities": [{"id": "a1", "title": "Lac Ashi", "booking": "maybe", "done": false, "geo": {"lat": 35.2437, "lng": 139.0198}}],  // geo optionnel : épingle colorée par jour
    "notes": "Texte libre du jour"
  }],
  "bookings": [{
    "id": "hotel-hakone-yaeikan", "type": "hotel", "status": "confirmed",
    "name": "Hakone Onsen Ryokan Yaeikan", "city": "Hakone",
    "checkin": "2026-11-08", "checkout": "2026-11-09", "checkinTime": "15:00–19:00", "checkoutTime": "10:00",
    "price": 340, "currency": "EUR", "ref": "1234.567.890", "pin": "0000", "platform": "Booking.com",
    "room": "Chambre supérieure style japonais", "meals": "Dîner + petit-déjeuner inclus",
    "address": "Yumoto 484, Hakone 250-0311", "phone": "+81 460 00 0000",
    "file": "confirmation-hakone.pdf",   // dans data/files/
    "geo": {"lat": 35.2299, "lng": 139.1006},    // optionnel : épingle logement sur la carte (aussi pour type "activity")
    "notes": "..."
  }],
  "tasks": [{"id": "trains", "col": "todo", "priority": "booking", "title": "...", "desc": "...", "deadline": "À partir du 8 oct."}],
  // confirmation déposée depuis l'app, à transformer en réservation : {"inbox": true, "file": "confirmation-xxx.pdf", "col": "todo", "priority": "booking", ...}
  "budget": {"note": "...", "jpyPerEur": 165, "items": [{"label": "Vols", "amount": 1500}, {"label": "Logements", "amount": 2800}]},  // prévu = somme des items (pas de total séparé)
  "notes": [{"id": "n1", "author": "Hermes", "text": "...", "createdAt": "2026-09-13T13:00:00+00:00"}]
  // notes venues du lien de partage : "via": "partage" (+ "dayId" optionnel = id du jour commenté), author = prénom du visiteur
}
```


## bookings[].legs — tronçons d'un vol (escales)

```jsonc
"legs": [
  {"flight": "AY1574", "from": "Paris", "to": "Helsinki", "dep": "2026-11-03", "depTime": "11:00", "depTz": "Europe/Paris", "arr": "2026-11-03", "arrTime": "15:00", "arrTz": "Europe/Helsinki"},
  {"flight": "AY73", "from": "Helsinki", "to": "Tokyo", "dep": "2026-11-03", "depTime": "17:30", "depTz": "Europe/Helsinki", "arr": "2026-11-04", "arrTime": "13:55", "arrTz": "Asia/Tokyo"}
]
```
Heures locales de chaque aéroport. L'écran Décalage horaire s'en sert pour savoir si l'on est au sol, dans l'avion ou à l'escale (sommeil, lumière, sieste adaptés). Sans `legs`, le vol est un seul tronçon départ → arrivée.

## sleep[] — nuits mesurées (Garmin)

```jsonc
{ "id": "2026-11-05", "date": "2026-11-05",           // date du réveil (calendarDate Garmin)
  "start": "2026-11-04T15:50:00Z", "end": "2026-11-04T21:20:00Z",   // ISO UTC
  "minutes": 330, "score": 58, "deep": 70, "light": 150, "rem": 100, "awake": 10,
  "source": "garmin", "updatedAt": "2026-11-05T00:05:00Z" }
```
Écrit par `scripts/garmin_sleep.py` (`PUT /api/sleep/<date>`, idempotent). Lu par l'écran Décalage horaire : médiane des 21 nuits avant le plan = horaire habituel (≥ 5 nuits), nuit réelle à la place de la nuit prévue pendant le voyage. Jamais exposé par le lien de partage.

## API REST (toutes les routes sous /api, auth Bearer)

| Méthode | Route | Effet |
|---|---|---|
| GET | /health | sans auth : `{ok, version, updatedAt}` |
| GET | /state | tout le JSON |
| PUT | /state | remplace tout (envoyer `version` courant : 409 si périmé) |
| GET | /events | flux SSE (`event: change`) |
| GET | /files | liste des fichiers de confirmation |
| GET/PATCH/PUT | /trip, /budget | objet simple (PATCH = fusion) |
| POST | /setup | `{start, end, unconfirm}` : décale journées, réservations et idées placées pour que le voyage commence à `start` ; `unconfirm` repasse en « à réserver » les réservations sans référence, fichier ni prix |
| GET | /days, /bookings, /tasks, /notes | collection |
| POST | /days … | ajoute (id généré si absent) |
| PUT | /days … | remplace toute la collection (tableau) |
| GET/PATCH/PUT/DELETE | /days/{id} … | un élément (PATCH = fusion superficielle) |

Les fichiers de confirmation sont servis sur `/files/<nom>?token=…`.
