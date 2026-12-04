#!/usr/bin/env python3
"""List the TCP ports your own apps are listening on, as JSON for the bar.

Shows dev servers, databases and Docker containers; hides system services
(DNS, printing), desktop apps' private ports and the ephemeral range.
"""
import json, os, re, subprocess

HOME = os.path.expanduser("~")
EPHEMERAL = 32768
# Desktop apps that open private ports for themselves; not "your apps".
IGNORE = {
    "orca-ide", "orca-agents", "claude", "opencode", "DesktopEditors", "helium",
    "chromium", "chrome", "firefox", "spotify", "slack", "Telegram", "obsidian",
    "code", "cursor", "steam", "kdeconnectd", "syncthing", "cupsd", "systemd-resolve",
    "quickshell", "qs", "dropbox", "superwhisper", "Discord", "electron",
}

# (pattern in the command line, label) — first match wins.
KINDS = [
    (r"\bvite\b", "Vite"), (r"\bnext\b.*\b(dev|start)\b|next-server|next/dist", "Next.js"),
    (r"\bnuxt\b", "Nuxt"), (r"\bastro\b", "Astro"), (r"\bremix\b", "Remix"),
    (r"\bstorybook\b", "Storybook"), (r"webpack", "Webpack"), (r"\bexpo\b", "Expo"),
    (r"@nestjs|nest start", "NestJS"), (r"\bsvelte-kit\b|sveltekit", "SvelteKit"),
    (r"\bangular|ng serve", "Angular"), (r"\bwrangler\b", "Wrangler"),
    (r"manage\.py\s+runserver", "Django"), (r"\buvicorn\b", "Uvicorn"),
    (r"\bgunicorn\b", "Gunicorn"), (r"\bflask\b", "Flask"), (r"\bfastapi\b", "FastAPI"),
    (r"\bstreamlit\b", "Streamlit"), (r"jupyter", "Jupyter"), (r"http\.server", "Python http"),
    (r"\brails\b|\bpuma\b", "Rails"), (r"\bphp\b.*-S\b|artisan serve", "PHP"),
    (r"\bpostgres\b|postmaster", "PostgreSQL"), (r"\bredis-server\b", "Redis"),
    (r"\bmysqld\b|mariadbd", "MySQL"), (r"\bmongod\b", "MongoDB"),
    (r"\bollama\b", "Ollama"), (r"\bcaddy\b", "Caddy"), (r"\bnginx\b", "nginx"),
    (r"\bbun\b", "Bun"), (r"\bdeno\b", "Deno"), (r"\bnode\b", "Node"),
    (r"python", "Python"), (r"\bruby\b", "Ruby"), (r"\bjava\b", "Java"),
    (r"\bdotnet\b", "dotnet"), (r"\bgo\b|/go-build", "Go"),
]


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read()
    except OSError:
        return b""


def project_for(cwd):
    """Short project name from a working folder: the git/package root's name."""
    if not cwd or cwd == "/" or cwd == HOME:
        return ""
    d = cwd
    while d.startswith(HOME) and d != HOME:
        if any(os.path.exists(os.path.join(d, m)) for m in (".git", "package.json", "pyproject.toml", "Gemfile", "go.mod", "Cargo.toml", "manage.py")):
            return os.path.basename(d)
        d = os.path.dirname(d)
    return os.path.basename(cwd)


def short_path(p):
    return "~" + p[len(HOME):] if p.startswith(HOME) else p


def listeners():
    out = subprocess.run(["ss", "-Htlnp"], capture_output=True, text=True, timeout=5).stdout
    rows = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) < 5:
            continue
        local = parts[3]
        addr, _, port = local.rpartition(":")
        if not port.isdigit():
            continue
        port = int(port)
        m = re.search(r'\("([^"]+)",pid=(\d+)', line)
        if not m or port >= EPHEMERAL:
            continue
        name, pid = m.group(1), int(m.group(2))
        addr = addr.strip("[]").split("%")[0]
        public = addr in ("0.0.0.0", "::", "*")
        key = port
        if key in rows:  # same port on IPv4 and IPv6
            rows[key]["public"] = rows[key]["public"] or public
            continue
        rows[key] = {"port": port, "pid": pid, "proc": name, "public": public}
    return rows


def describe(row):
    pid = row["pid"]
    cmd = read(f"/proc/{pid}/cmdline").replace(b"\0", b" ").decode(errors="replace").strip()
    exe = os.path.basename(os.readlink(f"/proc/{pid}/exe")) if os.path.exists(f"/proc/{pid}/exe") else ""
    try:
        cwd = os.readlink(f"/proc/{pid}/cwd")
    except OSError:
        cwd = ""
    base = row["proc"].split("-")[0]
    if row["proc"] in IGNORE or base in IGNORE or exe in IGNORE:
        return None
    if "/tmp/.mount_" in cmd or ".AppImage" in cmd:  # AppImage apps
        return None
    kind = next((label for pat, label in KINDS if re.search(pat, cmd, re.I)), row["proc"])
    return {
        "port": row["port"],
        "pid": pid,
        "kind": kind,
        "project": project_for(cwd) or row["proc"],
        "path": short_path(cwd),
        "command": cmd.replace(HOME, "~")[:160],
        "public": row["public"],
        "docker": False,
    }


def docker_ports():
    try:
        out = subprocess.run(["docker", "ps", "--format", "{{.Names}}\t{{.Image}}\t{{.Ports}}"],
                             capture_output=True, text=True, timeout=4).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    items, seen = [], set()
    for line in out.splitlines():
        name, image, ports = (line.split("\t") + ["", ""])[:3]
        for host, port, inner in re.findall(r"([\d.:\[\]]*?):(\d+)->(\d+)/tcp", ports):
            if port in seen:
                continue
            seen.add(port)
            img = image.split("/")[-1].split(":")[0]
            kind = next((label for pat, label in KINDS if re.search(pat, img, re.I)), img)
            items.append({
                "port": int(port), "pid": 0, "kind": kind, "project": name,
                "path": image, "command": f"docker · {image} · container port {inner}",
                "public": not host.startswith("127."), "docker": True,
            })
    return items


def main():
    items = {}
    for row in listeners().values():
        d = describe(row)
        if d:
            items[d["port"]] = d
    for d in docker_ports():
        items.setdefault(d["port"], d)
    print(json.dumps(sorted(items.values(), key=lambda i: i["port"])))


if __name__ == "__main__":
    main()
