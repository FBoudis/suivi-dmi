"""Lancement du moteur R et suivi. Un seul lancement à la fois."""
import copy
import json
import os
import re
import subprocess
import sys
import threading
import time
import unicodedata
from datetime import datetime

import chemins
import stock

_verrou = threading.Lock()
_courant = {"proc": None, "job": None}


class Refus(Exception):
    pass


def _slug(x):
    x = unicodedata.normalize("NFD", x).encode("ascii", "ignore").decode()
    return re.sub(r"[^A-Za-z0-9]+", "_", x).strip("_")[:40] or "audit"


def preparer(config, job):
    """Configuration du moteur : ce que l'utilisateur a réglé, plus la partie technique du serveur.
    technique (scripts R chargés, connexions) et fichier_iep (lecture d'un fichier du serveur) ne viennent jamais du navigateur."""
    c = copy.deepcopy(config)
    c["technique"] = chemins.technique()
    c["job_id"] = job
    c.setdefault("entree", {}).pop("fichier_iep", None)
    return c


def lancer(audit):
    with _verrou:
        if _courant["proc"] and _courant["proc"].poll() is None:
            raise Refus("Une extraction est déjà en cours. Attendez sa fin ou arrêtez-la.")
        r = chemins.rscript()
        if not r:
            raise Refus("R est introuvable sur ce poste. Ajoutez une ligne RSCRIPT=chemin/vers/Rscript.exe dans le fichier .Renviron, à la racine du projet, puis relancez.")
        nom = (audit["config"].get("dispositif") or {}).get("nom") or audit["nom"]
        job = f"{datetime.now():%Y%m%d_%H%M%S}_{_slug(nom)}"
        dossier = chemins.sorties() / job
        dossier.mkdir()
        fic = dossier / "job.json"
        fic.write_text(json.dumps(preparer(audit["config"], job), ensure_ascii=False, indent=2), encoding="utf-8")
        script = "moteur/tests/lancer_fictif.r" if chemins.mode_fictif() else "moteur/run_extraction.r"
        with open(dossier / "console.txt", "wb") as sortie:
            _courant["proc"] = subprocess.Popen(
                [r, script, "--config", str(fic)], cwd=chemins.RACINE, stdout=sortie, stderr=subprocess.STDOUT,
                stdin=subprocess.DEVNULL, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        _courant["job"] = job
        stock.modifier_audit(audit["id"], {"encours": job})
        return job


def arreter(audit):
    with _verrou:
        p = _courant["proc"]
        if not audit["encours"] or _courant["job"] != audit["encours"] or not p or p.poll() is not None:
            raise Refus("Aucune extraction en cours pour cet audit.")
        if sys.platform == "win32":   # Rscript.exe lance un second processus : arrêter les deux
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        else:
            p.terminate()
        p.wait(timeout=20)
        stock.modifier_audit(audit["id"], {"encours": None})


def _fin(chemin, n):
    try:
        return chemin.read_text(encoding="utf-8", errors="replace").splitlines()[-n:]
    except OSError:
        return []


def etat(audit):
    """État du lancement en cours. Terminé avec des poses : il devient le lancement affiché de l'audit."""
    job = audit["encours"]
    if not job:
        return {"statut": "aucun"}
    dossier = chemins.sorties() / job
    s = chemins.lire_json(dossier / "status.json", {}) or {}
    proc = _courant["proc"] if _courant["job"] == job else None
    vivant = proc is not None and proc.poll() is None
    statut = s.get("statut", "en_cours")
    message = s.get("message")
    if statut == "termine" and not vivant:
        if (dossier / "poses.parquet").exists():
            stock.modifier_audit(audit["id"], {"run": job, "encours": None})
        else:
            statut, message = "vide", "Aucune pose trouvée avec ce paramétrage."
    elif statut == "termine":
        statut = "en_cours"
    elif statut == "en_cours" and not vivant:
        journal = dossier / "log.txt"
        vu = max((f.stat().st_mtime for f in (journal, dossier / "console.txt") if f.exists()), default=0)
        if proc is not None or time.time() - vu > 900:
            statut = "erreur"
            message = "Le moteur s'est arrêté : " + (" ".join(_fin(dossier / "console.txt", 4)) or "sans message")
    return {"statut": statut, "etape": s.get("etape") or "Démarrage", "progression": s.get("progression") or 0,
            "message": message, "journal": _fin(dossier / "log.txt", 14), "job": job}
