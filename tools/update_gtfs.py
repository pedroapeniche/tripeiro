#!/usr/bin/env python3
"""Descarrega o GTFS público da Metro do Porto e gera docs/data/metro.json.

Uso:
    python tools/update_gtfs.py                 # procura o link na página da Metro e atualiza se mudou
    python tools/update_gtfs.py caminho.zip     # converte um ficheiro local
    python tools/update_gtfs.py --force         # reconstrói mesmo sem alterações

Fonte dos dados: Metro do Porto, S.A. — https://www.metrodoporto.pt/pages/337
("GTFS Horários (para aplicações)").
"""
import csv
import datetime as dt
import email.utils
import hashlib
import io
import json
import os
import re
import sys
import urllib.request
import zipfile

PAGE = "https://www.metrodoporto.pt/pages/337"
FALLBACK = "https://www.metrodoporto.pt/metrodoporto/uploads/document/file/794/google_transit.zip"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "data", "metro.json")
META = os.path.join(ROOT, "docs", "data", "meta.json")
UA = {"User-Agent": "Tripeiro/1.0 (app nao oficial; https://github.com)"}


def fetch(url, with_headers=False):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        body = r.read()
        return (body, r.headers) if with_headers else body


def find_zip_url():
    try:
        html = fetch(PAGE).decode("utf-8", "replace")
        m = re.search(r'href=["\']([^"\']*google_transit[^"\']*\.zip)["\']', html, re.I)
        if m:
            return urllib.request.urljoin(PAGE, m.group(1).replace("&amp;", "&"))
    except Exception as e:  # noqa: BLE001
        print("Aviso: não consegui ler a página da Metro:", e)
    return FALLBACK


def secs(t):
    h, m, s = t.strip().split(":")
    return int(h) * 3600 + int(m) * 60 + int(s)


def convert(raw):
    z = zipfile.ZipFile(io.BytesIO(raw))
    names = {os.path.basename(n): n for n in z.namelist()}

    def rd(name, required=True):
        if name not in names:
            if required:
                raise SystemExit(f"Falta {name} no GTFS")
            return []
        return list(csv.DictReader(io.TextIOWrapper(z.open(names[name]), encoding="utf-8-sig")))

    stops = [s for s in rd("stops.txt") if s.get("location_type", "") in ("", "0")]
    stops.sort(key=lambda s: s["stop_name"])
    idx, S = {}, []
    for s in stops:
        idx[s["stop_id"]] = len(S)
        S.append([s["stop_name"], round(float(s["stop_lat"]), 5), round(float(s["stop_lon"]), 5), s.get("zone_id", "")])

    R = {r["route_id"]: [r.get("route_short_name") or r["route_id"], "#" + (r.get("route_color") or "888888"),
                         "#" + (r.get("route_text_color") or "FFFFFF")] for r in rd("routes.txt")}
    trips = {t["trip_id"]: t for t in rd("trips.txt")}
    st = {}
    for row in rd("stop_times.txt"):
        st.setdefault(row["trip_id"], []).append(row)

    patterns, P, TS = {}, [], {}
    for tid, rows in st.items():
        t = trips.get(tid)
        if not t:
            continue
        rows.sort(key=lambda r: int(r["stop_sequence"]))
        t0 = secs(rows[0]["departure_time"] or rows[0]["arrival_time"])
        seq = []
        ok = True
        for r in rows:
            if r["stop_id"] not in idx:
                ok = False
                break
            a = secs(r["arrival_time"] or r["departure_time"]) - t0
            d = secs(r["departure_time"] or r["arrival_time"]) - t0
            seq.append((idx[r["stop_id"]], round(a / 60), round((d - a) / 60)))
        if not ok or len(seq) < 2:
            continue
        key = (t["route_id"], t.get("trip_headsign", ""), tuple(seq))
        if key not in patterns:
            patterns[key] = len(P)
            P.append([t["route_id"], t.get("trip_headsign", ""), [x for s in seq for x in s]])
        TS.setdefault(t["service_id"], []).append(patterns[key] * 10000 + round(t0 / 60))
    for v in TS.values():
        v.sort(key=lambda c: c % 10000)

    days = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    C = {c["service_id"]: [[int(c[d]) for d in days], c["start_date"], c["end_date"]] for c in rd("calendar.txt", False)}
    CD = {}
    for c in rd("calendar_dates.txt", False):
        CD.setdefault(c["date"], []).append([c["service_id"], int(c["exception_type"])])
    F = {f["fare_id"]: float(f["price"]) for f in rd("fare_attributes.txt", False)}
    FR = {f'{r.get("origin_id", "")}|{r.get("destination_id", "")}': r["fare_id"] for r in rd("fare_rules.txt", False)}
    info = (rd("feed_info.txt", False) or [{}])[0]
    dates = sorted([x for c in C.values() for x in c[1:]] + list(CD.keys()))
    feed = [info.get("feed_start_date") or dates[0], info.get("feed_end_date") or dates[-1]]
    return dict(S=S, R=R, P=P, T=TS, C=C, CD=CD, F=F, FR=FR, feed=feed)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    force = "--force" in sys.argv
    modified = None
    if args:
        raw, source = open(args[0], "rb").read(), os.path.basename(args[0])
        modified = dt.datetime.fromtimestamp(os.path.getmtime(args[0]), dt.timezone.utc)
    else:
        source = find_zip_url()
        print("A descarregar", source)
        raw, headers = fetch(source, with_headers=True)
        lm = headers.get("Last-Modified")
        if lm:
            try:
                modified = email.utils.parsedate_to_datetime(lm).astimezone(dt.timezone.utc)
            except (TypeError, ValueError):
                modified = None
    digest = hashlib.sha256(raw).hexdigest()
    old = {}
    if os.path.exists(META):
        old = json.load(open(META, encoding="utf-8"))
    if old.get("sha256") == digest and not force:
        print("Sem alterações no GTFS.")
        return
    data = convert(raw)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    meta = {
        "updated": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        # Data/hora da última atualização do ficheiro na origem (Reg. Delegado (UE) 2017/1926, art. 8.º, n.º 3)
        "source_modified": modified.strftime("%Y-%m-%dT%H:%M:%SZ") if modified else None,
        "sha256": digest,
        "source": source,
        "feed_start": data["feed"][0],
        "feed_end": data["feed"][1],
        "attribution": "Dados: Metro do Porto, S.A. (GTFS público)",
    }
    with open(META, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=2)
    print("Atualizado:", data["feed"], len(data["S"]), "estações,", len(data["P"]), "padrões")


if __name__ == "__main__":
    main()
