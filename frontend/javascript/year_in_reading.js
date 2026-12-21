// The year-in-reading charts (#393): show each value on hover, tap and
// keyboard. The charts are drawn at build time; without this script each
// mark keeps a native title instead.
//
// Each chart is one tab stop. Arrow keys move through its values, and a
// live region reads each one out. Marks carry their text in data-tip.

const init = (charts) => {
  const tip = document.createElement("div")
  tip.className = "yir-tip"
  tip.hidden = true
  const live = document.createElement("div")
  live.className = "visually-hidden"
  live.setAttribute("aria-live", "polite")
  document.body.append(tip, live)

  const show = (text, x, y) => {
    tip.textContent = text
    tip.hidden = false
    const { width, height } = tip.getBoundingClientRect()
    const left = Math.max(8, Math.min(x - width / 2, window.innerWidth - width - 8))
    const top = y - height - 10 < 8 ? y + 14 : y - height - 10
    tip.style.left = `${left}px`
    tip.style.top = `${top}px`
  }

  const clamp = (i, n) => Math.max(0, Math.min(n - 1, i))

  // A chart of separate marks: bars or the days of the contributions graph
  const marks = (chart) => {
    const items = [...chart.querySelectorAll(".yir-tip-target")]
    items.forEach((m) => {
      m.removeAttribute("title")
      m.querySelector(":scope > title")?.remove()
    })
    const step = Number(chart.dataset.step || 0)
    const moves = step
      ? { ArrowRight: step, ArrowLeft: -step, ArrowDown: 1, ArrowUp: -1 }
      : { ArrowRight: 1, ArrowLeft: -1 }
    let current = -1

    const at = (i) => {
      current = i
      items.forEach((m, j) => m.classList.toggle("is-current", j === i))
      chart.classList.add("is-active")
      const target = items[i].querySelector(".yir-bar, .yir-bar-track") || items[i]
      const r = target.getBoundingClientRect()
      show(items[i].dataset.tip, r.left + r.width / 2, r.top)
    }

    return {
      at,
      moves,
      count: items.length,
      current: () => current,
      label: (i) => items[i].dataset.tip,
      clear: () => items.forEach((m) => m.classList.remove("is-current")),
      pointer: (e) => {
        const m = e.target.closest(".yir-tip-target")
        if (m && chart.contains(m)) at(items.indexOf(m))
      },
    }
  }

  // The books-in-progress line: a value for every day of the year
  const trend = (chart) => {
    const counts = chart.dataset.counts.split(",").map(Number)
    const max = Number(chart.dataset.max)
    const start = new Date(`${chart.dataset.start}T00:00:00`)
    const plot = chart.querySelector(".yir-trend-plot")
    const cursor = chart.querySelector(".yir-trend-cursor")
    const marker = chart.querySelector(".yir-trend-marker")
    const day = new Intl.DateTimeFormat("en-GB", { weekday: "short", day: "numeric", month: "short" })
    let current = -1

    const label = (i) => {
      const d = new Date(start)
      d.setDate(d.getDate() + i)
      return `${day.format(d)}: ${counts[i]} book${counts[i] === 1 ? "" : "s"} in progress`
    }

    const at = (i) => {
      current = i
      const x = (i + 0.5) / counts.length
      const y = 1 - counts[i] / max
      cursor.style.left = marker.style.left = `${x * 100}%`
      marker.style.top = `${y * 100}%`
      chart.classList.add("is-active")
      const r = plot.getBoundingClientRect()
      show(label(i), r.left + x * r.width, r.top + y * r.height)
    }

    return {
      at,
      label,
      moves: { ArrowRight: 1, ArrowLeft: -1 },
      count: counts.length,
      current: () => current,
      clear: () => {},
      pointer: (e) => {
        const r = plot.getBoundingClientRect()
        if (e.clientX < r.left || e.clientX > r.right) return
        at(clamp(Math.floor(((e.clientX - r.left) / r.width) * counts.length), counts.length))
      },
    }
  }

  const all = []

  charts.forEach((chart) => {
    const c = chart.classList.contains("yir-trend") ? trend(chart) : marks(chart)
    const off = () => {
      tip.hidden = true
      chart.classList.remove("is-active")
      c.clear()
    }
    all.push(off)

    chart.tabIndex = 0
    chart.addEventListener("pointermove", c.pointer)
    chart.addEventListener("pointerdown", c.pointer)
    chart.addEventListener("pointerleave", (e) => e.pointerType === "mouse" && off())
    chart.addEventListener("focus", () => {
      const i = Math.max(0, c.current())
      c.at(i)
      live.textContent = c.label(i)
    })
    chart.addEventListener("blur", off)
    chart.addEventListener("keydown", (e) => {
      let i = c.current()
      if (e.key in c.moves) i += c.moves[e.key] * (e.shiftKey && !chart.dataset.step ? 7 : 1)
      else if (e.key === "Home") i = 0
      else if (e.key === "End") i = c.count - 1
      else if (e.key === "Escape") return off()
      else return
      e.preventDefault()
      i = clamp(i, c.count)
      c.at(i)
      live.textContent = c.label(i)
    })
  })

  // A tap elsewhere, or scrolling, puts the tooltip away
  document.addEventListener("pointerdown", (e) => {
    if (!e.target.closest(".yir-interactive")) all.forEach((off) => off())
  })
  window.addEventListener("scroll", () => all.forEach((off) => off()), { passive: true })
}

const charts = document.querySelectorAll(".yir-interactive")
if (charts.length) init(charts)
