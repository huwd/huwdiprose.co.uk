# Tests for the figures in scripts/support/year_in_reading.rb.
#
#   bundle exec ruby test/year_in_reading_test.rb

require "minitest/autorun"
require_relative "../scripts/support/year_in_reading"

class YearInReadingTest < Minitest::Test
  def book(title, started, finished, rating: 4, runtime: "1 hour and 30 minutes", narrators: ["N"], reviewed: nil)
    YearInReading.book("title" => title, "authors" => ["A"], "date_started" => started, "date_finished" => finished,
                       "rating" => rating, "date" => reviewed,
                       "formats" => [{ "type" => "Audiobook", "runtime" => runtime, "narrators" => narrators }])
  end

  def session(date, minutes, speed: 1.0)
    { "date" => date, "seconds" => minutes * 60, "from" => 0.0, "to" => minutes * 60 * speed }
  end

  def test_runtime_text_becomes_minutes
    assert_equal 599, YearInReading.runtime_minutes("9 hours and 59 minutes")
    assert_equal 60, YearInReading.runtime_minutes("1 hour")
    assert_equal 45, YearInReading.runtime_minutes("45 minutes")
    assert_nil YearInReading.runtime_minutes("soon")
  end

  def test_only_books_finished_in_the_year_count
    books = [book("Old", "2024-12-20", "2025-01-03"), book("Before", "2024-01-01", "2024-02-01"), book("Open", "2025-03-01", nil)]
    r = YearInReading.reading(books, 2025)
    assert_equal 1, r["books_finished"]
    assert_equal 1, r["by_month"][0]
    assert_equal 1, r["started_not_finished"]
  end

  def test_a_book_started_last_year_is_clipped_to_the_year_in_the_timeline
    r = YearInReading.reading([book("Old", "2024-12-20", "2025-01-03")], 2025)
    assert_equal "2025-01-01", r["timeline"].first["from"]
    assert_equal 15, r["days_to_finish"]["median"]
  end

  def test_books_read_in_parallel
    books = [book("A", "2025-01-01", "2025-01-10"), book("B", "2025-01-05", "2025-01-06"), book("C", "2025-01-06", "2025-01-20")]
    p = YearInReading.reading(books, 2025)["in_parallel"]
    assert_equal 2, p["most"]
    assert_equal "2025-01-05", p["first_day_at_most"]
    assert_equal 365, p["by_day"].size
  end

  def test_finishing_one_book_and_starting_the_next_the_same_day_is_not_two_at_once
    books = [book("A", "2025-01-01", "2025-01-05"), book("B", "2025-01-05", "2025-01-09"), book("C", "2025-01-12", "2025-01-12")]
    p = YearInReading.reading(books, 2025)["in_parallel"]
    assert_equal 1, p["most"]
    assert_equal 1, p["by_day"][11] # C, read in a day
  end

  def test_reviews_are_counted_by_the_year_they_were_written
    books = [book("A", "2024-11-01", "2024-12-01", reviewed: "2025-02-01"), book("B", "2025-01-01", "2025-01-02")]
    assert_equal 1, YearInReading.reading(books, 2025)["reviews_written"]
  end

  def test_a_streak_runs_across_a_month_end
    dates = %w[2025-01-30 2025-01-31 2025-02-01 2025-02-03].map { Date.parse(_1) }
    assert_equal({ "days" => 3, "from" => "2025-01-30", "to" => "2025-02-01" }, YearInReading.longest_streak(dates))
  end

  def test_listening_starts_when_the_sessions_do
    l = YearInReading.listening([session("2025-03-15", 60), session("2025-03-16", 30)], 2025)
    assert_equal "2025-03-15", l["covers"]["from"]
    assert_equal 292, l["days_covered"]
    assert_equal 1.5, l["hours"]
  end

  def test_a_year_before_the_sessions_has_no_listening
    assert_nil YearInReading.listening([session("2025-03-15", 60)], 2024)
  end

  def test_days_are_published_as_levels_not_minutes
    sessions = [session("2025-01-01", 5), session("2025-01-02", 20), session("2025-01-03", 60), session("2025-01-04", 240)]
    days = YearInReading.listening(sessions, 2025)["days"]
    assert_equal({ "2025-01-01" => 1, "2025-01-02" => 2, "2025-01-03" => 3, "2025-01-04" => 4 }, days)
  end

  def test_weekday_averages_divide_by_every_such_day_in_the_period
    # 2025-01-06 is a Monday; the period has 52 Mondays.
    avg = YearInReading.listening([session("2025-01-06", 520)], 2025)["weekday_average_minutes"]
    assert_equal 10, avg["Monday"]
    assert_equal 0, avg["Sunday"]
  end

  def test_playback_speed_compares_whole_books_so_skips_do_not_count
    b = book("A", "2025-01-01", "2025-01-02", runtime: "1 hour and 30 minutes")
    b.formats.first["library_item_id"] = "li1"
    # 60 minutes listened for 90 minutes of book, one session with a big skip
    sessions = [session("2025-01-01", 50, speed: 1.0).merge("item_id" => "li1"),
                session("2025-01-02", 10, speed: 30).merge("item_id" => "li1")]
    assert_equal({ "median" => 1.5, "books" => 1 }, YearInReading.listening(sessions, 2025, books: [b])["playback_speed"])
  end
end
