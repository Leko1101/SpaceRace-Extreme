#!/usr/bin/env python3
"""Claim, review and order the co-op issues on GitHub. The workflow is described in CONTRIBUTING.md.

    tools/issues.py list                         what can start now, first stage first
    tools/issues.py claim 101 --as NAME          take an issue: marker, assignee, label, branch
    tools/issues.py release 101 --as NAME "..."  give it back and say what is done and what is missing
    tools/issues.py reviews                      open pull requests and whether they need a review
    tools/issues.py review 120 --as NAME --ok "what I ran" --untested "what I did not"     (or --changes "...")
    tools/issues.py sync [--dry-run]             labels and overview from the "Waits for" lists
    tools/issues.py check                        cycles, files with two owners, issues that block many

The section "Waits for" in an issue is the only source of the order. Labels and the overview are computed from it.
NAME is who is working, for example "agent-hotel". Several agents can share one GitHub account, so the account is not enough.
Needs the GitHub CLI `gh`, signed in.
"""
import argparse
import json
import os
import re
import subprocess
import sys

REPO = os.environ.get("GITHUB_REPOSITORY", "Leko1101/SpaceRace-Extreme")
BASE = "koop"
OVERVIEW = 89
MARKS = ("<!-- issues:start -->", "<!-- issues:end -->")
TRUSTED = {"OWNER", "MEMBER", "COLLABORATOR"}   # the repository is public, anybody can write an issue
STATES = {"ready", "blocked", "in-progress"}
MANY = 5


def gh(*args, data=None, ok=False):
    run = subprocess.run(["gh", *args], input=data, text=True, capture_output=True)
    if run.returncode and not ok:
        sys.exit(f"gh {' '.join(args[:3])} failed: {run.stderr.strip() or run.stdout.strip()}")
    return run if ok else run.stdout


def api(path, *args, **kw):
    return gh("api", f"repos/{REPO}/{path}", *args, **kw)


def section(body, title):
    found = re.search(rf"^## {title}\s*\n(.*?)(?=^## |^---|\Z)", body, re.M | re.S)
    return found.group(1) if found else ""


def parse(raw):
    body = (raw["body"] or "").replace("\r\n", "\n")
    stage = raw["milestone"] or {}
    return {
        "n": raw["number"], "title": raw["title"], "open": raw["state"] == "open", "body": body,
        "labels": {l["name"] for l in raw["labels"]}, "trusted": raw["author_association"] in TRUSTED,
        "stage": stage.get("title", "Without a stage"), "order": (stage.get("due_on") or "9999", stage.get("number", 999)),   # what is due first comes first
        "waits": [int(n) for n in re.findall(r"^- #(\d+)", section(body, "Waits for"), re.M)],
        "files": re.findall(r"^- `([^`]+)`", section(body, "Files"), re.M),
        "task": "## Waits for" in body,
    }


def load(*fresh):
    """All issues. GitHub's list can be some seconds old, so the numbers in fresh are read one by one."""
    pages = json.loads(api("issues?state=all&per_page=100", "--paginate", "--slurp"))
    found = [raw for page in pages for raw in page] + [json.loads(api(f"issues/{n}")) for n in fresh]
    return {raw["number"]: parse(raw) for raw in found if "pull_request" not in raw}


def blockers(issue, issues):
    return [n for n in issue["waits"] if n not in issues or issues[n]["open"]]


def tasks(issues):
    found = [i for i in issues.values() if i["open"] and i["trusted"] and i["task"]]
    return sorted(found, key=lambda i: (i["order"], i["n"]))


def startable(issues):
    return [i for i in tasks(issues) if not i["labels"] & {"in-progress", "needs-human"} and not blockers(i, issues)]


def comments(number):
    found = json.loads(api(f"issues/{number}/comments?per_page=100", "--paginate", "--slurp"))
    return [c["body"] for page in found for c in page if c["author_association"] in TRUSTED]


def holder(number):
    """Who has the issue: the last claim that was not given back."""
    name = ""
    for text in comments(number):
        if m := re.match(r"Claimed by \*\*(.+?)\*\*", text):
            name = m.group(1)
        elif text.startswith("Released by "):
            name = ""
    return name


def closes(body):
    return {int(n) for n in re.findall(r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s+#(\d+)", body or "", re.I)}


def cmd_list(_):
    issues = load()
    stage = ""
    for i in startable(issues):
        if i["stage"] != stage:
            stage = i["stage"]
            print(f"\n{stage}")
        frees = sum(i["n"] in o["waits"] for o in tasks(issues))
        print(f"  #{i['n']:<4} {i['title']}" + (f"  (others waiting: {frees})" if frees else ""))


def cmd_claim(a):
    issues = load(a.number)
    i = issues.get(a.number)
    if not i or not i["open"]:
        sys.exit(f"#{a.number} is not an open issue.")
    if not i["trusted"] or not i["task"]:
        sys.exit(f"#{a.number} is not a task written by the team. Ask the owner first.")
    if "needs-human" in i["labels"]:
        sys.exit(f"#{a.number} is for people.")
    if left := blockers(i, issues):
        sys.exit(f"#{a.number} waits for " + ", ".join(f"#{n}" for n in left))
    if "in-progress" in i["labels"]:
        sys.exit(f"#{a.number} is taken by {holder(a.number) or 'somebody'}.")
    sha = api(f"git/ref/heads/{BASE}", "--jq", ".object.sha").strip()
    # GitHub creates a reference only once, so of two claims at the same moment exactly one succeeds.
    lock = api("git/refs", "-f", f"ref=refs/claims/{a.number}", "-f", f"sha={sha}", ok=True)
    if lock.returncode:
        sys.exit(f"#{a.number} was just taken by somebody else." if "already exists" in lock.stdout else lock.stderr)
    branch = f"feature/koop-{a.number}"
    made = api("git/refs", "-f", f"ref=refs/heads/{branch}", "-f", f"sha={sha}", ok=True)
    if made.returncode and "already exists" not in made.stdout:
        api(f"git/refs/claims/{a.number}", "-X", "DELETE")
        sys.exit(made.stderr)
    gh("issue", "edit", str(a.number), "-R", REPO, "--add-assignee", "@me", "--add-label", "in-progress",
       "--remove-label", "ready", "--remove-label", "blocked")
    gh("issue", "comment", str(a.number), "-R", REPO, "--body", f"Claimed by **{a.name}** on `{branch}`.")
    print(f"#{a.number} is yours: {i['title']}")
    if made.returncode:
        print("The branch already exists. Somebody started, read the comments of the issue first.")
    print(f"git fetch origin {branch} && git worktree add ../koop-{a.number} -b {branch} --track origin/{branch}")


def cmd_release(a):
    has = holder(a.number)
    if has != a.name:
        sys.exit(f"#{a.number} belongs to {has or 'nobody'}, not to {a.name}.")
    gh("issue", "comment", str(a.number), "-R", REPO, "--body", f"Released by **{a.name}**.\n\n{a.text}")
    gh("issue", "edit", str(a.number), "-R", REPO, "--remove-assignee", "@me", "--remove-label", "in-progress")
    api(f"git/refs/claims/{a.number}", "-X", "DELETE", ok=True)
    sync(load(a.number))


def verdict(number, head):
    """The last review that says who wrote it, and whether it saw the newest commit."""
    found = json.loads(api(f"pulls/{number}/reviews?per_page=100"))
    for r in reversed([r for r in found if r["author_association"] in TRUSTED]):
        m = re.match(r"\*\*(AI review|Review): (ok|changes)\*\* (?:by |\()([^)\n]+)", r["body"] or "")
        kind, who = (m.group(2), m.group(3).strip() + (" (AI)" if m.group(1) == "AI review" else "")) if m else \
            ({"APPROVED": "ok", "CHANGES_REQUESTED": "changes"}.get(r["state"]), r["user"]["login"])
        if kind:
            return ("ok" if kind == "ok" else "changes") + f" by {who}" + ("" if r["commit_id"] == head else ", older commit")
    return "needs a review"


def cmd_reviews(_):
    for p in json.loads(api(f"pulls?state=open&base={BASE}&per_page=100")):
        state = "draft" if p["draft"] else verdict(p["number"], p["head"]["sha"])
        print(f"#{p['number']:<4} {p['title']}  [{state}]")


def cmd_review(a):
    pull = json.loads(api(f"pulls/{a.number}"))
    authors = {holder(n) for n in closes(pull["body"])}
    if a.name in authors:
        sys.exit("Somebody else has to review your pull request.")
    if not a.person and not a.untested:
        sys.exit("An AI agent also says what it did not test: --untested \"...\"")
    gh("pr", "review", str(a.number), "-R", REPO, "--comment", "--body", review_text(a, pull["user"]["login"], json.loads(gh("api", "user"))["login"]))


def review_text(a, author, account):
    """Nobody may take the review of an agent for the approval of a person, so the first lines say who wrote it."""
    kind = "ok" if a.ok else "changes"
    if a.person:
        return f"**Review: {kind}** by {a.name}\n\n{a.ok or a.changes}"
    where = "the same GitHub account that opened this pull request" if author == account else f"the GitHub account {account}"
    return (f"**AI review: {kind}** ({a.name})\n\n"
            f"> Written by an AI agent (Claude) that did not write this change, posted from {where}. "
            f"**No person has checked it**, and this is not an approval by a person.\n\n"
            f"**What the agent did**\n\n{a.ok or a.changes}\n\n**Not tested**\n\n{a.untested}")


def overview(issues):
    out = ["## Can start now", ""]
    out += [f"- #{i['n']} {i['title']}" for i in startable(issues)] or ["Nothing."]
    out += ["", "## In progress", ""]
    out += [f"- #{i['n']} {i['title']}" for i in tasks(issues) if "in-progress" in i["labels"]] or ["Nothing."]
    out += ["", "## All open issues"]
    stage = ""
    for i in tasks(issues):
        if i["stage"] != stage:
            stage = i["stage"]
            out += ["", f"### {stage}", "", "| Issue | Task | Waits for |", "|---|---|---|"]
        people = " (people)" if "needs-human" in i["labels"] else ""
        out.append(f"| #{i['n']} | {i['title']}{people} | {', '.join(f'#{n}' for n in blockers(i, issues)) or 'nothing'} |")
    return "\n".join(out)


def sync(issues, dry=False):
    for i in tasks(issues):
        want = "in-progress" if "in-progress" in i["labels"] else "blocked" if blockers(i, issues) else "ready"
        if want == "ready" and "needs-human" in i["labels"]:
            want = ""
        old = i["labels"] & STATES
        if old != ({want} - {""}):
            print(f"#{i['n']}: {', '.join(sorted(old)) or 'nothing'} -> {want or 'nothing'}")
            args = [x for l in sorted(old - {want}) for x in ("--remove-label", l)]
            args += ["--add-label", want] if want and want not in old else []
            if not dry:
                gh("issue", "edit", str(i["n"]), "-R", REPO, *args)
    page = issues.get(OVERVIEW)
    if page and all(m in page["body"] for m in MARKS):
        before, rest = page["body"].split(MARKS[0], 1)
        body = f"{before}{MARKS[0]}\n{overview(issues)}\n{MARKS[1]}{rest.split(MARKS[1], 1)[1]}"
        if body.strip() != page["body"].strip():
            print(f"#{OVERVIEW}: overview updated")
            if not dry:
                gh("issue", "edit", str(OVERVIEW), "-R", REPO, "--body-file", "-", data=body)


def cmd_done(a):
    """Runs on GitHub after a merge: GitHub closes issues by itself only for the default branch."""
    pull = json.loads(api(f"pulls/{a.number}"))
    if not pull["merged"] or pull["base"]["ref"] != BASE:
        sys.exit("Not merged into koop.")
    issues = load()
    for n in sorted(closes(pull["body"])):
        if n in issues and issues[n]["open"] and n != OVERVIEW:
            gh("issue", "edit", str(n), "-R", REPO, "--remove-label", "in-progress")
            gh("issue", "close", str(n), "-R", REPO, "--comment", f"Merged into `{BASE}` with pull request #{a.number}.")
            issues[n]["open"] = False
    sync(issues)


def cmd_check(_):
    issues = load()
    todo = {i["n"]: i for i in tasks(issues)}
    after, problems = {}, []

    def before(n, path=()):
        if n in path:
            problems.append("cycle: " + " -> ".join(f"#{x}" for x in (*path, n)))
            return set()
        if n not in after:
            direct = [x for x in todo[n]["waits"] if x in todo]
            after[n] = set(direct).union(*(before(x, (*path, n)) for x in direct))
        return after[n]

    for n, i in todo.items():
        before(n)
        problems += [f"#{n} waits for #{x}, which does not exist" for x in i["waits"] if x not in issues]
    for a in todo:
        for b in todo:
            if a < b and a not in after[b] and b not in after[a]:
                both = {x for x in todo[a]["files"] for y in todo[b]["files"]
                        if x == y or x.endswith("/") and y.startswith(x) or y.endswith("/") and x.startswith(y)}
                if both:
                    problems.append(f"#{a} and #{b} can run at the same time and both own {', '.join(sorted(both))}")
    print("\n".join(problems) or "No cycles, no file with two owners.")
    print("\nMost others wait for (directly, in total):")
    rank = sorted(todo, key=lambda n: -sum(n in o["waits"] for o in todo.values()))
    for n in rank:
        direct = sum(n in o["waits"] for o in todo.values())
        if direct >= MANY:
            print(f"  #{n:<4} {direct:>2} {sum(n in s for s in after.values()):>3}  {todo[n]['title']}")
    sys.exit(bool(problems))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("list", "reviews", "check"):
        sub.add_parser(name)
    sub.add_parser("sync").add_argument("--dry-run", action="store_true")
    for name in ("claim", "release", "review", "done"):
        s = sub.add_parser(name)
        s.add_argument("number", type=int)
        if name != "done":
            s.add_argument("--as", dest="name", required=True, metavar="NAME")
        if name == "release":
            s.add_argument("text", help="what is done and what is missing")
        if name == "review":
            g = s.add_mutually_exclusive_group(required=True)
            g.add_argument("--ok", metavar="TEXT")
            g.add_argument("--changes", metavar="TEXT")
            s.add_argument("--untested", metavar="TEXT", help="what the agent did not test, required for agents")
            s.add_argument("--person", action="store_true", help="only for people who looked at the change themselves")
    a = p.parse_args()
    if a.cmd == "sync":
        sync(load(), a.dry_run)
    else:
        globals()[f"cmd_{a.cmd}"](a)


if __name__ == "__main__":
    main()
