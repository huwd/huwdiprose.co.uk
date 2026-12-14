// /style/: show each colour token's value and its WCAG 2.2 contrast
// against the paper, updated when the reader's theme changes.

const root = document.documentElement

// WCAG 2.2 contrast from two hex colours
const luminance = (hex) => {
  const digits = hex.replace("#", "").trim()
  const full = digits.length === 3 ? [...digits].map((c) => c + c).join("") : digits
  const channels = [0, 2, 4].map((i) => parseInt(full.slice(i, i + 2), 16) / 255)
  const [r, g, b] = channels.map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4))
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

const contrast = (a, b) => {
  const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x)
  return (light + 0.05) / (dark + 0.05)
}

// Resolve a token to its hex value by following var() references
const tokenValue = (name, depth = 0) => {
  const value = getComputedStyle(root).getPropertyValue(name).trim()
  const reference = value.match(/^var\((--[\w-]+)\)$/)
  if (reference && depth < 5) return tokenValue(reference[1], depth + 1)
  return value
}

const updateContrast = () => {
  document.querySelectorAll("[data-contrast]").forEach((element) => {
    const [foreground, background = "--paper"] = element.dataset.contrast.split(" ")
    const fg = tokenValue(foreground)
    const bg = tokenValue(background)
    if (!/^#[0-9a-f]{3,6}$/i.test(fg) || !/^#[0-9a-f]{3,6}$/i.test(bg)) {
      element.textContent = fg
      return
    }
    const ratio = contrast(fg, bg)
    const verdict = ratio >= 4.5 ? "text" : ratio >= 3 ? "non-text only" : "fails"
    element.textContent = `${fg} · ${ratio.toFixed(2)}:1 · ${verdict}`
  })
}

const init = () => {
  if (!document.querySelector("[data-contrast]")) return
  updateContrast()
  window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", updateContrast)
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", init)
} else {
  init()
}
