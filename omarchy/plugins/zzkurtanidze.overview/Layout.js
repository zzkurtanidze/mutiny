.pragma library

// Where the pictures go and how the keys move between them. Nothing here knows about
// the shell, so it can be run on its own.

// How many rows. One more row is only worth it when the pictures come out a fifth bigger,
// and never once they are comfortably big already: three workspaces sit in one row rather
// than as two and a lonely third.
function fit(n, area, tileW, tileH, gap, label, cap) {
  var best = null
  for (var r = 1; r <= n; r++) {
    var c = Math.ceil(n / r)
    var k = Math.min((area.w - (c - 1) * gap) / c / tileW, ((area.h - r * label - (r - 1) * gap) / r) / tileH, cap)
    if (!best || k > best.k * 1.2) best = { rows: r, k: k }
    if (best.k >= 0.28) break
  }
  best.k = Math.max(best.k, 0.02)
  return best
}

// One rectangle per workspace, inside `area`. Rows are as even as they can be (seven are
// four and three), each one centered.
function slots(n, area, tileW, tileH, gap, label, cap) {
  var out = []
  if (n < 1 || tileW <= 0 || tileH <= 0) return out
  var b = fit(n, area, tileW, tileH, gap, label, cap), w = tileW * b.k, h = tileH * b.k
  var top = area.y + (area.h - (b.rows * (h + label) + (b.rows - 1) * gap)) / 2
  var base = Math.floor(n / b.rows), extra = n % b.rows
  for (var row = 0; row < b.rows; row++) {
    var inRow = base + (row < extra ? 1 : 0)
    var left = area.x + (area.w - (inRow * w + (inRow - 1) * gap)) / 2
    for (var col = 0; col < inRow; col++) {
      out.push({
        x: Math.round(left + col * (w + gap)),
        y: Math.round(top + row * (h + label + gap)),
        w: Math.round(w), h: Math.round(h), row: row
      })
    }
  }
  return out
}

// Left and right go through the pictures in order. Up and down go to the nearest one in
// the row above or below, and stay put when there is no such row.
function move(slots, index, dx, dy) {
  if (index < 0 || index >= slots.length) return slots.length ? 0 : -1
  if (dx) return Math.max(0, Math.min(slots.length - 1, index + dx))
  var from = slots[index], to = index, near = Infinity
  for (var i = 0; i < slots.length; i++) {
    var d = Math.abs(slots[i].x + slots[i].w / 2 - from.x - from.w / 2)
    if (slots[i].row === from.row + dy && d < near) { near = d; to = i }
  }
  return to
}

// Every monitor has workspaces 1-10 of its own, numbered by Hyprland in blocks of ten.
function slot(id) { return ((id - 1) % 10 + 10) % 10 + 1 }
function label(id) { var s = slot(id); return s === 10 ? "0" : String(s) }
