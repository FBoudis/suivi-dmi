"""Travail de l'équipe : audits, réponses, preuves, commentaires. Base SQLite à côté des lancements, hors dépôt.
Les sorties du moteur ne sont jamais modifiées."""
import json
import sqlite3
import threading
import uuid
from datetime import datetime

import chemins

_verrou = threading.RLock()
SCHEMA = """
create table if not exists utilisateurs(id text primary key, nom text not null, role text not null default '');
create table if not exists audits(id text primary key, nom text not null, config text not null, reglages text not null,
  run text, encours text, cree_le text not null, archive integer not null default 0);
create table if not exists reponses(audit text, pose text, champ text, valeur text, ok text, preuves text not null default '[]',
  maj text not null, primary key(audit, pose, champ));
create table if not exists dossiers(audit text, pose text, com text not null default '', disc integer not null default 0,
  lu text, maj text not null, primary key(audit, pose));
create table if not exists journal(id integer primary key autoincrement, audit text, pose text, champ text, auteur text,
  le text, contenu text);
create index if not exists journal_audit on journal(audit);
"""


def _maintenant():
    return datetime.now().isoformat(sep=" ", timespec="seconds")


def _con():
    c = sqlite3.connect(chemins.sorties() / "_audits.sqlite", timeout=15)
    c.row_factory = sqlite3.Row
    return c


def _executer(f):
    with _verrou:
        c = _con()
        try:
            with c:
                return f(c)
        finally:
            c.close()


def initialiser():
    _executer(lambda c: c.executescript(SCHEMA))


# --- utilisateurs
def utilisateurs():
    return _executer(lambda c: [dict(r) for r in c.execute("select * from utilisateurs order by nom")])


def ajouter_utilisateur(nom, role):
    mots = [m for m in nom.replace("-", " ").split() if m]
    base = (mots[0][0] + (mots[-1][0] if len(mots) > 1 else mots[0][1:2])).upper()
    def f(c):
        pris = {r[0] for r in c.execute("select id from utilisateurs")}
        i, n = base, 2
        while i in pris:
            i, n = f"{base}{n}", n + 1
        c.execute("insert into utilisateurs values(?,?,?)", (i, nom, role))
        return {"id": i, "nom": nom, "role": role}
    return _executer(f)


# --- audits
def _audit(r):
    d = dict(r)
    d["config"], d["reglages"] = json.loads(d["config"]), json.loads(d["reglages"])
    return d


def audits():
    def f(c):
        out = [_audit(r) for r in c.execute("select * from audits where archive=0 order by cree_le")]
        for a in out:
            a["relus"] = c.execute("select count(*) from dossiers where audit=? and lu is not null", (a["id"],)).fetchone()[0]
            a["equipe"] = [r[0] for r in c.execute("select distinct auteur from journal where audit=? and auteur is not null", (a["id"],))]
        return out
    return _executer(f)


def audit(ident):
    r = _executer(lambda c: c.execute("select * from audits where id=?", (ident,)).fetchone())
    return _audit(r) if r else None


def creer_audit(nom, config, reglages, auteur):
    i = uuid.uuid4().hex[:12]
    def f(c):
        c.execute("insert into audits(id,nom,config,reglages,cree_le) values(?,?,?,?,?)",
                  (i, nom, json.dumps(config, ensure_ascii=False), json.dumps(reglages, ensure_ascii=False), _maintenant()))
        _noter(c, i, None, "audit", auteur, "Création")
    _executer(f)
    return audit(i)


def modifier_audit(ident, champs):
    permis = {"nom", "config", "reglages", "run", "encours", "archive"}
    vals = {k: json.dumps(v, ensure_ascii=False) if k in ("config", "reglages") else v for k, v in champs.items() if k in permis}
    if vals:
        _executer(lambda c: c.execute(f"update audits set {','.join(k + '=?' for k in vals)} where id=?", (*vals.values(), ident)))
    return audit(ident)


# --- réponses
def _noter(c, audit_id, pose, champ, auteur, contenu):
    c.execute("insert into journal(audit,pose,champ,auteur,le,contenu) values(?,?,?,?,?,?)",
              (audit_id, pose, champ, auteur, _maintenant(), contenu))


def version(audit_id):
    return _executer(lambda c: c.execute("select coalesce(max(id),0) from journal where audit=?", (audit_id,)).fetchone()[0])


def reponses(audit_id):
    def f(c):
        out = {}
        def pose(p):
            return out.setdefault(p, {"f": {}, "com": "", "disc": False, "lu": None})
        for r in c.execute("select * from dossiers where audit=?", (audit_id,)):
            pose(r["pose"]).update(com=r["com"], disc=bool(r["disc"]), lu=r["lu"])
        for r in c.execute("select * from reponses where audit=?", (audit_id,)):
            e = {"ev": json.loads(r["preuves"])}
            if r["valeur"] is not None:
                e["v"] = r["valeur"]
            if r["ok"]:
                e["ok"] = r["ok"]
            pose(r["pose"])["f"][r["champ"]] = e
        return out
    return _executer(f)


def enregistrer_reponse(audit_id, pose, champ, valeur, ok, preuves, auteur):
    p = json.dumps(preuves, ensure_ascii=False)
    def f(c):
        if valeur is None and not ok and not preuves:
            c.execute("delete from reponses where audit=? and pose=? and champ=?", (audit_id, pose, champ))
        else:
            c.execute("insert or replace into reponses values(?,?,?,?,?,?,?)", (audit_id, pose, champ, valeur, ok, p, _maintenant()))
        _noter(c, audit_id, pose, champ, auteur, json.dumps({"valeur": valeur, "verifie_par": ok, "preuves": [e["txt"] for e in preuves]}, ensure_ascii=False))
    _executer(f)


def enregistrer_dossier(audit_id, pose, com, disc, lu, auteur):
    def f(c):
        c.execute("insert or replace into dossiers values(?,?,?,?,?,?)", (audit_id, pose, com, int(disc), lu, _maintenant()))
        _noter(c, audit_id, pose, "dossier", auteur, json.dumps({"commentaire": com, "a_discuter": disc, "relu_par": lu}, ensure_ascii=False))
    _executer(f)


def historique(audit_id):
    return _executer(lambda c: [tuple(r) for r in c.execute(
        "select le, auteur, pose, champ, contenu from journal where audit=? order by id", (audit_id,))])
