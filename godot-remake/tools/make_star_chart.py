#!/usr/bin/env python3
"""Makes data/stars.json, the real star systems near the Sun (LIMIT), from published catalogues.

    python3 -I tools/make_star_chart.py fetch DIR             download the sources into DIR (outside the project)
    python3 -I tools/make_star_chart.py make DIR data/stars.json [DWARFS]
            build the chart and print what was decided; DWARFS: also write the places of the brown dwarfs left out, for tests/star_run.gd

Standard library only. The sources are read as data, nothing in them is run. The same files in DIR give the same chart. All but
CNS5-updated are pinned to a commit; that one is a living table, so a later fetch may differ a little (`make` prints its checksum).
Sources, licences, rules and doubts are in data/STARS.md.
"""
import bisect
import collections
import csv
import gzip
import hashlib
import json
import math
import pathlib
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

LIMIT = 20.0  # light-years from the Sun. To widen the chart change this and run `make` again; the sources fetched reach 65.
LY = 3.261563777  # light-years in a parsec
SEED = "space-vikings-stars-1"
MULTIPLIER = 1.0  # the one number for optimism, on all RATES. 1: as published, and every such planet habitable. Nobody knows the right one.
# Rocky planets (0.5 to 1.5 Earth radii) in the conservative habitable zone, per star.
# F G K: Bryson et al. 2021, lower of its two bounds, 0.37 (+0.48 -0.21), measured from 4800 to 6300 K, stretched here over F to K.
# M: Bergsten et al. 2023, 0.0858 (+0.1794 -0.0822). The rest: no measured rate, so none.
RATES = {"A": 0.0, "F": 0.37, "G": 0.37, "K": 0.37, "M": 0.0858, "L": 0.0, "D": 0.0, "giant": 0.0}

# Two entries nearer than this across the sky, whose distances agree to 5 % and whose speeds across it differ by less than this many
# km/s, are one system even if CNS5 does not say so.
CLOSE_LY = 0.2
CLOSE_KMS = 5.0
WORLD_MASS = 3.0  # Earth masses, the most of a world: the conservative sample of the Habitable Worlds Catalog
PLANET_MASS = 13 * 317.83  # above this a companion is a brown dwarf and no planet
BRIGHT = 3.0  # a star brighter than this goes by its proper name, a fainter one by its Bayer or Flamsteed name if it has one
# Where the rule gives a name few would know; the names are from HYG and the RECONS list of the nearest stars.
COMMON = {
    "559": "Alpha Centauri", "139": "82 Eridani", "1111": "DX Cancri", "682": "GJ 682", "473": "Wolf 424", "83.1": "TZ Arietis",
    "873": "EV Lacertae", "285": "YZ Canis Minoris", "268": "QY Aurigae", "526": "Wolf 498", "205": "Wolf 1453", "213": "Ross 47",
    "752": "Wolf 1055", "1116": "EI Cancri", "169.1": "Stein 2051", "3379": "G 99-49", "13024": "LP 816-60",
    "12692": "2MASS 1835+3259", "11547": "DENIS 1048-3956", "12724": "SCR 1845-6357"}
# Better parallaxes than CNS5's, by its number. Alpha Centauri A, Akeson et al. 2021, where CNS5 has Proxima's. GJ 1005, Benedict et al.
# 2016, and GJ 661, the mean of the RECONS list: close pairs that threw Hipparcos off by 9 and 5 milliarcseconds.
PARALLAX = {"3627": 750.81, "69": 166.6, "4217": 156.32}
# Stars in a system, by the Gliese number of the brightest, where CNS5 does not count close ones: RECONS list, 2012.
COMPONENTS = {"1245": 3, "234": 2, "268": 2, "570": 4, "845": 3, "1005": 2, "12724": 2}
ALIASES = {"TZ Ari": "GJ 83.1"}

COLUMNS = ("cns5_id,gj_id,component_id,n_components,primary_flag,gj_system_primary,gaia_dr3_id,hip_id,ra,dec,parallax,"
           "parallax_error,pmra,pmdec,g_mag,bp_mag,rp_mag,g_mag_resulting,j_mag,k_mag,w1_mag,w2_mag")
CELESTIA = "https://raw.githubusercontent.com/CelestiaProject/CelestiaContent/b361bb6d993a48a6e3cbe0284c71585d8de9e5f9/data/"
SOURCES = {
    "cns5.csv": "https://dc.g-vo.org/__system__/tap/run/sync?" + urllib.parse.urlencode({
        "REQUEST": "doQuery", "LANG": "ADQL", "FORMAT": "csv", "MAXREC": "20000",
        "QUERY": f"SELECT {COLUMNS} FROM cns5update.main WHERE parallax > 50 ORDER BY cns5_id"}),
    "hyg.csv.gz": "https://codeberg.org/astronexus/hyg/media/commit/53e3df311869e813ace5f1ad2ec4ce909f13256c"
                  "/data/hyg/CURRENT/hyg_v44.csv.gz",
    "oec.xml.gz": "https://github.com/OpenExoplanetCatalogue/oec_gzip/raw/b4e5a5d123f9dd78c7d85d2edf6608485929ead0/systems.xml.gz",
    "extrasolar.ssc": CELESTIA + "extrasolar.ssc",
    "extrasolar.stc": CELESTIA + "extrasolar.stc",
}
# Absolute magnitudes in G, J and Ks, temperature (K) and log luminosity of dwarfs, by type: E. Mamajek, "A Modern Mean Dwarf
# Stellar Color and Effective Temperature Sequence", 2022.04.16 (Pecaut & Mamajek 2013). Only what is needed to read a type.
DWARFS = [
    ("A0", 1.00, 0.95, 0.949, 9700, 1.58), ("A3", 1.69, 1.49, 1.447, 8600, 1.23), ("A7", 2.19, 1.80, 1.702, 7760, 1.00),
    ("F0", 2.51, 1.98, 1.836, 7220, 0.86), ("F5", 3.26, 2.52, 2.291, 6550, 0.56), ("G0", 4.325, 3.37, 3.043, 5930, 0.13),
    ("G2", 4.635, 3.60, 3.236, 5770, 0.01), ("G5", 4.801, 3.73, 3.345, 5660, -0.05), ("G8", 5.098, 3.96, 3.532, 5480, -0.17),
    ("K0", 5.553, 4.31, 3.827, 5270, -0.34), ("K2", 5.83, 4.46, 3.938, 5100, -0.43), ("K3", 6.20, 4.70, 4.100, 4830, -0.55),
    ("K5", 6.83, 5.10, 4.397, 4440, -0.76), ("K7", 7.57, 5.59, 4.81, 4100, -1.00), ("M0", 8.16, 5.97, 5.15, 3850, -1.16),
    ("M1", 8.82, 6.48, 5.64, 3660, -1.39), ("M2", 9.29, 6.81, 5.98, 3560, -1.54), ("M3", 10.05, 7.38, 6.55, 3430, -1.79),
    ("M4", 11.21, 8.20, 7.36, 3210, -2.14), ("M5", 12.45, 9.09, 8.20, 3060, -2.52), ("M6", 14.26, 10.18, 9.22, 2810, -2.98),
    ("M7", 14.72, 10.70, 9.70, 2680, -3.19), ("M8", 15.20, 11.05, 9.92, 2570, -3.28), ("M9", 16.20, 11.59, 10.40, 2380, -3.52),
    ("L0", 16.60, 11.76, 10.55, 2270, -3.60), ("L1", 16.90, 12.12, 10.77, 2160, -3.71),
]
GREEK = dict(zip("Alp Bet Gam Del Eps Zet Eta The Iot Kap Lam Mu Nu Xi Omi Pi Rho Sig Tau Ups Phi Chi Psi Ome".split(),
                 "Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho Sigma Tau Upsilon Phi Chi "
                 "Psi Omega".split()))
OF = dict(pair.split(":") for pair in (
    "And:Andromedae Ant:Antliae Aps:Apodis Aql:Aquilae Aqr:Aquarii Ara:Arae Ari:Arietis Aur:Aurigae Boo:Bootis Cae:Caeli "
    "Cam:Camelopardalis Cap:Capricorni Car:Carinae Cas:Cassiopeiae Cen:Centauri Cep:Cephei Cet:Ceti Cha:Chamaeleontis Cir:Circini "
    "CMa:Canis_Majoris CMi:Canis_Minoris Cnc:Cancri Col:Columbae Com:Comae_Berenices CrA:Coronae_Australis CrB:Coronae_Borealis "
    "Crt:Crateris Cru:Crucis Crv:Corvi CVn:Canum_Venaticorum Cyg:Cygni Del:Delphini Dor:Doradus Dra:Draconis Equ:Equulei "
    "Eri:Eridani For:Fornacis Gem:Geminorum Gru:Gruis Her:Herculis Hor:Horologii Hya:Hydrae Hyi:Hydri Ind:Indi Lac:Lacertae "
    "Leo:Leonis Lep:Leporis Lib:Librae LMi:Leonis_Minoris Lup:Lupi Lyn:Lyncis Lyr:Lyrae Men:Mensae Mic:Microscopii Mon:Monocerotis "
    "Mus:Muscae Nor:Normae Oct:Octantis Oph:Ophiuchi Ori:Orionis Pav:Pavonis Peg:Pegasi Per:Persei Phe:Phoenicis Pic:Pictoris "
    "PsA:Piscis_Austrini Psc:Piscium Pup:Puppis Pyx:Pyxidis Ret:Reticuli Scl:Sculptoris Sco:Scorpii Sct:Scuti Ser:Serpentis "
    "Sex:Sextantis Sge:Sagittae Sgr:Sagittarii Tau:Tauri Tel:Telescopii TrA:Trianguli_Australis Tri:Trianguli Tuc:Tucanae "
    "UMa:Ursae_Majoris UMi:Ursae_Minoris Vel:Velorum Vir:Virginis Vol:Volantis Vul:Vulpeculae").split())
# Names in the planet catalogues that people use, for stars with no better one than a number.
KNOWN_BY = re.compile(r"(Proxima|Barnard|Teegarden|Kapteyn|Wolf \d|Ross \d|Luyten|Lalande|Lacaille|TRAPPIST-|TOI-|YZ |AU |HN |VB \d|LHS|LTT|L \d)")


def number(text):
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def direction(ra, dec):
    ra, dec = math.radians(ra), math.radians(dec)
    return (math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec))


def apart(a, b):
    """Radians between two directions."""
    return 2 * math.asin(min(1.0, math.dist(a, b) / 2))


def sequence(value, column, wanted):
    """Reads one column of DWARFS off another, on a straight line between types."""
    marks = [row[column] for row in DWARFS]
    i = min(max(bisect.bisect(marks, value), 1), len(marks) - 1)
    part = min(max((value - marks[i - 1]) / (marks[i] - marks[i - 1]), 0.0), 1.0)
    return DWARFS[i - 1][wanted] * (1 - part) + DWARFS[i][wanted] * part


def fetch(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for name, url in SOURCES.items():
        request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(request, timeout=180) as reply:
            (folder / name).write_bytes(reply.read())
        print(name, (folder / name).stat().st_size)


def read_stars(folder):
    """The stars and brown dwarfs of CNS5, and the letters of its planets, which are its components in small letters."""
    stars, planets = [], []
    for row in csv.DictReader(open(folder / "cns5.csv", encoding="utf-8")):
        row["aim"] = direction(float(row["ra"]), float(row["dec"]))
        row["ly"] = 1000 / PARALLAX.get(row["cns5_id"], float(row["parallax"])) * LY
        (planets if re.fullmatch("[a-z]", row["component_id"]) else stars).append(row)
    for star in stars:
        shift = 5 * math.log10(star["ly"] / LY / 10)
        for key, column in (("G", "g_mag_resulting"), ("J", "j_mag"), ("K", "k_mag"), ("W1", "w1_mag"), ("W2", "w2_mag")):
            star[key] = None if number(star[column]) is None else number(star[column]) - shift
        star["blue"] = None if not star["bp_mag"] or not star["rp_mag"] else float(star["bp_mag"]) - float(star["rp_mag"])
    return stars, planets


def read_names(folder):
    """HYG's rows by Hipparcos number and by Gliese number with the component's letter."""
    by_hip, by_gj = {}, {}
    with gzip.open(folder / "hyg.csv.gz", "rt", encoding="utf-8") as text:
        for row in csv.DictReader(text):
            if float(row["dist"]) > 25:
                continue
            if row["hip"]:
                by_hip[row["hip"]] = row
            found = re.fullmatch(r"(?:Gl|GJ|NN) ?([\d.]+) ?([A-Z]*)", row["gl"])
            if found:
                by_gj[found[1], found[2][:1] or "A"] = row
    return by_hip, by_gj


def classify(star, hyg):
    """(class in RATES, type as catalogued or "", brightness in G) of a star; class None for a brown dwarf."""
    kind = " ".join((hyg or {}).get("spect", "").split())
    bright = star["G"]
    if bright is None:
        for column, key in ((2, "J"), (3, "K")):
            if bright is None and star[key] is not None and star[key] < DWARFS[-1][column]:
                bright = sequence(star[key], column, 1)
    if bright is None and hyg and not (kind.startswith("D") and star["J"]):
        bright = float(hyg["absmag"])
    # Golovin et al. 2023: brown dwarfs are fainter than 16.90 in G, or redder than 0.28 in W1 - W2 where there is no G.
    if star["G"] is None and bright is None:
        red = star["W1"] - star["W2"] if star["W1"] is not None and star["W2"] is not None else 9.0
        if red > 0.28:
            return None, "", 99.0
        bright = 16.8
    if bright > 16.90:  # as faint as this no white dwarf is known either: what looks like one is an error of measurement
        return None, "", bright
    # Gentile Fusillo et al. 2019, equations 2 and 3: white dwarfs.
    if kind.startswith("D") or (star["G"] is not None and star["blue"] is not None and star["G"] > max(5, 5.93 + 5.047 * star["blue"])):
        return "D", kind if kind.startswith("D") else "", bright
    if "II" in kind:
        if bright < 3.5:
            return "giant", kind, bright
        kind = ""  # far too faint for a giant: a mistake in the catalogue, as with 36 Ophiuchi
    # Old catalogues call many red dwarfs K: a dwarf fainter than an M0 is an M whatever they say.
    if re.match(r"[OBAFGKM]\d", kind) and (kind[0] == "M" or bright < 8.16):
        return kind[0].replace("O", "A").replace("B", "A"), kind, bright
    return DWARFS[min(range(len(DWARFS) - 1), key=lambda i: abs(DWARFS[i][1] - bright))][0][0], "", bright


def drift(a, b):
    """How fast two stars move apart across the sky, in km/s, as if both were as far as the first."""
    speeds = [number(star[key]) for star in (a, b) for key in ("pmra", "pmdec")]
    return 9e9 if None in speeds else 4.74 * math.hypot(speeds[0] - speeds[2], speeds[1] - speeds[3]) / float(a["parallax"])


def join(stars):
    """Puts the stars into systems: the same Gliese number, or CNS5 names the primary, or close together (CLOSE_LY)."""
    leader = list(range(len(stars)))

    def top(i):
        while leader[i] != i:
            i = leader[i]
        return i

    first = {}
    for i, star in enumerate(stars):
        if star["gj_id"]:
            leader[top(i)] = top(first.setdefault(star["gj_id"], i))
    for i, star in enumerate(stars):
        if star["gj_system_primary"] in first:
            leader[top(i)] = top(first[star["gj_system_primary"]])
    for i, a in enumerate(stars):
        for j in range(i):
            b = stars[j]
            if (abs(a["ly"] / b["ly"] - 1) < 0.05 and apart(a["aim"], b["aim"]) * min(a["ly"], b["ly"]) < CLOSE_LY
                    and drift(a, b) < CLOSE_KMS and top(i) != top(j)):
                print(f"  joined, close together: GJ {a['gj_id'] or '-'} (CNS5 {a['cns5_id']}) and GJ {b['gj_id'] or '-'} (CNS5 {b['cns5_id']})")
                leader[top(i)] = top(j)
    systems = collections.defaultdict(list)
    for i, star in enumerate(stars):
        systems[top(i)].append(star)
    return list(systems.values())


def sexagesimal(text, unit):
    parts = [abs(float(part)) for part in text.split()] + [0.0, 0.0]
    return (-1 if text.strip().startswith("-") else 1) * (parts[0] + parts[1] / 60 + parts[2] / 3600) * unit


class Finder:
    """Finds the star a planet catalogue means, by Hipparcos or Gliese number, else by place and distance."""

    def __init__(self, stars):
        self.stars = stars
        self.names = {}
        for star in stars:
            if star["hip_id"]:
                self.names.setdefault("HIP " + star["hip_id"], star)
            letter = star["component_id"][:1].strip("-")
            if star["gj_id"]:
                self.names.setdefault(f"GJ {star['gj_id']} {letter}".strip(), star)
                if letter in ("", "A"):
                    self.names.setdefault(f"GJ {star['gj_id']}", star)

    def by_name(self, names):
        for name in names:
            name = re.sub(r"^(Gliese|Gl) ", "GJ ", ALIASES.get(name, name).strip())
            name = re.sub(r"^(GJ [\d.]+)([A-D])$", r"\1 \2", name)
            if name in self.names:
                return self.names[name]
        return None

    def by_place(self, aim, ly):
        # 0.1 degrees is thirty years of the quickest star's motion; the same star must also be at the same distance.
        best = min(self.stars, key=lambda star: apart(star["aim"], aim))
        return best if math.degrees(apart(best["aim"], aim)) < 0.1 and abs(best["ly"] / ly - 1) < 0.1 else None


def read_oec(folder, find):
    """Open Exoplanet Catalogue: {star's id: {letter: planet}} of "Confirmed planets", and the names it has for stars."""
    found, aliases = collections.defaultdict(dict), collections.defaultdict(list)
    for system in ET.fromstring(gzip.open(folder / "oec.xml.gz").read()).iter("system"):
        far = number(system.findtext("distance"))
        if far is None or far * LY > LIMIT * 1.1 or system.findtext("name") == "Sun":
            continue
        aim = direction(sexagesimal(system.findtext("rightascension"), 15), sexagesimal(system.findtext("declination"), 1))
        for body in [*system.iter("star"), *system.iter("binary")]:
            names = [name.text for name in body.findall("name")]
            star = find.by_name(names) or find.by_place(aim, far * LY)
            if star is None:
                continue
            aliases[star["cns5_id"]] += names
            for planet in body.findall("planet"):
                if "Confirmed planets" in [mark.text for mark in planet.findall("list")]:
                    letter = planet.findtext("name").split()[-1]
                    if re.fullmatch("[a-z]", letter):
                        mass = number(planet.findtext("mass"))
                        found[star["cns5_id"]][letter] = {"axis": number(planet.findtext("semimajoraxis")), "mass": mass and mass * 317.83}
    return found, aliases


def read_celestia(folder, find, aliases):
    """Celestia's extrasolar planets: {star's id: {letter: planet}}."""
    places = {}
    for hip, names, body in re.findall(r'(?m)^(\d*) ?"([^"]+)"[^{]*\{(.*?)^\}', (folder / "extrasolar.stc").read_text(), re.S):
        for name in names.split(":") + (["HIP " + hip] if hip else []):
            places[name] = (names.split(":"), dict(re.findall(r"(RA|Dec|Distance) ([-\d.]+)", body)))
    by_alias = {}
    for star in find.stars:
        for name in aliases.get(star["cns5_id"], []):
            by_alias.setdefault(name, star)
    found = collections.defaultdict(dict)
    text = (folder / "extrasolar.ssc").read_text()
    for name, host, body in re.findall(r'(?m)^"([^"]+)" "([^"]+)"[^{]*\{(.*?)^\}', text, re.S):
        letter = name.split(":")[-1]
        if 'Class "planet"' not in body or not re.fullmatch("[a-z]", letter):
            continue
        names, place = places.get(host, ([host], {}))
        star = find.by_name([host, *names]) or next((by_alias[other] for other in [host, *names] if other in by_alias), None)
        if star is None and len(place) == 3 and float(place["Distance"]) < LIMIT * 1.1:
            star = find.by_place(direction(float(place["RA"]), float(place["Dec"])), float(place["Distance"]))
        if star is not None:
            axis, mass = re.search(r"SemiMajorAxis ([\d.]+)", body), re.search(r"\bMass ([\d.]+)", body)
            found[star["cns5_id"]][letter] = {"axis": axis and float(axis[1]), "mass": mass and float(mass[1])}
    return found


def zone(star, axis):
    """Where an orbit lies by Kopparapu et al. 2014, one Earth mass: "conservative" (runaway to maximum greenhouse), "optimistic"
    (recent Venus to early Mars) or "". Temperature and light are read off the star's brightness by DWARFS."""
    if axis is None or star["class"] in ("D", "giant", None):
        return ""
    heat = max(2600.0, min(7200.0, sequence(star["bright"], 1, 4))) - 5780
    flux = 10 ** sequence(star["bright"], 1, 5) / axis ** 2
    venus, runaway, maximum, mars = (s + a * heat + b * heat ** 2 + c * heat ** 3 + d * heat ** 4 for s, a, b, c, d in (
        (1.776, 2.136e-4, 2.533e-8, -1.332e-11, -3.097e-15), (1.107, 1.332e-4, 1.58e-8, -8.308e-12, -1.931e-15),
        (0.356, 6.171e-5, 1.698e-9, -3.198e-12, -5.575e-16), (0.32, 5.547e-5, 1.526e-9, -2.874e-12, -5.011e-16)))
    return "conservative" if maximum <= flux <= runaway else "optimistic" if mars <= flux <= venus else ""


def spell(name):
    """A name without its component's letter and with its constellation written out."""
    name = re.sub(r" [A-C]$", "", name)
    return re.sub(r" ([A-Z][A-Za-z]{2})$", lambda found: " " + OF.get(found[1], found[1]).replace("_", " "), name)


def name_of(star, names):
    """A readable name: proper for the brightest, else Bayer, Flamsteed, proper, a known catalogue name, a number."""
    hyg = star["hyg"] or {}
    if star["gj_id"] in COMMON:
        return COMMON[star["gj_id"]]
    of = OF.get(hyg.get("con", ""), "").replace("_", " ")
    letter = re.fullmatch(r"([A-Z][a-z]+)-?(\d*)", hyg.get("bayer", "") or "")
    proper = spell(hyg.get("proper", ""))
    if proper and float(hyg["mag"]) < BRIGHT:
        return proper
    if letter and letter[1] in GREEK and not (letter[2] and hyg.get("flam")):
        return f"{GREEK[letter[1]]}{letter[2]} {of}"
    if hyg.get("flam"):
        return f"{hyg['flam']} {of}"
    if proper:
        return proper
    known = [spell(name) for name in names if KNOWN_BY.match(name)]
    if known:
        return min(known, key=lambda name: (len(name), name))
    if star["gj_id"]:
        return "GJ " + star["gj_id"]
    return "HIP " + star["hip_id"] if star["hip_id"] else "CNS5 " + star["cns5_id"]


def make(folder, target):
    stars, cns_planets = read_stars(folder)
    by_hip, by_gj = read_names(folder)
    for star in stars:
        letter = star["component_id"][:1].strip("-") or "A"
        star["hyg"] = by_hip.get(star["hip_id"]) or by_gj.get((star["gj_id"], letter))
        star["class"], star["type"], star["bright"] = classify(star, star["hyg"])
    find = Finder(stars)
    listed = {"CNS5": collections.defaultdict(dict)}
    for planet in cns_planets:
        # A planet has its star's place, and its number where two stars of a system share a place.
        near = [star for star in stars if apart(star["aim"], planet["aim"]) < 1e-9]
        near = [star for star in near if star["gj_id"] == planet["gj_id"]] or near or [find.by_place(planet["aim"], planet["ly"])]
        if near[0] is not None:
            listed["CNS5"][near[0]["cns5_id"]][planet["component_id"]] = {"axis": None, "mass": None}
    listed["OEC"], aliases = read_oec(folder, find)
    listed["Celestia"] = read_celestia(folder, find, aliases)

    chart, notes, dwarfs = [], [], []
    for system in join(stars):
        system.sort(key=lambda star: (star["bright"], star["cns5_id"]))
        head = system[0]
        if head["ly"] > LIMIT:
            continue
        place = [round(axis * head["ly"], 2) for axis in head["aim"]]
        if head["class"] is None:
            dwarfs.append(place)
            continue
        entry = {"name": name_of(head, aliases[head["cns5_id"]]), "at": place, "class": head["class"],
                 "type": head["type"], "stars": max([COMPONENTS.get(head["gj_id"], 1), len(system)] + [int(star["n_components"] or 1) for star in system]),
                 "planets": 0, "zone": 0, "known": []}
        others = {spell(star["hyg"]["proper"]) for star in system if star["hyg"] and star["hyg"]["proper"]}
        entry["also"] = sorted(others - {entry["name"]})
        # By letter for the whole system, as the catalogues hang some planets on different stars of it.
        for letter in sorted({letter for star in system for book in listed.values() for letter in book[star["cns5_id"]]}):
            views, star = {}, head
            for name, book in listed.items():
                for host in system:
                    if letter in book[host["cns5_id"]]:
                        views[name], star = book[host["cns5_id"]][letter], host
            # The first catalogue that has it gives the orbit and mass: Celestia's, the newest, before OEC.
            axis, mass = (next((views[name][key] for name in ("Celestia", "OEC") if name in views and views[name][key]), None)
                          for key in ("axis", "mass"))
            belt = zone(star, axis)
            small = mass is not None and mass <= WORLD_MASS
            sure = len(views) >= 2 and (mass is None or mass < PLANET_MASS)
            entry["planets"] += int(sure)
            entry["zone"] += int(sure and belt == "conservative")
            if sure and belt == "conservative" and small:
                entry["known"].append(letter)
            if belt or not sure:
                notes.append((entry["name"], letter, "+".join(views), belt or "-", axis, mass and round(mass, 2),
                              "confirmed" if sure else "NOT counted"))
        if entry["zone"] == 0:
            ident = min(int(star["cns5_id"]) for star in system)
            entry["draw"] = int(hashlib.sha256(f"{SEED}/{ident}".encode()).hexdigest()[:12], 16) // 28147497671 / 10000
        chart.append((head["ly"], {key: value for key, value in entry.items() if value not in ("", [])}))
    # The Sun is in none of the catalogues' lists of systems. Earth is known.
    chart.append((0.0, {"name": "Sol", "at": [0.0, 0.0, 0.0], "class": "G", "type": "G2V", "stars": 1, "planets": 8, "zone": 2,
                        "known": ["Earth"]}))
    chart.sort(key=lambda pair: (pair[0], pair[1]["name"]))
    entries = [entry for _, entry in chart]
    for name, times in collections.Counter(entry["name"] for entry in entries).items():
        if times > 1:
            print("  TWO SYSTEMS OF ONE NAME:", name, times)

    head = {
        "about": "Real star systems near the Sun. Fields, rules, sources and doubts: data/STARS.md. Made by tools/make_star_chart.py.",
        "licence": "CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/",
        "sources": [
            "Fifth Catalogue of Nearby Stars, continuously updated (Golovin et al. 2023, A&A 670, A19), GAVO Data Center, CC BY 4.0",
            "HYG database 4.4, D. Nash, codeberg.org/astronexus/hyg, CC BY-SA 4.0",
            "Open Exoplanet Catalogue, (c) 2012 Hanno Rein, MIT licence, arXiv:1211.7121",
            "Celestia extrasolar planets, (c) 2019-2026 Thomas W. Tarrants, CC BY 4.0"],
        "frame": "light-years from the Sun, equatorial J2000 (ICRS): x to right ascension 0h, y to 6h, z to the north celestial pole",
        "limit": LIMIT, "seed": SEED, "multiplier": MULTIPLIER, "rates": RATES}
    lines = [json.dumps(entry, ensure_ascii=False, separators=(",", ":")) for entry in entries]
    text = json.dumps(head, ensure_ascii=False, indent=1)[:-2] + ',\n "systems": [\n' + ",\n".join(lines) + "\n]}\n"
    json.loads(text)
    target.write_text(text, encoding="utf-8")
    if len(sys.argv) > 4:  # the places of the brown dwarfs left out, for tests/star_run.gd to see what they would change
        pathlib.Path(sys.argv[4]).write_text(json.dumps(dwarfs))

    print("\nplanets in or near a habitable zone, and planets not counted:")
    for note in notes:
        print("  ", *note)
    print("\nsource files:")
    for name in SOURCES:
        print("  ", hashlib.sha256((folder / name).read_bytes()).hexdigest()[:16], name)
    print(f"\n{len(entries)} systems, {len(dwarfs)} faint bodies with no star, nearly all brown dwarfs, left out, by class:",
          dict(collections.Counter(entry["class"] for entry in entries)))


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "fetch":
        fetch(pathlib.Path(sys.argv[2]))
    elif len(sys.argv) >= 4 and sys.argv[1] == "make":
        make(pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]))
    else:
        sys.exit(__doc__)
