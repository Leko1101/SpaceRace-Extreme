#!/usr/bin/env python3
"""Wertet die Playtest-Aufzeichnungen aus.

Aufruf:  python3 tools/auswertung.py            (neueste Sitzung)
         python3 tools/auswertung.py --alle     (alle Sitzungen zusammen)
         python3 tools/auswertung.py datei.jsonl
"""
import json
import os
import sys
from collections import Counter, defaultdict
from pathlib import Path

FOLDER = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "godot/app_userdata/SpaceRace Koop/playtest"


def load(paths):
    rows = []
    for path in paths:
        for line in Path(path).read_text(encoding="utf-8").splitlines():
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                pass  # letzte Zeile nach einem Absturz
    return rows


def avg(values):
    values = list(values)
    return sum(values) / len(values) if values else 0.0


def main():
    args = sys.argv[1:]
    files = sorted(FOLDER.glob("*.jsonl"))
    if args and args[0] != "--alle":
        files = [Path(a) for a in args]
    elif not args:
        files = files[-1:]
    if not files:
        sys.exit(f"Keine Aufzeichnungen in {FOLDER}")
    rows = load(files)
    print(f"{len(files)} Sitzung(en), {len(rows)} Ereignisse, {sum(max([r['t'] for r in load([f])] or [0]) for f in files) / 60:.0f} Minuten")

    for p in (0, 1):
        mine = [r for r in rows if r["p"] == p]
        by = defaultdict(list)
        for r in mine:
            by[r["ev"]].append(r)
        ends = [r for r in by["flight_end"] if not r["sim"]]
        launches = [r for r in by["launch"] if not r["sim"]]
        print(f"\n=== Spieler {p + 1} ===")
        print(f"Flüge: {len(ends)} echt, {len(by['flight_end']) - len(ends)} im Simulator")
        print("  Ausgang:", dict(Counter(r["outcome"] for r in ends)))
        print(f"  im Schnitt {avg(r['real_secs'] for r in ends):.0f} s echte Flugzeit, {avg(r['skips'] for r in ends):.1f}x vorgespult")
        print(f"  Bauzeit je Start {avg(r['build_secs'] for r in launches):.0f} s, {avg(r['edits'] for r in launches):.1f} Änderungen")
        empty = [r for r in ends if not r["contracts"]]
        if ends:
            print(f"  ohne erfüllten Auftrag: {100 * len(empty) / len(ends):.0f} %")
        tabs = Counter()
        for r in by["tab"]:
            tabs[r["tab"]] += r["secs"]
        print("Zeit je Reiter:", {k: f"{v / 60:.1f} min" for k, v in tabs.most_common()})
        flight = sum(r["secs"] for r in by["mode"] if r["from"] == "flug")
        waiting = sum(r["secs"] for r in by["mode"] if r["from"] == "flug" and r["sim"])
        print(f"Zeit im Flug: {flight / 60:.1f} min, davon Simulator {waiting / 60:.1f} min")
        contracts = by["contract_done"]
        print(f"Aufträge: {len(contracts)}, zusammen {sum(r['money'] for r in contracts)} € und {sum(r['wissen'] for r in contracts)} Wissen")
        print("  nach Art:", dict(Counter(r["type"] for r in contracts)))
        weekly = [r for r in contracts if str(r["id"]).startswith("w")]
        print(f"  Wochenaufträge {len(weekly)}, Meilensteine {len(contracts) - len(weekly)}, davon als Erster {sum(bool(r.get('first')) for r in contracts)}, liegen gelassen {len(by['contract_missed'])}")
        if by["contract_stolen"]:
            print("  weggeschnappt (alte Regeln):", len(by["contract_stolen"]))
        print(f"  Tage gewartet: {len(by['wait_day'])}, nur kurz getippt: {len(by['day_tap'])}, Wochen vorzeitig beendet: {len(by['skip_week'])}")
        if by["buy"]:
            print("Käufe:", ", ".join(f"{r['id']}{r['level']} ({r['t'] / 60:.0f}')" for r in by["buy"]))
        print("Wocheneinkommen:", [r["money"] for r in by["week_income"]])
        print("Spezialteile verloren/geborgen:", len(by["item_lost"]), "/", len(by["item_recovered"]))
        bets = by["bet"]
        if bets:
            print(f"Wetten: {len(bets)}, gewonnen {sum(r['won'] for r in bets)}, Bilanz {sum(r['profit'] for r in bets):+d} €")
        fails = Counter(r["problem"] for r in by["launch_problem"])
        if fails:
            print("Start verhindert:", dict(fails))
        print("Spion eingesetzt:", len(by["spy"]), " Geschmiedet:", len(by["forge"]))
        hot = [r for r in ends if r.get("heat", 0) >= 0.5]
        print(f"Heiße Flüge (ab 50 %): {len(hot)}, verglüht {sum(bool(r.get('burned')) for r in ends)}", [f"{r['heat']:.0%}" for r in hot])
        states = by["state"]
        if states:
            print("Kontostand über die Zeit (Minute: € frei / € verdient / Wissen):")
            step = max(1, len(states) // 10)
            print("  " + "  ".join(f"{s['t'] / 60:.0f}': {s['money']}/{s['earned']}/{s['wissen']}" for s in states[::step]))

    weeks = [r for r in rows if r["ev"] == "week"]
    if weeks:
        print("\nWochenwechsel bei Minute:", [round(r["play_time"] / 60) for r in weeks])
    auctions = [r for r in rows if r["ev"] == "auction"]
    duels = [r for r in rows if r["ev"] == "duel"]
    if duels:
        print("\nDuelle der Woche (Sieger, Art, Ergebnisse):")
        for r in duels:
            print("  ", {k: v for k, v in r.items() if k not in ("ev", "ts")})
    tenders = [r for r in rows if r["ev"] == "tender"]
    if tenders:
        print("Ausschreibungen (Preise in %):")
        for r in tenders:
            print(f"  W{r['week']} {r['type']}: {[int(v) for v in r['prices']]} ->", f"Spieler {r['p'] + 1}" if r["p"] >= 0 else "verfällt")
    if auctions:
        print("Auktionen:")
        for r in auctions:
            who = f"Spieler {r['p'] + 1}" if r["p"] >= 0 else "niemand"
            print(f"  W{r['week']} {r['item']} (Stufe {r['tier']}, ab {r['min']} €): Gebote {r['bids']} -> {who}")
    for r in rows:
        if r["ev"] == "win":
            print(f"\nSieg: Spieler {r['p'] + 1} in Woche {r['week']} nach {r['play_time'] / 60:.0f} Minuten")


if __name__ == "__main__":
    main()
