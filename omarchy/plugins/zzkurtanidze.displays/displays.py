#!/usr/bin/env python3
"""Backend for the Displays app.

  displays.py state          -> JSON of monitors, brightness, night light
  displays.py apply '<json>' -> apply a monitor rule live and save it

Saved rules live in a managed block at the end of ~/.config/hypr/monitors.lua,
so they load on every login and win over the lines above them.
"""
import json, os, re, subprocess, sys

HOME = os.path.expanduser("~")
RULES = os.path.join(HOME, ".local/state/zzdisplays-rules.json")
MONITORS_LUA = os.path.join(HOME, ".config/hypr/monitors.lua")
BEGIN = "-- displays app: begin (written by the Displays app; edit there)"
END = "-- displays app: end"
ORDER = ["output", "mode", "position", "scale", "transform", "vrr", "mirror", "disabled"]


def run(*args):
    return subprocess.run(args, capture_output=True, text=True)


def load_rules():
    try:
        with open(RULES) as f:
            return json.load(f)
    except Exception:
        return {}


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    return '"' + str(v).replace("\\", "\\\\").replace('"', '\\"') + '"'


def lua_rule(rule, live=False):
    parts = []
    for k in ORDER:
        if k not in rule:
            continue
        v = rule[k]
        if k == "mirror" and not v:
            if not live:
                continue
            v = ""
        if k == "disabled" and not v and not live:
            continue
        parts.append(f"{k} = {lua_value(v)}")
    return "hl.monitor({ " + ", ".join(parts) + " })"


def write_block(rules):
    with open(MONITORS_LUA) as f:
        text = f.read()
    text = re.sub(r"\n*" + re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "\n", text, flags=re.S)
    text = text.rstrip("\n") + "\n"
    if rules:
        lines = [lua_rule(rules[k]) for k in sorted(rules)]
        text += "\n" + BEGIN + "\n" + "\n".join(lines) + "\n" + END + "\n"
    tmp = MONITORS_LUA + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, MONITORS_LUA)


def state():
    try:
        mons = json.loads(run("hyprctl", "monitors", "all", "-j").stdout or "[]")
    except Exception:
        mons = []
    out = []
    for m in mons:
        modes = []
        for s in m.get("availableModes", []):
            mm = re.match(r"(\d+)x(\d+)@([\d.]+)Hz", s)
            if mm:
                modes.append({"w": int(mm[1]), "h": int(mm[2]), "hz": float(mm[3])})
        out.append({
            "name": m.get("name", ""),
            "description": m.get("description", ""),
            "model": m.get("model", ""),
            "width": m.get("width", 0), "height": m.get("height", 0),
            "refresh": m.get("refreshRate", 0),
            "x": m.get("x", 0), "y": m.get("y", 0),
            "scale": m.get("scale", 1), "transform": m.get("transform", 0),
            "disabled": bool(m.get("disabled", False)),
            "vrr": bool(m.get("vrr", False)),
            "mirrorOf": m.get("mirrorOf", "none"),
            "focused": bool(m.get("focused", False)),
            "internal": m.get("name", "").startswith(("eDP", "LVDS", "DSI")),
            "modes": modes,
        })
    bright = None
    b = run("brightnessctl", "-m").stdout.strip().split(",")
    if len(b) >= 4 and b[3].endswith("%"):
        bright = int(b[3][:-1])
    night = False
    try:
        night = json.loads(run("omarchy-toggle-nightlight", "--status").stdout or "{}").get("enabled", False)
    except Exception:
        pass
    print(json.dumps({"monitors": out, "brightness": bright, "night": night, "rules": load_rules()}))


def apply(rule):
    name = rule["output"]
    r = run("hyprctl", "eval", lua_rule(rule, live=True))
    if r.returncode != 0 or "ok" not in r.stdout:
        print(json.dumps({"ok": False, "error": (r.stdout + r.stderr).strip()}))
        return
    rules = load_rules()
    rules[name] = rule
    os.makedirs(os.path.dirname(RULES), exist_ok=True)
    with open(RULES, "w") as f:
        json.dump(rules, f, indent=2)
    write_block(rules)
    print(json.dumps({"ok": True}))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "state"
    if cmd == "state":
        state()
    elif cmd == "apply":
        apply(json.loads(sys.argv[2]))
