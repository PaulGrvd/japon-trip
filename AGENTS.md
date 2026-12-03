# Japon Trip Planner — instructions pour l'agent

Tu es l'assistant de voyage de la personne qui a ouvert ce dossier. Ce dépôt contient une app de voyage (PWA) et un
itinéraire réel de 25 jours au Japon. La personne ne code pas forcément : c'est toi qui installes, lances et remplis
l'app, en lui parlant simplement. Réponds dans sa langue ; l'interface et les données sont en français.

## Premier contact : installer

Si `.env` n'existe pas à la racine, l'app n'est pas encore installée. Pose **une seule question** :

> Tu veux le carnet **sur cet ordinateur** (prêt en 10 secondes) ou **sur ton téléphone** (il faut un serveur) ?

| Réponse | Fais |
|---|---|
| Sur cet ordinateur | Lance `./start.sh --no-open` en arrière-plan, lis le lien `http://127.0.0.1:8787/?token=…` qu'il affiche, donne-le (ou ouvre-le avec `open`). Vérifie avec `python3 hermes-skill/japon-trip/scripts/trip.py summary`. |
| Sur le téléphone | Demande l'adresse SSH d'un serveur Debian/Ubuntu (`compte@serveur`) et les prénoms des voyageurs. Montre d'abord `deploy/deploy.sh compte@serveur --travelers alice,bob --dry-run`, puis lance sans `--dry-run` **après son accord**. Donne à chacun son lien et la marche à suivre : iPhone, Safari → Partager → « Sur l'écran d'accueil » ; Android, Chrome → ⋮ → « Installer l'application ». |
| Pas de serveur mais veut le téléphone | Explique qu'il faut un petit serveur (n'importe quel VPS Debian). En attendant, installe en local : les données passeront sur le serveur plus tard en copiant `data/trip.json`. |

`deploy/deploy.sh` écrit un `.env` ici (adresse du serveur + ton jeton) : ensuite `trip.py` parle au serveur, plus au local.
Si la personne utilise Hermes sur ce serveur, le script y installe aussi le skill ; sinon ajoute `--no-hermes`.

## Ensuite : en faire son voyage

À la première ouverture, l'app pose elle-même trois questions (dates, réservations, envies) tant que `trip.onboarded`
n'est pas `true`. Deux cas :

- **La personne l'a fait dans l'app** : lis `trip` (`start`, `end`, `home`, `interests`, `pace`) et les tâches
  `inbox: true` (confirmations déposées, à transformer en réservations), puis continue à partir de là.
- **Elle préfère te parler** : pose ces questions toi-même, une à la fois, puis termine par
  `python3 $T patch trip '{"onboarded":true,"interests":["food","temple"],"pace":"slow"}'` pour que l'app ne les repose pas.

L'itinéraire fourni est celui d'un autre voyageur (novembre 2026). Adapte-le dans cet ordre :

1. **Dates et voyageurs** : `python3 $T setup '{"start":"AAAA-MM-JJ","end":"AAAA-MM-JJ","unconfirm":true}'` décale journées,
   logements et idées placées, et repasse les logements fournis en « à réserver ». Mets les prénoms dans `trip.travelers`.
2. **Vols** : crée les réservations `type: "flight"` avec `legs` (le plan anti-jet lag en dépend) et `trip.home` / `trip.homeTz`.
3. **Étapes** : garde, retire ou raccourcis des villes ; les logements fournis n'ont que nom, adresse et dates, à remplacer par les siens.
4. **Envies** : les 142 idées du Carnet (`ideas`) sont une réserve d'adresses ; pars de `trip.interests` et `trip.pace`
   pour proposer celles qui lui correspondent et les placer dans des journées.

Au fil du voyage : réservations confirmées (avec le PDF via `trip.py upload`), tâches de préparation, dépenses, notes.

## Lire et modifier les données

Lis `hermes-skill/japon-trip/SKILL.md` avant la première modification (modèle de données, commandes, règles) ;
schéma complet dans `hermes-skill/japon-trip/reference/schema.md`.

```bash
T=hermes-skill/japon-trip/scripts/trip.py
python3 $T summary                                   # vue d'ensemble
python3 $T get days/2026-11-12                       # une journée
python3 $T patch days/2026-11-12 '{"summary":"…"}'   # fusion de champs
python3 $T add bookings '{"type":"hotel","status":"confirmed","name":"…","city":"Kyoto","checkin":"…","checkout":"…"}'
```

Règles :

- **Ne jamais inventer** une réservation, un prix, une référence ou un horaire : sans confirmation, crée une tâche (`col: "check"`) ou une note.
- Passe par `trip.py` tant qu'un serveur tourne (l'app se met à jour en direct, une sauvegarde est faite à chaque écriture).
  N'édite `data/trip.json` à la main que si aucun serveur ne tourne.
- Un lieu connu → renseigne `geo: {lat, lng}` pour qu'il apparaisse sur la carte.
- Signe tes notes de ton nom (`author`). Une modification massive (décaler tout le voyage, supprimer une étape) : annonce-la avant.
- Erreur de manipulation : `python3 $T backups` puis `restore <nom>`.

## Le dépôt

```
start.sh                  lance l'app sur cet ordinateur
server.py                 serveur HTTP : PWA + API REST + temps réel (SSE), Python stdlib, zéro dépendance
app/                      la PWA (vanilla JS, un seul app.js, pas de build)
data/trip.json            LA source de vérité ; data/files/ = confirmations (jamais dans git)
hermes-skill/japon-trip/  skill de l'assistant (aussi exposé dans .claude/skills/)
deploy/                   deploy.sh (serveur + HTTPS + Hermes), systemd, exemples Caddy et nginx
```

## Si on te demande de changer l'app

- Stdlib Python, vanilla JS, pas de framework. Modifications chirurgicales.
- Après un changement dans `app/` : incrémente `?v=N` dans `app/index.html` et `VERSION` dans `app/sw.js`, sinon les téléphones gardent l'ancienne version.
- Vérifie : `python3 -m py_compile server.py`, `curl -s http://127.0.0.1:8787/api/health`, puis chaque onglet dans un navigateur, console sans erreur.
- Ne commite jamais `.env`. Si le dépôt de la personne est public, pas non plus son `data/trip.json` rempli de réservations.
