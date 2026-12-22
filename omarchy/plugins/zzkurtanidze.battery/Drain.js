// What the draining warning says. Pure functions over a UPower device.

function percent(device) {
  if (!device || !device.isPresent) return -1
  return Math.round(Number(device.percentage || 0) * 100)
}

// The battery's own state, not "on battery": a charger too weak for the load
// leaves the machine on mains while the battery still empties.
function draining(device, dischargingState) {
  return !!(device && device.isPresent && device.state === dischargingState)
}

function glyph(level) {
  var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
  return icons[Math.max(0, Math.min(10, Math.round(level / 10)))]
}

// UPower takes a minute to work out its own estimate after the plug comes
// out, so until then divide what is left by what is being drawn.
function secondsLeft(device) {
  var known = Number((device && device.timeToEmpty) || 0)
  if (known > 0) return known
  var rate = Number((device && device.changeRate) || 0)
  var energy = Number((device && device.energy) || 0)
  return rate > 0.2 && energy > 0 ? energy / rate * 3600 : 0
}

function duration(seconds) {
  var minutes = Math.round(Number(seconds || 0) / 60)
  if (!(minutes > 0) || minutes >= 40 * 60) return ""
  if (minutes < 60) return minutes + " min"
  return minutes % 60 ? Math.floor(minutes / 60) + " h " + minutes % 60 + " min" : minutes / 60 + " h"
}

function body(device, pluggedIn) {
  var parts = []
  var level = percent(device)
  if (level >= 0) parts.push(level + "%")
  var left = duration(secondsLeft(device))
  if (left) parts.push(left + " left")
  if (pluggedIn) parts.push("the charger is not keeping up")
  return parts.join(" · ")
}

if (typeof module !== "undefined") {
  module.exports = { percent: percent, draining: draining, glyph: glyph, secondsLeft: secondsLeft, duration: duration, body: body }
}
