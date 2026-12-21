# Draws the charts for a year-in-reading page (#393) as inline SVG at build
# time, so they need no JavaScript and appear wherever the HTML does.
#
# Every chart is a single series in the accent colour. Styling lives in
# frontend/styles/_year_in_reading.scss; here the marks only carry classes.
# Each mark has a <title>, which browsers show on hover and screen readers
# announce, and each chart has a table view beside it in the layout.

require "cgi"
require "date"

module YearInReadingCharts
  CELL = 11
  GAP = 2 # the surface gap between touching marks
  LEVEL_NAMES = ["no listening", "a little", "some", "a lot", "the most"].freeze

  module_function

  def h(text) = CGI.escapeHTML(text.to_s)

  # A column chart: one column per value, the tallest labelled with its
  # value. Columns are at most 24px wide, square at the baseline and
  # rounded 4px at the top.
  def columns(values, labels:, title:, unit:, width: 640, height: 150)
    top = 20
    bottom = 22
    plot = height - top - bottom
    band = width.to_f / values.size
    bar = [band - (GAP * 4), 24].min
    max = values.max.to_f
    max = 1 if max.zero?
    peak = values.index(values.max)

    marks = values.each_with_index.map do |v, i|
      x = (i * band) + ((band - bar) / 2)
      bh = (v / max) * plot
      y = top + plot - bh
      label = "#{labels[i]}: #{format_value(v)} #{unit}"
      mark = bh.positive? ? %(<path class="yir-mark" d="#{column_path(x, y, bar, bh)}"><title>#{h label}</title></path>) : ""
      text = %(<text class="yir-axis" x="#{(x + (bar / 2)).round(1)}" y="#{height - 6}" text-anchor="middle">#{h labels[i]}</text>)
      value = i == peak ? %(<text class="yir-value" x="#{(x + (bar / 2)).round(1)}" y="#{(y - 6).round(1)}" text-anchor="middle">#{h format_value(v)}</text>) : ""
      mark + text + value
    end

    svg(width, height, title, %(<line class="yir-baseline" x1="0" x2="#{width}" y1="#{top + plot}" y2="#{top + plot}"/>) + marks.join)
  end

  def column_path(x, y, w, h)
    r = [4, h, w / 2].min
    x2 = x + w
    base = y + h
    format("M%.1f %.1f V%.1f Q%.1f %.1f %.1f %.1f H%.1f Q%.1f %.1f %.1f %.1f V%.1f Z",
           x, base, y + r, x, y, x + r, y, x2 - r, x2, y, x2, y + r, base)
  end

  def format_value(v) = v.is_a?(Float) && v != v.round ? format("%.1f", v) : v.round.to_s

  # A contributions graph: a column per week, Monday at the top, each day
  # shaded by its level. Days before the listening record begins are
  # drawn as outlines, so "not recorded" doesn't read as "no listening".
  def contributions(days, year:, from:, title:)
    first = Date.new(year, 1, 1)
    last = Date.new(year, 12, 31)
    start = first - ((first.wday - 1) % 7) # the Monday on or before 1 January
    recorded_from = Date.parse(from)
    left = 30
    top = 18
    step = CELL + GAP
    weeks = ((last - start).to_i / 7) + 1
    width = left + (weeks * step)
    height = top + (7 * step) + 4

    cells = (first..last).map do |d|
      col = (d - start).to_i / 7
      row = (d.wday - 1) % 7
      x = left + (col * step)
      y = top + (row * step)
      level = days[d.iso8601].to_i
      klass, words = d < recorded_from ? ["yir-cell yir-cell-none", "not recorded"] : ["yir-cell yir-l#{level}", LEVEL_NAMES[level]]
      %(<rect class="#{klass}" x="#{x}" y="#{y}" width="#{CELL}" height="#{CELL}" rx="2"><title>#{h d.strftime("%a %-d %b")}: #{words}</title></rect>)
    end

    months = (1..12).map do |m|
      d = Date.new(year, m, 1)
      x = left + (((d - start).to_i / 7) * step)
      %(<text class="yir-axis" x="#{x}" y="11">#{d.strftime("%b")}</text>)
    end
    weekdays = { 0 => "Mon", 2 => "Wed", 4 => "Fri", 6 => "Sun" }.map do |row, name|
      %(<text class="yir-axis" x="0" y="#{top + (row * step) + CELL - 2}">#{name}</text>)
    end

    svg(width, height, title, (months + weekdays + cells).join)
  end

  # The legend for the contributions graph, as HTML so it wraps.
  def contributions_legend
    swatches = (0..4).map { |l| %(<span class="yir-swatch yir-l#{l}" title="#{h LEVEL_NAMES[l]}"></span>) }.join
    %(<p class="yir-legend">Less #{swatches} More <span class="yir-swatch yir-cell-none"></span> Not recorded</p>)
  end

  # Books in progress on each day, as a stepped line over the year with a
  # light wash beneath, and the busiest day marked.
  # counts has one entry for each day of the year (see the report's
  # in_parallel.by_day).
  def in_progress(counts, year:, title:, width: 640, height: 160)
    first = Date.new(year, 1, 1)
    days = (first..Date.new(year, 12, 31)).to_a
    top = 22
    bottom = 22
    plot = height - top - bottom
    max = [counts.max, 1].max
    x_at = ->(i) { (i * width.to_f / days.size).round(1) }
    y_at = ->(c) { (top + plot - (c * plot.to_f / max)).round(1) }

    line = "M0 #{y_at.(counts.first)} " + counts.each_with_index.map { |c, i| "H#{x_at.(i)} V#{y_at.(c)}" }.join(" ") + " H#{width}"
    area = "M0 #{top + plot} V#{y_at.(counts.first)} " + counts.each_with_index.map { |c, i| "H#{x_at.(i)} V#{y_at.(c)}" }.join(" ") +
           " H#{width} V#{top + plot} Z"
    peak = counts.index(counts.max)
    px = x_at.(peak)
    py = y_at.(counts.max)
    peak_label = "#{counts.max} at once, #{days[peak].strftime("%-d %B")}"
    anchor = px > width * 0.75 ? "end" : "start"

    grid = (1..max).map { |c| %(<line class="yir-grid" x1="0" x2="#{width}" y1="#{y_at.(c)}" y2="#{y_at.(c)}"/><text class="yir-axis" x="0" y="#{y_at.(c) - 3}">#{c}</text>) }
    months = (1..12).map { |m| %(<text class="yir-axis" x="#{x_at.((Date.new(year, m, 1) - first).to_i)}" y="#{height - 6}">#{Date.new(year, m, 1).strftime("%b")}</text>) }
    body = grid.join + months.join +
           %(<path class="yir-wash" d="#{area}"/><path class="yir-line" d="#{line}"/>) +
           %(<circle class="yir-dot" cx="#{px}" cy="#{py}" r="4"><title>#{h peak_label}</title></circle>) +
           %(<text class="yir-value" x="#{px + (anchor == "start" ? 8 : -8)}" y="#{py - 8}" text-anchor="#{anchor}">#{h peak_label}</text>) +
           %(<line class="yir-baseline" x1="0" x2="#{width}" y1="#{top + plot}" y2="#{top + plot}"/>)
    svg(width, height, title, body)
  end

  def svg(width, height, title, body)
    %(<svg class="yir-chart" viewBox="0 0 #{width.round} #{height.round}" role="img" aria-label="#{h title}" ) +
      %(preserveAspectRatio="xMinYMin meet"><title>#{h title}</title>#{body}</svg>)
  end
end
