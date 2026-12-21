# Tests for the page inserts in plugins/year_in_reading_inserts.rb.
#
#   bundle exec ruby test/year_in_reading_inserts_test.rb

require "json"
require "minitest/autorun"
require_relative "../plugins/year_in_reading_inserts"

class YearInReadingInsertsTest < Minitest::Test
  REPORT = JSON.parse(File.read(File.expand_path("../src/_data/year_in_reading/2025.json", __dir__)))

  def test_every_insert_renders_without_blank_lines
    YearInReadingInserts::NAMES.each do |name|
      html = YearInReadingInserts.render(name, REPORT, "2025")
      refute_empty html, name
      refute_match(/\n\s*\n/, html, name)
    end
  end

  def test_an_unknown_insert_fails_the_build
    error = assert_raises(ArgumentError) { YearInReadingInserts.render(:charts, REPORT, "2025") }
    assert_includes error.message, "listening_days"
  end

  def test_listening_inserts_are_empty_without_a_listening_record
    report = REPORT.merge("listening" => nil)
    assert_equal "", YearInReadingInserts.render(:listening_days, report, "2025")
    refute_includes YearInReadingInserts.render(:tiles, report, "2025"), "Hours listened"
  end

  def test_facts_read_as_text
    assert_equal "64", YearInReadingInserts.fact(REPORT, "reading.books_finished")
    assert_equal "30 August", YearInReadingInserts.fact(REPORT, "listening.longest_streak.from")
    assert_equal "Martha Wells", YearInReadingInserts.fact(REPORT, "reading.authors.0.name")
  end

  def test_an_unknown_fact_fails_the_build
    assert_raises(ArgumentError) { YearInReadingInserts.fact(REPORT, "listening.longest_streek.days") }
  end
end
