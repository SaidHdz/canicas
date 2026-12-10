#!/usr/bin/env python3
"""Junta locale/parts/*.po en locale/en.po y genera locale/juego.pot (plantilla para otros idiomas).
Uso: python tools/merge_po.py   (avisa si un mismo texto tiene dos traducciones distintas)."""
import glob, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
LOC = os.path.join(ROOT, "locale")


def unq(s):
    s = s.strip()
    assert s.startswith('"') and s.endswith('"'), s
    return bytes(s[1:-1], "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")


def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t") + '"'


def parse(path):
    out, cur, key = [], None, None
    for raw in open(path, encoding="utf-8"):
        line = raw.strip()
        if not line or line.startswith("#"):
            if cur and "msgid" in cur and "msgstr" in cur:
                out.append(cur)
                cur = None
            continue
        if line.startswith("msgid "):
            if cur and "msgstr" in cur:
                out.append(cur)
            cur = {"msgid": unq(line[6:])}
            key = "msgid"
        elif line.startswith("msgstr "):
            cur["msgstr"] = unq(line[7:])
            key = "msgstr"
        elif line.startswith('"') and cur is not None:
            cur[key] += unq(line)
    if cur and "msgstr" in cur:
        out.append(cur)
    return [e for e in out if e["msgid"] != ""]


HEADER = 'msgid ""\nmsgstr ""\n"Language: %s\\n"\n"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Content-Transfer-Encoding: 8bit\\n"\n\n'

entries, origin, bad = {}, {}, 0
for path in sorted(glob.glob(os.path.join(LOC, "parts", "*.po"))):
    for e in parse(path):
        k = e["msgid"]
        if k in entries and entries[k] != e["msgstr"] and e["msgstr"]:
            if entries[k]:
                print("CHOQUE %r\n  %s: %r\n  %s: %r" % (k, origin[k], entries[k], os.path.basename(path), e["msgstr"]))
                bad += 1
                continue
        if k not in entries or not entries[k]:
            entries[k] = e["msgstr"]
            origin[k] = os.path.basename(path)
        # placeholders iguales
        ph = lambda s: sorted(re.findall(r"%[-+0-9.]*[dsfx%]", s))
        if e["msgstr"] and ph(k) != ph(e["msgstr"]):
            print("PLACEHOLDERS distintos en %s: %r -> %r" % (os.path.basename(path), k, e["msgstr"]))
            bad += 1

with open(os.path.join(LOC, "en.po"), "w", encoding="utf-8", newline="\n") as f:
    f.write(HEADER % "en")
    for k in sorted(entries):
        f.write("msgid %s\nmsgstr %s\n\n" % (q(k), q(entries[k])))
with open(os.path.join(LOC, "juego.pot"), "w", encoding="utf-8", newline="\n") as f:
    f.write(HEADER % "")
    for k in sorted(entries):
        f.write("msgid %s\nmsgstr \"\"\n\n" % q(k))
print("textos:", len(entries), "sin traducir:", sum(1 for v in entries.values() if not v), "problemas:", bad)
sys.exit(1 if bad else 0)
