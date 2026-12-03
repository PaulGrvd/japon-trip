# Japon Trip Planner — carnet de voyage à compléter avec ton agent

Une app de voyage installable sur le téléphone, livrée avec **un vrai itinéraire de 25 jours au Japon**
(Tokyo, Hakone, Takayama, Kyoto, Amanohashidate, Osaka, avec Kobe, Hiroshima, Himeji et Kamakura en excursion) :
les journées telles qu'elles ont été faites, 199 activités, 142 idées (Reels, adresses), les logements et la carte. 

Tu ouvres ce dossier avec ton agent (Claude Code, [Hermes](https://github.com/NousResearch/hermes-agent) ou un autre),
il installe l'app sur ton ordinateur ou sur ton téléphone, et tu en fais ton voyage en lui parlant :
« ajoute un restaurant de ramen à Kyoto le 12 », « décale Osaka d'un jour ».

- **Aujourd'hui** : programme du jour, logement du soir, dépenses.
- **Itinéraire** : étapes et journées, activités à cocher.
- **Résas** : logements, trains, activités, avec leurs confirmations.
- **Carte** : tous les lieux, une couleur par jour, export GPX pour la montre.
- **Carnet** : idées (Reels, TikTok), budget, notes.
- **Décalage horaire** : plan lumière, sommeil et mélatonine calculé d'après tes vols.
- Hors ligne, notifications push, liens de partage pour les amis et la famille.

Aucune réservation, aucun billet, aucune donnée personnelle dans ce dépôt : les logements n'ont que leur nom,
leur adresse et leurs dates. À toi d'y mettre tes vols et tes réservations une fois l'app installée.

---

## Le plus simple : laisse ton agent l'installer

Ce dépôt est fait pour être confié à un agent (Claude Code, Codex, Cursor, Hermes…). Il contient ses instructions
(`AGENTS.md`, `CLAUDE.md`) et son outil pour lire et modifier le voyage.

```bash
git clone https://github.com/PaulGrvd/japon-trip.git
cd japon-trip
claude          # ou ton agent habituel, lancé dans ce dossier
```

Puis écris-lui :

> Installe-moi ce carnet de voyage.

Il te demande une seule chose, **sur ton ordinateur ou sur ton téléphone**, puis il s'occupe du reste.

À la première ouverture, le carnet te pose trois questions : **tes dates** (tout l'itinéraire se déplace dessus),
**tes réservations** (vols, logements, ou une confirmation à déposer pour que ton agent la saisisse) et **tes envies**
(elles font remonter les bonnes adresses parmi les 142 idées). Tu peux y revenir dans Réglages.

Ensuite tu construis ton voyage en lui parlant :

| Tu dis | Il fait |
|---|---|
| « Je pars du 2 au 20 avril avec Léa, adapte l'itinéraire » | décale les journées et les logements, met vos prénoms |
| « Mon vol : Paris 13:30 → Tokyo 09:25 le 3, AF276 » | crée la réservation, le plan anti-jet lag se calcule |
| « J'ai réservé ce ryokan à Hakone, voici le PDF » | complète le logement, range la confirmation |
| « Trouve-moi un bon okonomiyaki à Osaka pour le 17 » | ajoute l'activité avec sa position sur la carte |
| « Qu'est-ce qu'il y a dans les idées pour Kyoto ? » | fouille les 142 idées et place celles que tu choisis |
| *(tu lui envoies un Reel ou un TikTok)* | le range dans Carnet › Idées, à la bonne ville |

L'app se met à jour en direct pendant qu'il travaille.

---

## L'installer toi-même

Deux façons de s'en servir. Tu peux commencer par la première et passer à la seconde plus tard : il suffit de copier
`data/trip.json` sur le serveur.

### A. Sur ton ordinateur (10 secondes, rien à installer)

Pour préparer le voyage sur grand écran. Il faut Python 3.9 ou plus (déjà là sur macOS et Linux).

```bash
git clone https://github.com/PaulGrvd/japon-trip.git
cd japon-trip
./start.sh
```

Le navigateur s'ouvre sur le carnet. `Ctrl+C` pour arrêter ; tes données restent dans `data/trip.json`.
Sous Windows : `set TRIP_TOKEN=test` puis `python server.py`, et ouvre `http://127.0.0.1:8787/?token=test`.

### B. Sur ton téléphone (10 minutes, il faut un serveur)

Pour l'avoir dans la poche pendant le voyage, hors ligne compris, à plusieurs. Il faut un serveur Debian ou Ubuntu
joignable en SSH (n'importe quel petit VPS ; celui où tourne Hermes, c'est l'idéal).

**1. Lance l'installation** depuis ton ordinateur, avec vos prénoms :

```bash
deploy/deploy.sh root@mon-serveur --travelers alice,bob
```

La commande fait tout : Python, HTTPS (Caddy), service au démarrage, jetons d'accès, lien avec Hermes s'il est là.
Elle se termine par un lien par voyageur :

```
▶ 6/6 Liens
   alice : https://203-0-113-10.sslip.io/?token=…
   bob   : https://203-0-113-10.sslip.io/?token=…
```

Tu as un nom de domaine ? Ajoute `--domain japon.exemple.fr`. Tu veux voir ce qui sera exécuté avant ? `--dry-run`.
Pas de Hermes ? `--no-hermes`.

**2. Installe l'app** en ouvrant **ton** lien sur le téléphone :

- **iPhone** : Safari → Partager → « Sur l'écran d'accueil ».
- **Android** : Chrome → ⋮ → « Installer l'application ».

Chaque voyageur a son lien : ses notes et ses dépenses sont signées de son prénom.

La commande écrit aussi un `.env` dans ce dossier : l'agent que tu lances ici modifie alors le carnet du serveur.

---

## Avec Hermes

Si Hermes tourne sur le serveur, `deploy.sh` copie le skill dans `~/.hermes/skills/japon-trip/` et pose `TRIP_TOKEN`
dans `~/.hermes/.env` (le compte SSH doit être celui sous lequel tourne Hermes). Il reste deux choses :

1. **Redémarre Hermes** pour qu'il charge le skill et le jeton.
2. **Teste** : « Résume mon voyage au Japon ». Il doit répondre avec les étapes et les logements.

Hermes peut alors tout faire depuis ta messagerie, y compris te prévenir : « Préviens-nous 40 min avant le train de
demain » envoie une notification sur les téléphones. Installé après coup ? Relance `deploy/deploy.sh` : la commande
ne touche ni à tes données ni à tes jetons.

Vérifier à la main, sur le serveur : `python3 ~/.hermes/skills/japon-trip/scripts/trip.py summary`.

---

## Modifier sans agent

1. **Dans l'app** : menu ••• de chaque journée et de chaque réservation.
2. **En ligne de commande** : `python3 hermes-skill/japon-trip/scripts/trip.py summary` (voir `hermes-skill/japon-trip/SKILL.md`).
3. **Dans le fichier** : `data/trip.json`, rechargé par le serveur en une seconde.

## Dépannage

| Symptôme | Quoi faire |
|---|---|
| `Connexion SSH impossible` | installe ta clé : `ssh-copy-id root@mon-serveur` |
| `HTTPS pas encore joignable` | ouvre les ports 80 et 443 dans le pare-feu de l'hébergeur, puis relance |
| Le serveur ne répond pas | `journalctl -u japon-trip@root -n 50` sur le serveur |
| nginx déjà en place | Caddy n'est pas installé : ajoute `deploy/nginx.conf` à ton site HTTPS |
| Hermes ne connaît pas le voyage | redémarre-le ; vérifie `grep TRIP_TOKEN ~/.hermes/.env` |
| L'app ne se met pas à jour | ferme-la complètement et rouvre-la (cache du service worker) |
| Lien perdu | `cat /opt/japon-trip/.env` sur le serveur : `https://<hôte>/?token=<jeton>` |

## Ce qu'il y a dans le dépôt

```
AGENTS.md, CLAUDE.md      instructions pour ton agent
start.sh                  lance l'app sur ton ordinateur
server.py                 serveur HTTP : PWA + API REST + temps réel (SSE), Python sans dépendance
app/                      la PWA (HTML, JS, CSS, service worker, Leaflet auto-hébergé)
data/trip.json            l'itinéraire : unique source de vérité
data/files/               tes confirmations (PDF, photos), jamais dans git
hermes-skill/japon-trip/  le skill de l'agent (SKILL.md, scripts/trip.py, reference/schema.md), aussi dans .claude/skills/
deploy/                   deploy.sh, service systemd, exemples Caddy et nginx
```

API : toutes les routes sous `/api`, `Authorization: Bearer <jeton>`. Détail dans
`hermes-skill/japon-trip/reference/schema.md`.

## Sécurité

- Les jetons et les clés de partage vivent dans `/opt/japon-trip/.env` sur le serveur, jamais dans git.
  Un lien contient un jeton : ne le publie pas.
- Le serveur n'écoute que sur `127.0.0.1` ; c'est Caddy qui l'expose en HTTPS.
- Les liens `/partage` et `/famille` n'ouvrent qu'une page en lecture, sans prix ni référence. Changer la clé
  dans `.env` puis redémarrer le service révoque les liens.
- Ne commite pas ton `data/trip.json` une fois rempli de tes réservations si ton dépôt est public.

## Licence

MIT.
