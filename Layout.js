.pragma library

function finiteNumber(value) {
  return typeof value === "number" && isFinite(value)
}

// Parses `hyprctl cursorpos -j`: the pointer in Hyprland layout coordinates.
function parseCursor(raw) {
  var data
  try {
    data = JSON.parse(String(raw || ""))
  } catch (e) {
    return null
  }
  if (!data || !finiteNumber(data.x) || !finiteNumber(data.y)) return null
  return { x: data.x, y: data.y }
}

function clamp(value, low, high) {
  return Math.max(low, Math.min(value, high))
}

// Places the card so that `anchor`, a point inside the card, sits under `cursor`, keeping the
// card `margin` inside `area`. A cursor outside the area, or none at all, centres the card.
function cardOrigin(cursor, anchor, card, area, margin) {
  var centred = { x: Math.round((area.width - card.width) / 2), y: Math.round((area.height - card.height) / 2) }
  if (!cursor || cursor.x < 0 || cursor.y < 0 || cursor.x >= area.width || cursor.y >= area.height) return centred

  var maxX = area.width - card.width - margin
  var maxY = area.height - card.height - margin
  return {
    x: maxX < margin ? centred.x : Math.round(clamp(cursor.x - anchor.x, margin, maxX)),
    y: maxY < margin ? centred.y : Math.round(clamp(cursor.y - anchor.y, margin, maxY))
  }
}

function parseSettings(raw) {
  var data
  try {
    data = JSON.parse(String(raw || ""))
  } catch (e) {
    data = null
  }
  return { keepOpen: !!data && typeof data === "object" && data.keepOpen === true }
}

function serializeSettings(settings) {
  return JSON.stringify({ keepOpen: settings.keepOpen === true }, null, 2) + "\n"
}

if (typeof module !== "undefined") {
  module.exports = {
    parseCursor: parseCursor,
    cardOrigin: cardOrigin,
    parseSettings: parseSettings,
    serializeSettings: serializeSettings
  }
}
