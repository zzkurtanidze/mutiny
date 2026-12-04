# Prints "cpu% mem% tempC" every 2 seconds. Reads /proc and /sys only.
import glob, sys, time

def cpu_times():
    with open("/proc/stat") as f:
        v = [int(x) for x in f.readline().split()[1:]]
    idle = v[3] + v[4]
    return sum(v), idle

def mem():
    m = {}
    with open("/proc/meminfo") as f:
        for line in f:
            k, val = line.split(":", 1)
            m[k] = int(val.split()[0])
    return round(100 * (1 - m["MemAvailable"] / m["MemTotal"]))

def temp_path():
    for name in glob.glob("/sys/class/hwmon/hwmon*/name"):
        with open(name) as f:
            if f.read().strip() in ("coretemp", "k10temp", "zenpower"):
                d = name.rsplit("/", 1)[0]
                p = d + "/temp1_input"
                return p
    zones = sorted(glob.glob("/sys/class/thermal/thermal_zone*/temp"))
    return zones[0] if zones else None

tp = temp_path()
prev = cpu_times()
while True:
    time.sleep(2)
    cur = cpu_times()
    dt, di = cur[0] - prev[0], cur[1] - prev[1]
    prev = cur
    c = round(100 * (1 - di / dt)) if dt > 0 else 0
    t = -1
    if tp:
        try:
            with open(tp) as f:
                t = round(int(f.read()) / 1000)
        except OSError:
            pass
    print(c, mem(), t, flush=True)
