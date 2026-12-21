# Tests for the SVG charts in plugins/year_in_reading_charts.rb.
#
#   bundle exec ruby test/year_in_reading_charts_test.rb

require "minitest/autorun"
require_relative "../plugins/year_in_reading_charts"

class YearInReadingChartsTest < Minitest::Test
  def test_a_bar_chart_is_a_list_with_a_bar_for_each_value_above_zero
    html = YearInReadingCharts.columns([2, 0, 5], labels: %w[Jan Feb Mar], title: "Books", unit: "books")
    assert_equal 3, html.scan("<li").size
    assert_equal 2, html.scan('class="yir-bar"').size
    assert_includes html, 'style="--v: 0.4"'
  end

  def test_only_the_tallest_bar_is_labelled_and_every_value_is_read_out
    html = YearInReadingCharts.columns([2, 0, 5], labels: %w[Jan Feb Mar], title: "Books", unit: "books")
    assert_equal 1, html.scan('class="yir-bar-value"').size
    assert_includes html, '<span class="visually-hidden">Feb: 0 books</span>'
    assert_includes html, 'data-tip="Mar: 5 books"'
  end

  def test_the_contributions_graph_has_a_cell_for_every_day
    svg = YearInReadingCharts.contributions({ "2025-03-20" => 4 }, year: 2025, from: "2025-03-15", title: "Listening")
    assert_equal 365, svg.scan("<rect").size
    assert_equal 365, svg.scan("data-tip=").size
    assert_equal 73, svg.scan("yir-cell-none").size # 1 January to 14 March
    assert_includes svg, "Thu 20 Mar: the most"
  end

  def test_the_graph_never_shows_minutes
    svg = YearInReadingCharts.contributions({ "2025-03-20" => 2 }, year: 2025, from: "2025-01-01", title: "Listening")
    refute_match(/minute/, svg)
  end

  def test_the_busiest_day_is_named
    counts = Array.new(365, 1)
    counts[100] = 3
    html = YearInReadingCharts.in_progress(counts, year: 2025, title: "In progress")
    assert_includes html, "3 at once, 11 April"
    assert_equal 365, html[/data-counts="([^"]*)"/, 1].split(",").size
  end

  def test_text_is_escaped
    svg = YearInReadingCharts.columns([1], labels: ["<b>"], title: "A & B", unit: "x")
    assert_includes svg, "&lt;b&gt;"
    assert_includes svg, "A &amp; B"
  end
end
