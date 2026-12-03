#!/usr/bin/env python3
"""CLI minimal pour l'API du carnet de voyage Japon Trip Planner (stdlib uniquement).

Usage :
  trip.py summary
  trip.py state
  trip.py get <coll|coll/id|trip|budget>
  trip.py add <coll> '<json>'
  trip.py patch <coll/id|trip|budget> '<json>'
  trip.py put <coll/id|trip|budget|coll> '<json>'
  trip.py delete <coll/id>
  trip.py notify "Titre" "Corps du message" [/#tasks]     notification push sur les téléphones
  trip.py setup '{"start":"2027-04-02","end":"2027-04-20","unconfirm":true}'   déplace tout l'itinéraire sur ces dates
  trip.py upload <fichier local>                          dépose dans data/files (→ booking.file, day.photos)
  trip.py backups | restore <nom>
Collections : days, bookings (hotel|flight|train), tasks, notes, expenses, guides, ideas (liens Reels/TikTok), sleep (nuits Garmin, voir garmin_sleep.py)
Env ou fichier .env à la racine du dépôt : TRIP_URL (défaut http://127.0.0.1:8787), TRIP_TOKEN
"""
import json, os, sys, urllib.request, urllib.error, urllib.parse

def _conf(key):
    """Environment first, then the .env of the repo this script lives in, then Hermes' and the server's."""
    v = os.environ.get(key, "")
    if v:
        return v
    here = os.path.dirname(os.path.realpath(__file__))
    for f in (os.path.join(here, "..", "..", "..", ".env"), os.path.expanduser("~/.hermes/.env"), "/opt/japon-trip/.env"):
        try:
            for line in open(f):
                if line.startswith(key + "="):
                    return line.split("=", 1)[1].strip().strip('"')
        except OSError:
            pass
    return ""


BASE = (_conf("TRIP_URL") or "http://127.0.0.1:8787").rstrip("/")
if not BASE.endswith("/api"):
    BASE += "/api"
TOKEN = _conf("TRIP_TOKEN")


def call(method, path, body=None):
    data = json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None
    req = urllib.request.Request(BASE + "/" + path.strip("/"), data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if TOKEN:
        req.add_header("Authorization", "Bearer " + TOKEN)
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            return json.loads(r.read().decode("utf-8") or "null")
    except urllib.error.HTTPError as e:
        msg = e.read().decode("utf-8", "replace")
        sys.exit("HTTP %s: %s" % (e.code, msg[:500]))


def upload(path):
    name = os.path.basename(path)
    data = open(path, "rb").read()
    req = urllib.request.Request(BASE + "/upload/" + urllib.parse.quote(name), data=data, method="PUT")
    req.add_header("Content-Type", "application/octet-stream")
    if TOKEN:
        req.add_header("Authorization", "Bearer " + TOKEN)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def out(x):
    print(json.dumps(x, ensure_ascii=False, indent=1))


def summary():
    s = call("GET", "state")
    t = s.get("trip", {})
    print("%s · %s → %s · version %s (maj %s)" % (t.get("title"), t.get("start"), t.get("end"), s.get("version"), s.get("updatedAt")))
    if t.get("alert"):
        print("ALERTE : " + t["alert"])
    print("\nJOURS")
    for d in s.get("days", []):
        lodge = next((b for b in s.get("bookings", []) if b.get("id") == (d.get("lodging") or {}).get("bookingId")), None)
        print(" %s  %-18s %-40s  %s" % (d.get("date"), d.get("city", "")[:18], d.get("title", "")[:40],
              ("logement: " + lodge["name"][:28] + (" ✓" if lodge.get("status") == "confirmed" else " ✗ à réserver")) if lodge else ""))
    print("\nRÉSERVATIONS")
    for b in s.get("bookings", []):
        print(" [%s] %-8s %s → %s  %-38s %s" % ("✓" if b.get("status") == "confirmed" else " ", b.get("type"), b.get("checkin"), b.get("checkout") or "", b.get("name", "")[:38], ("%s €" % b["price"]) if b.get("price") is not None else ""))
    print("\nÉCHÉANCES D'ANNULATION")
    for b in s.get("bookings", []):
        if b.get("cancelBy"):
            print(" %s  %s" % (b["cancelBy"], b.get("name", "")))
    print("\nDÉPENSES : %d saisies" % len(s.get("expenses", [])))
    ideas = [i for i in s.get("ideas", []) if i.get("status") != "done"]
    print("\nIDÉES À FAIRE : %d (%d à placer)" % (len(ideas), len([i for i in ideas if not i.get("city")])))
    print("\nTÂCHES OUVERTES")
    for x in s.get("tasks", []):
        if x.get("col") != "done":
            print(" [%s] (%s) %s — %s" % (x.get("col"), x.get("priority"), x.get("title"), x.get("deadline", "")))
    print("\nNOTES (5 dernières)")
    for n in s.get("notes", [])[-5:]:
        print(" %s · %s : %s" % (n.get("createdAt", "")[:16], n.get("author"), n.get("text")))


def main(a):
    if not a or a[0] in ("-h", "--help"):
        print(__doc__); return
    cmd = a[0]
    if cmd == "summary":
        return summary()
    if cmd == "state":
        return out(call("GET", "state"))
    if cmd == "get":
        return out(call("GET", a[1]))
    if cmd == "delete":
        return out(call("DELETE", a[1]))
    if cmd == "notify":
        return out(call("POST", "push/send", {"title": a[1], "body": a[2] if len(a) > 2 else "", "url": a[3] if len(a) > 3 else "/"}))
    if cmd == "setup":
        return out(call("POST", "setup", json.loads(a[1]) if len(a) > 1 else json.load(sys.stdin)))
    if cmd == "upload":
        return out(upload(a[1]))
    if cmd == "backups":
        return out(call("GET", "backups"))
    if cmd == "restore":
        return out(call("POST", "backups/" + a[1] + "/restore"))
    if cmd in ("add", "patch", "put"):
        body = json.loads(a[2]) if len(a) > 2 else json.load(sys.stdin)
        method = {"add": "POST", "patch": "PATCH", "put": "PUT"}[cmd]
        return out(call(method, a[1], body))
    sys.exit("commande inconnue : " + cmd)


if __name__ == "__main__":
    main(sys.argv[1:])
