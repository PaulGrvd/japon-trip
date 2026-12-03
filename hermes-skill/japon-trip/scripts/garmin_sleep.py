#!/usr/bin/env python3
"""Sommeil Garmin → collection `sleep` du carnet (écran Décalage horaire de l'app).

Usage :
  garmin_sleep.py                 les 3 dernières nuits (idempotent : PUT sleep/<date>)
  garmin_sleep.py --days 21       rattrapage (ex. avant le départ, pour l'horaire habituel)
  garmin_sleep.py --date 2026-11-05
  garmin_sleep.py --dry-run       affiche sans écrire

Env (dans ~/.hermes/.env ou /opt/japon-trip/.env) : GARMIN_EMAIL, GARMIN_PASSWORD,
  GARMIN_TOKENS (dossier des jetons, défaut ~/.garminconnect), TRIP_TOKEN, TRIP_URL.
Première connexion : lancer à la main (ssh -t), le mot de passe puis un éventuel code MFA sont
demandés au clavier ; les jetons sont ensuite réutilisés (le mot de passe ne sert plus).
Dépendance : /opt/japon-trip/venv/bin/pip install garminconnect curl_cffi   (Python ≥ 3.12)

Enregistrement écrit : {id: date du réveil (YYYY-MM-DD), date, start, end (ISO UTC), minutes,
  score, deep, light, rem, awake (minutes), source: "garmin", updatedAt}
"""
import datetime as dt
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from trip import call  # noqa: E402  (jeton + URL de l'API, même logique que trip.py)


def env(name, default=""):
    v = os.environ.get(name, "")
    if v:
        return v
    for f in (os.path.expanduser("~/.hermes/.env"), "/opt/japon-trip/.env"):
        try:
            for line in open(f):
                if line.startswith(name + "="):
                    return line.split("=", 1)[1].strip().strip('"').strip("'")
        except OSError:
            pass
    return default


def client():
    try:
        from garminconnect import Garmin
    except ImportError:
        sys.exit("garminconnect manquant : /opt/japon-trip/venv/bin/pip install garminconnect curl_cffi")
    tokens = os.path.expanduser(env("GARMIN_TOKENS", "~/.garminconnect"))
    try:
        g = Garmin()
        g.login(tokens)
        return g
    except Exception:
        pass
    email, pwd = env("GARMIN_EMAIL"), env("GARMIN_PASSWORD")
    if email and not pwd and sys.stdin.isatty():  # première connexion à la main : mot de passe demandé, jamais stocké
        import getpass
        pwd = getpass.getpass("Mot de passe Garmin (%s) : " % email)
    if not email or not pwd:
        sys.exit("GARMIN_EMAIL / GARMIN_PASSWORD manquants (et pas de jetons dans %s)" % tokens)
    g = Garmin(email, pwd, prompt_mfa=lambda: input("Code MFA Garmin : "))
    g.login(tokens)
    return g


def iso(ms):
    return dt.datetime.fromtimestamp(ms / 1000, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def record(date, raw):
    """Normalise la réponse de get_sleep_data (dailySleepDTO) ; None si pas de nuit mesurée."""
    d = raw.get("dailySleepDTO") if isinstance(raw, dict) and "dailySleepDTO" in raw else raw
    if not isinstance(d, dict):
        return None
    start, end = d.get("sleepStartTimestampGMT"), d.get("sleepEndTimestampGMT")
    if not start or not end or end <= start:
        return None
    mins = lambda k: int(d.get(k) or 0) // 60
    score = ((d.get("sleepScores") or {}).get("overall") or {}).get("value")
    rec = {"id": date, "date": d.get("calendarDate") or date, "start": iso(start), "end": iso(end),
           "minutes": mins("sleepTimeSeconds") or int((end - start) / 60000),
           "deep": mins("deepSleepSeconds"), "light": mins("lightSleepSeconds"), "rem": mins("remSleepSeconds"), "awake": mins("awakeSleepSeconds"),
           "source": "garmin", "updatedAt": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
    if isinstance(score, (int, float)):
        rec["score"] = int(score)
    return rec


def main(argv):
    days, dates, dry = 3, [], False
    it = iter(argv)
    for a in it:
        if a == "--days":
            days = int(next(it))
        elif a == "--date":
            dates.append(next(it))
        elif a == "--dry-run":
            dry = True
        elif a in ("-h", "--help"):
            print(__doc__); return
    if not dates:
        today = dt.date.today()
        dates = [(today - dt.timedelta(days=i)).isoformat() for i in range(days)]
    g = client()
    n = 0
    for date in sorted(dates):
        try:
            raw = g.get_sleep_data(date)
        except Exception as e:  # nuit absente, montre pas synchronisée, API en panne
            print("%s  erreur Garmin : %s" % (date, e), file=sys.stderr)
            continue
        rec = record(date, raw)
        if not rec:
            print("%s  pas de nuit mesurée" % date)
            continue
        print("%s  %s → %s  %dh%02d%s" % (date, rec["start"], rec["end"], rec["minutes"] // 60, rec["minutes"] % 60, ("  score %s" % rec["score"]) if "score" in rec else ""))
        if dry:
            print(json.dumps(rec, ensure_ascii=False))
        else:
            call("PUT", "sleep/" + date, rec)
            n += 1
    print("%d nuit(s) écrite(s)" % n)


if __name__ == "__main__":
    main(sys.argv[1:])
