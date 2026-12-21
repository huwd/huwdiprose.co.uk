# Draws the charts for a year-in-reading page (#393) at build time, so they
# appear wherever the HTML does.
#
# - Bar charts are HTML lists: each bar's height is a CSS custom property,
#   and the labels are real text, so they stay at the site's size at any
#   width or zoom, and read as a list of values to a screen reader.
# - The contributions graph is SVG, scrolled sideways on a narrow screen.
# - The books-in-progress line is SVG stretched to the plot, with its
#   labels in HTML over it.
#
# Every chart is a single series in the accent colour; styling lives in
# frontend/styles/_year_in_reading.scss. Each mark carries its value in
# data-tip for frontend/javascript/year_in_reading.js, which shows it on
# hover, tap and arrow keys. Without the script, each mark keeps a native
# title instead. Each chart also has a table view beside it in the layout.

require "cgi"
require "date"

module YearInReadingCharts
  CELL = 9
  GAP = 2 # the surface gap between touching marks
  LEVEL_NAMES = ["no listening", "a little", "some", "a lot", "the most"].freeze

  module_function

  def h(text) = CGI.escapeHTML(text.to_s)

  def format_value(v) = v.is_a?(Float) && v != v.round ? format("%.1f", v) : v.round.to_s

  # A bar chart as a list, one item per value, with the tallest labelled.
  def columns(values, labels:, title:, unit:)
    max = values.max.to_f
    max = 1 if max.zero?
    peak = values.index(values.max)

    items = values.each_with_index.map do |v, i|
      tip = "#{labels[i]}: #{format_value(v)} #{unit}"
      value = i == peak ? %(<span class="yir-bar-value" aria-hidden="true">#{h format_value(v)}</span>) : ""
      bar = v.positive? ? %(<span class="yir-bar" style="--v: #{(v / max).round(4)}"></span>) : ""
      %(<li class="yir-tip-target" data-tip="#{h tip}" title="#{h tip}">) +
        %(<span class="yir-bar-track">#{value}#{bar}</span>) +
        %(<span class="yir-bar-label" aria-hidden="true">#{h labels[i]}</span>) +
        %(<span class="visually-hidden">#{h tip}</span></li>)
    end

    dense = values.size > 8 ? " yir-bars-dense" : ""
    %(<ol class="yir-bars#{dense} yir-interactive" aria-label="#{h title}" style="--n: #{values.size}">#{items.join}</ol>)
  end

  # A contributions graph: a column per week, Monday at the top, each day
  # shaded by its level. Days before the listening record begins are
  # drawn as outlines, so "not recorded" doesn't read as "no listening".
  def contributions(days, year:, from:, title:)
    first = Date.new(year, 1, 1)
    last = Date.new(year, 12, 31)
    start = first - ((first.wday - 1) % 7) # the Monday on or before 1 January
    recorded_from = Date.parse(from)
    left = 30
    top = 20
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
      tip = "#{d.strftime("%a %-d %b")}: #{words}"
      %(<rect class="#{klass} yir-tip-target" data-tip="#{h tip}" x="#{x}" y="#{y}" width="#{CELL}" height="#{CELL}" rx="2"><title>#{h tip}</title></rect>)
    end

    months = (1..12).map do |m|
      d = Date.new(year, m, 1)
      x = left + (((d - start).to_i / 7) * step)
      %(<text class="yir-axis" x="#{x}" y="13">#{d.strftime("%b")}</text>)
    end
    weekdays = { 0 => "Mon", 2 => "Wed", 4 => "Fri", 6 => "Sun" }.map do |row, name|
      %(<text class="yir-axis" x="0" y="#{top + (row * step) + CELL}">#{name}</text>)
    end

    # data-step: the arrow keys move a day up and down, a week across.
    %(<svg class="yir-chart yir-days yir-interactive" data-step="7" viewBox="0 0 #{width} #{height}" role="img" aria-label="#{h title}" ) +
      %(preserveAspectRatio="xMinYMin meet"><title>#{h title}</title>#{(months + weekdays + cells).join}</svg>)
  end

  # The legend for the contributions graph, as HTML so it wraps.
  def contributions_legend
    swatches = (0..4).map { |l| %(<span class="yir-swatch yir-l#{l}" title="#{h LEVEL_NAMES[l]}"></span>) }.join
    %(<p class="yir-legend">Less #{swatches} More <span class="yir-swatch yir-cell-none"></span> Not recorded</p>)
  end

  # Books in progress on each day, as a stepped line over the year with a
  # light wash beneath, and the busiest day marked. counts has one entry
  # for each day of the year (see the report's in_parallel.by_day).
  #
  # The SVG uses a viewBox of one unit per day by 100, stretched to the
  # plot; its strokes don't scale, and everything with text is HTML
  # placed by percentages over it.
  def in_progress(counts, year:, title:)
    first = Date.new(year, 1, 1)
    n = counts.size
    max = [counts.max, 1].max
    x_pct = ->(i) { (i * 100.0 / n).round(3) }
    y_pct = ->(c) { (100 - (c * 100.0 / max)).round(3) }

    steps = counts.each_with_index.map { |c, i| "H#{i} V#{y_pct.(c)}" }.join(" ")
    line = "M0 #{y_pct.(counts.first)} #{steps} H#{n}"
    area = "M0 100 V#{y_pct.(counts.first)} #{steps} H#{n} V100 Z"
    grid = (1..max).map { |c| %(<path class="yir-trend-grid" d="M0 #{y_pct.(c)} H#{n}"/>) }.join

    peak = counts.index(counts.max)
    peak_label = "#{counts.max} at once, #{(first + peak).strftime("%-d %B")}"
    peak_x = x_pct.(peak + 0.5)
    flip = peak_x > 60 ? " yir-trend-peak-end" : ""

    y_labels = (1..max).map { |c| %(<span class="yir-trend-y" style="top: #{y_pct.(c)}%">#{c}</span>) }.join
    months = (1..12).map do |m|
      d = Date.new(year, m, 1)
      %(<span style="left: #{x_pct.((d - first).to_i)}%">#{d.strftime("%b")}</span>)
    end

    %(<div class="yir-trend yir-interactive" role="img" aria-label="#{h title}" data-start="#{first.iso8601}" data-max="#{max}" data-counts="#{counts.join(",")}">) +
      %(<div class="yir-trend-plot">) +
      %(<svg viewBox="0 0 #{n} 100" preserveAspectRatio="none" aria-hidden="true">#{grid}) +
      %(<path class="yir-trend-wash" d="#{area}"/><path class="yir-trend-line" d="#{line}"/><path class="yir-trend-base" d="M0 100 H#{n}"/></svg>) +
      y_labels +
      %(<span class="yir-trend-dot" style="left: #{peak_x}%; top: #{y_pct.(counts.max)}%"></span>) +
      %(<span class="yir-trend-peak#{flip}" style="left: #{peak_x}%; top: #{y_pct.(counts.max)}%">#{h peak_label}</span>) +
      %(<span class="yir-trend-cursor"></span><span class="yir-trend-marker"></span>) +
      %(</div><div class="yir-trend-months" aria-hidden="true">#{months.join}</div></div>)
  end
end
