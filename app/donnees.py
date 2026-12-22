"""Lecture des sorties du moteur : poses, alertes, documents, recherche."""
import datetime as dt
import math
import re
import sqlite3
import threading
import unicodedata
from functools import lru_cache

import pyarrow.parquet as pq

import chemins

CRO = "Comptes rendus opératoires"
_verrou = threading.Lock()

# Valeurs du moteur (sans accents) -> affichage
AFFICHAGE = {
    "Facture = pose": "Facturé = posé", "Facture > pose": "Facturé > posé", "Facture < pose": "Facturé < posé",
    "Facture, non trace au bloc": "Facturé, non tracé au bloc", "Pose au bloc, non facture": "Posé au bloc, non facturé",
    "CRO seul": "Compte rendu seul", "A verifier": "À vérifier", "Sans CRO citant le dispositif": "Sans compte rendu citant le dispositif",
    "Non categorise": "Non catégorisé", "Changement de boitier": "Changement de boîtier",
}


LIBELLES = {"Aucune intervention bloc rattachee": "Intervention CORA", "Ecart date de pose / intervention": "Date de l'intervention"}


def norme(s):
    """Minuscules sans accents, même longueur que le texte (NFC), pour garder les positions."""
    speciaux = {ord(c): unicodedata.normalize("NFD", c)[0].lower()[0] for c in set(s) if ord(c) > 127 or c.isupper()}
    return s.translate(speciaux)


def job_valide(job):
    return bool(job) and re.fullmatch(r"[\w.\- ]+", job) is not None and not job.startswith((".", "_")) \
        and (chemins.sorties() / job / "poses.parquet").is_file()


def lancements():
    out = []
    for d in chemins.sorties().iterdir():
        if d.is_dir() and job_valide(d.name):
            m = chemins.lire_json(d / "meta.json", {}) or {}
            out.append({"job": d.name, "dispositif": m.get("dispositif"), "periode": m.get("periode"),
                        "genere_le": m.get("genere_le"), "poses": (m.get("tables") or {}).get("poses")})
    return sorted(out, key=lambda x: x["genere_le"] or "", reverse=True)


def table(job, nom, colonnes=None):
    f = chemins.sorties() / job / f"{nom}.parquet"
    if not f.is_file():
        return []
    if colonnes:
        presentes = set(pq.read_schema(f).names)
        colonnes = [c for c in colonnes if c in presentes]
    return pq.read_table(f, columns=colonnes).to_pylist()


def iso(v):
    if isinstance(v, dt.datetime):
        return v.date().isoformat()
    return v.isoformat() if isinstance(v, dt.date) else (str(v)[:10] if v else "")


def texte(v):
    if v is None or (isinstance(v, float) and math.isnan(v)):
        return ""
    if isinstance(v, bool):
        return "Oui" if v else "Non"
    if isinstance(v, (dt.date, dt.datetime)):
        return v.strftime("%d/%m/%Y")
    if isinstance(v, float):
        return str(int(v)) if v == int(v) else str(round(v, 2)).replace(".", ",")
    return str(v).strip()


def valeur(colonne, v):
    t = texte(v)
    if colonne == "SOURCES_POSE":
        return t.replace("BLOC", "Bloc").replace("+", " + ")
    return " ; ".join(AFFICHAGE.get(x, x) for x in t.split(" ; "))


def _alerte(ctl, detail, p):
    """Contrôle du moteur -> (colonne concernée, phrase affichée). Colonne None : constat sans colonne."""
    g = lambda c: texte(p.get(c)) or "absent"
    return {
        "Lot bloc / CRO discordant": ("CONCORDANCE_LOT_BLOC_CRO", f"Bloc : {g('LOT_BLOC')}. Compte rendu : {g('LOT_CRO')}."),
        "Reference bloc / CRO discordante": ("CONCORDANCE_REF_BLOC_CRO", f"Bloc : {g('REFERENCE_BLOC')}. Compte rendu : {g('REFERENCE_CRO')}."),
        "Facturation LPP differente de la pose": ("CONCORDANCE_POSE_FACTURE", f"Posé au bloc : {g('NB_DISPOSITIF_BLOC')}. Facturé : {g('QTE_LPP')}."),
        "Lignes LPP en double": ("QTE_LPP", f"Lignes de facturation en double : {detail}."),
        "Dispositif cite au CRO sans ligne LPP": ("QTE_LPP", "Cité dans le compte rendu, aucune ligne de facturation."),
        "LPP sans CRO mentionnant le dispositif": ("SOURCES_POSE", f"Facturé, mais non cité dans un compte rendu. {detail}."),
        "Lot non retrouve dans le CRO": ("LOT_CRO", texte(p.get("RAISON_CONFIANCE_LOT")) or "Aucun lot lu dans le compte rendu."),
        "Lot a verifier": ("CONFIANCE_LOT", detail),
        "Aucun acte CCAM rattache": ("ACTE_CLASSANT_PRINCIPAL", "Aucun acte rattaché à la pose."),
        "Aucun acte classant": ("ACTE_CLASSANT_PRINCIPAL", f"Actes trouvés, aucun classant : {detail}."),
        "RSS non rattache": ("GHM", "Aucun RSS ne couvre la date de pose."),
        "Aucune intervention bloc rattachee": (None, f"Aucune intervention CORA proche. {detail}."),
        "Ecart date de pose / intervention": (None, f"Écart entre la pose et l'intervention CORA : {detail}."),
    }.get(ctl, (None, f"{ctl} : {detail}"))


@lru_cache(maxsize=4)
def poses(job):
    catalogue = [c["colonne"] for c in chemins.lire_json(chemins.MOTEUR / "catalogue.json", [])]
    brutes = [p for p in table(job, "poses") if p.get("POSE_ID")]
    par_id, out = {}, []
    for p in brutes:
        if p["POSE_ID"] in par_id:
            continue
        x = {"id": p["POSE_ID"], "iep": str(p["IEP"]), "date": iso(p.get("DATE_POSE")),
             "v": {c: valeur(c, p.get(c)) for c in catalogue}, "al": {}, "cts": []}
        par_id[p["POSE_ID"]] = (x, p)
        out.append(x)
    for c in table(job, "controles"):
        if c.get("NIVEAU") != "pose" or c.get("POSE_ID") not in par_id:
            continue
        x, p = par_id[c["POSE_ID"]]
        col, phrase = _alerte(c["CONTROLE"], texte(c.get("DETAIL")).rstrip("."), p)
        x["cts"].append({"ctl": c["CONTROLE"], "col": col, "t": phrase, "l": LIBELLES.get(c["CONTROLE"], c["CONTROLE"])})
    return out


# --- documents : index SQLite dans le dossier du lancement (lecture rapide par séjour, recherche sans accents)
COLS_DOC = ["ID_ENTREPOT", "IEP", "TYPE_DOC", "TITRE", "CODE_UF", "DATE_DOC", "DATESIGNATURE", "CATEGORIE_DOC", "TEXTE_LIGNES", "HTML_ANNOTE"]


def _index(job):
    d = chemins.sorties() / job
    f = d / "_index.sqlite"
    with _verrou:
        if not f.exists():
            tmp = d / "_index.tmp"
            tmp.unlink(missing_ok=True)
            c = sqlite3.connect(tmp)
            c.execute("create table docs(id text primary key, iep text, type text, cat text, date text, uf text, x text, n text, html text)")
            for nom in ("documents", "autres_documents"):
                p = d / f"{nom}.parquet"
                if not p.is_file():
                    continue
                pf = pq.ParquetFile(p)
                presentes = [k for k in COLS_DOC if k in pf.schema_arrow.names]
                for lot in pf.iter_batches(batch_size=200, columns=presentes):
                    lignes = []
                    for r in lot.to_pylist():
                        x = unicodedata.normalize("NFC", r.get("TEXTE_LIGNES") or "")
                        type_doc = r.get("TITRE") or r.get("TYPE_DOC") or "Document"
                        cat = CRO if nom == "documents" else (r.get("CATEGORIE_DOC") or r.get("TYPE_DOC") or "Autres")
                        lignes.append((str(r["ID_ENTREPOT"]), str(r["IEP"]), type_doc, cat, iso(r.get("DATE_DOC") or r.get("DATESIGNATURE")),
                                       texte(r.get("CODE_UF")), x, norme(x), r.get("HTML_ANNOTE")))
                    c.executemany("insert or ignore into docs values(?,?,?,?,?,?,?,?,?)", lignes)
            c.execute("create index i on docs(iep)")
            c.commit()
            c.close()
            tmp.replace(f)
    c = sqlite3.connect(f)
    c.row_factory = sqlite3.Row
    return c


def _lire(job, sql, args=()):
    c = _index(job)
    try:
        return c.execute(sql, args).fetchall()
    finally:
        c.close()


def documents(job, iep):
    return [{"id": r["id"], "t": r["type"], "c": r["cat"], "d": r["date"], "a": r["uf"], "x": r["x"], "h": bool(r["a_html"])}
            for r in _lire(job, "select id,type,cat,date,uf,x,html is not null a_html from docs where iep=? order by date,id", (iep,))]


def html(job, ident):
    r = _lire(job, "select html from docs where id=?", (ident,))
    return r[0]["html"] if r else None


def categories(job):
    return [{"c": r["cat"], "n": r["n"]} for r in _lire(job, "select cat, count(*) n from docs group by cat order by n desc")]


def negation(n, debut):
    phrase = re.split(r"[.\n]", n[:debut])[-1]
    return re.search(r"\b(pas d|aucun|sans|ni d|absence)", phrase) is not None


def rechercher(job, terme, masques, limite=100):
    t = norme(unicodedata.normalize("NFC", terme.strip()))
    if len(t) < 2:
        return {"passages": [], "nb": 0, "documents": 0, "sejours": 0}
    # même règle que dans la lecture : début de mot ; mot entier sous 4 lettres
    motif = re.compile(r"(?<![a-z0-9])" + re.escape(t) + (r"(?![a-z0-9])" if len(t) < 4 else "[a-z]*"))
    ieps = {p["iep"] for p in poses(job)}
    out, nb, docs, sej = [], 0, 0, set()
    for r in _lire(job, "select id,iep,type,cat,date,x,n from docs where instr(n,?)>0 order by iep,date", (t,)):
        if r["cat"] in masques or r["iep"] not in ieps:
            continue
        rang = -1
        for rang, m in enumerate(motif.finditer(r["n"])):
            nb += 1
            if len(out) < limite:
                s, e = m.span()
                a = max(r["x"].rfind("\n", 0, s) + 1, s - 140)
                b = r["x"].find("\n", e)
                b = min(len(r["x"]) if b < 0 else b, e + 140)
                out.append({"iep": r["iep"], "doc": r["id"], "t": r["type"], "d": r["date"], "rang": rang,
                            "p": [r["x"][a:s], r["x"][s:e], r["x"][e:b]], "neg": negation(r["n"], s)})
        if rang >= 0:
            docs += 1
            sej.add(r["iep"])
    return {"passages": out, "nb": nb, "documents": docs, "sejours": len(sej)}
