# The blocks a year-in-reading page (#393) can place between its paragraphs,
# each drawn from the year's report in src/_data/year_in_reading/YEAR.json.
#
# A page calls them from its markdown as <%= wrapped :name %>; NAMES lists
# them. Each is a figure with its chart and a table view, on lines of their
# own with no blank lines, so the markdown passes them through unchanged.
# Listening inserts are empty for a year with no listening record.

require "cgi"
require "date"
require_relative "year_in_reading_charts"

module YearInReadingInserts
  MONTHS = Date::ABBR_MONTHNAMES.compact.freeze
  NAMES = %i[tiles books_by_month hours_by_month listening_days weekdays in_progress people ratings].freeze

  module_function

  def h(text) = CGI.escapeHTML(text.to_s)

  def render(name, report, year)
    raise ArgumentError, "No year-in-reading insert #{name.inspect}: use one of #{NAMES.join(", ")}" unless NAMES.include?(name.to_sym)

    html = send(name.to_sym, report["reading"], report["listening"], year.to_i)
    html.to_s.lines.map(&:strip).reject(&:empty?).join("\n")
  end

  # A figure from the report, for copy: fact(report, "listening.longest_streak.days").
  # Dates read as "30 August", fractions to one place.
  def fact(report, path)
    value = path.to_s.split(".").reduce(report) do |node, key|
      raise ArgumentError, "No year-in-reading fact #{path.inspect}" unless node.respond_to?(:dig)

      node.is_a?(Array) ? node[Integer(key)] : node[key]
    end
    raise ArgumentError, "No year-in-reading fact #{path.inspect}" if value.nil?

    case value
    when /\A\d{4}-\d{2}-\d{2}\z/ then Date.parse(value).strftime("%-d %B")
    when Float then YearInReadingCharts.format_value(value)
    else value.to_s
    end
  end

  def figure(caption, chart, table = nil)
    details = table ? "<details><summary>Show as a table</summary>#{table}</details>" : ""
    %(<figure class="yir-figure"><figcaption>#{caption}</figcaption>#{chart}#{details}</figure>)
  end

  def table(headers, rows)
    head = headers.map { |c| %(<th scope="col">#{h c}</th>) }.join
    body = rows.map { |first, *rest| %(<tr><th scope="row">#{first}</th>#{rest.map { |c| "<td>#{h c}</td>" }.join}</tr>) }.join
    "<table><thead><tr>#{head}</tr></thead><tbody>#{body}</tbody></table>"
  end

  def tiles(r, l, _year)
    tiles = [["Books finished", r["books_finished"]]]
    if l
      tiles << ["Hours listened", l["hours"].round]
      tiles << ["Days with listening", l["days_listened"]]
      tiles << ["Longest streak", "#{l["longest_streak"]["days"]} days"]
      tiles << ["Playback speed", "#{l["playback_speed"]["median"]}×"] if l["playback_speed"]
    end
    tiles << ["Reviews written", r["reviews_written"]]
    %(<dl class="yir-tiles">#{tiles.map { |t, v| "<div><dt>#{h t}</dt><dd>#{h v}</dd></div>" }.join}</dl>)
  end

  def books_by_month(r, _l, year)
    figure("Books finished each month",
           YearInReadingCharts.columns(r["by_month"], labels: MONTHS, title: "Books finished each month in #{year}", unit: "books"),
           table(["Month", "Books finished"], MONTHS.zip(r["by_month"])))
  end

  def hours_by_month(_r, l, year)
    return "" unless l

    figure("Hours listened each month",
           YearInReadingCharts.columns(l["by_month_hours"], labels: MONTHS, title: "Hours listened each month in #{year}", unit: "hours"),
           table(["Month", "Hours listened"], MONTHS.zip(l["by_month_hours"])))
  end

  def listening_days(_r, l, year)
    return "" unless l

    from = Date.parse(l["covers"]["from"])
    note = from > Date.new(year, 1, 1) ? %( <span class="yir-note">Recorded from #{from.strftime("%-d %B")}.</span>) : ""
    chart = %(<div class="yir-scroll">#{YearInReadingCharts.contributions(l["days"], year:, from: l["covers"]["from"], title: "Listening on each day of #{year}")}</div>) +
            YearInReadingCharts.contributions_legend
    figure("Each day of the year, shaded by how much I listened.#{note}", chart)
  end

  def weekdays(_r, l, _year)
    return "" unless l

    days = l["weekday_average_minutes"]
    figure("Average minutes listened, by day of the week",
           YearInReadingCharts.columns(days.values, labels: days.keys.map { _1[0, 3] }, title: "Average minutes listened by day of the week", unit: "minutes"),
           table(["Day", "Average minutes"], days.to_a))
  end

  def in_progress(r, _l, year)
    rows = r["timeline"].map { |b| ["<cite>#{h b["title"]}</cite>", b["from"], b["to"]] }
    figure("Books in progress on each day",
           YearInReadingCharts.in_progress(r["in_parallel"]["by_day"], year:, title: "Books in progress on each day of #{year}"),
           table(%w[Book Started Finished], rows))
  end

  def people(r, _l, _year)
    list = ->(people) { "<ol>#{people.first(5).map { |a| %(<li>#{h a["name"]} <span class="yir-count">#{a["books"]}</span></li>) }.join}</ol>" }
    %(<div class="yir-columns"><div><h3>Authors</h3>#{list.(r["authors"])}</div><div><h3>Narrators</h3>#{list.(r["narrators"])}</div></div>)
  end

  def ratings(r, _l, _year)
    stars = (1..5).map { |s| r["ratings"][s.to_s].to_i }
    figure("Books by rating, out of 5",
           YearInReadingCharts.columns(stars, labels: (1..5).map(&:to_s), title: "Books by rating, from 1 to 5", unit: "books"),
           table(["Rating", "Books"], (1..5).map(&:to_s).zip(stars)))
  end
end
