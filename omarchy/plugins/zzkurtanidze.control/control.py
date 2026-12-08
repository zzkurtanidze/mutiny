#!/usr/bin/python3 -I
"""control.py            print the state as json
control.py set NAME VALUE   change one thing (on/off, 0-100, or a power profile)"""
import glob, json, os, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

FLING = os.path.expanduser("~/.local/bin/fling")


def run(*c):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=3, stdin=subprocess.DEVNULL).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def wifi():
    if run("nmcli", "-t", "-f", "WIFI", "g") != "enabled":
        return {"on": False, "text": "off"}
    for line in run("nmcli", "-t", "-e", "no", "-f", "TYPE,STATE,CONNECTION", "d").splitlines():
        kind, state, name = (line.split(":", 2) + ["", ""])[:3]
        if kind == "wifi":
            return {"on": True, "text": name if state == "connected" else "connecting" if state.startswith("connecting") else "not connected"}
    return {"on": True, "text": "not connected"}


def bluetooth():
    if "Powered: yes" not in run("bluetoothctl", "show"):
        return {"on": False, "text": "off"}
    names = [l.split(" ", 2)[2] for l in run("bluetoothctl", "devices", "Connected").splitlines() if l.startswith("Device ") and l.count(" ") >= 2]
    return {"on": True, "text": ", ".join(names) or "nothing connected"}


def fling():
    if not os.path.exists(FLING):
        return None  # not on this computer: the list leaves the row out
    try:
        s = json.load(open(os.path.expanduser("~/.cache/fling/status.json")))
    except (OSError, ValueError):
        s = {}
    if abs(time.time() - float(s.get("time") or 0)) > 8 or s.get("phase") not in ("live", "connecting"):
        return {"on": False, "text": "off"}
    ping = int(s.get("ping") or 0)
    return {"on": True, "text": "connecting" if s["phase"] != "live" else f"on the tv, {ping} ms" if ping else "on the tv"}


def sound():
    t = run("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@")
    m = re.search(r"[\d.]+", t)
    return {"value": round(float(m[0]) * 100) if m else 0, "on": "MUTED" not in t}


def brightness():
    m = re.search(r",(\d+)%,", run("brightnessctl", "-m", "-c", "backlight"))
    return {"value": int(m[1]) if m else 0, "on": True}


def night():
    try:
        return {"on": json.loads(run("omarchy-toggle-nightlight", "--status"))["enabled"]}
    except (ValueError, KeyError):
        return {"on": False}


def quiet():
    return {"on": run("omarchy-shell", "notifications", "isDnd") == "on"}


def battery():
    out = {"on": False, "value": 0, "text": "", "profile": run("powerprofilesctl", "get")}
    for d in glob.glob("/sys/class/power_supply/BAT*"):
        def read(n):
            try:
                return open(f"{d}/{n}").read().strip()
            except OSError:
                return ""
        num = lambda *names: next((float(v) for v in map(read, names) if v.lstrip("-").isdigit()), 0)
        status, now, full, rate = read("status"), num("energy_now", "charge_now"), num("energy_full", "charge_full"), abs(num("power_now", "current_now"))
        out.update(on=True, value=int(num("capacity")))
        hours = (now if status == "Discharging" else full - now) / rate if rate else 0
        left = f"{int(hours)} h {int(hours % 1 * 60)} min" if 0 < hours < 40 else ""
        out["text"] = (f"{left} left" if left else "") if status == "Discharging" else (f"full in {left}" if left else "charging") if status == "Charging" else "plugged in"
        break
    return out


STATE = dict(wifi=wifi, bluetooth=bluetooth, fling=fling, sound=sound, brightness=brightness, night=night, quiet=quiet, battery=battery)


def change(name, value):
    on = value == "on"
    if name in ("sound", "brightness") and value.isdigit():
        n = min(int(value), 100)
        if name == "sound":
            run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0")
            run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{n}%")
        else:
            run("brightnessctl", "-q", "-c", "backlight", "set", f"{max(n, 1)}%")
    elif name == "sound":
        run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0" if on else "1")
    elif name == "wifi":
        run("nmcli", "radio", "wifi", value)
    elif name == "bluetooth":
        if on:
            run("rfkill", "unblock", "bluetooth")
        run("bluetoothctl", "power", value)
    elif name == "fling" and os.path.exists(FLING) and fling()["on"] != on:
        subprocess.Popen([FLING, "go" if on else "stop"], start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif name == "night" and night()["on"] != on:
        run("omarchy-toggle-nightlight")
    elif name == "quiet" and quiet()["on"] != on:
        run("omarchy-toggle-notification-silencing")
    elif name == "battery" and value in ("power-saver", "balanced", "performance"):
        run("powerprofilesctl", "set", value)


if len(sys.argv) == 4 and sys.argv[1] == "set":
    change(sys.argv[2], sys.argv[3])
else:
    with ThreadPoolExecutor(8) as pool:
        jobs = {k: pool.submit(f) for k, f in STATE.items()}
        print(json.dumps({k: j.result() for k, j in jobs.items()}))
