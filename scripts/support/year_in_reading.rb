# Works out the figures for a year-in-reading report (#393) from the book
# records and the audiobook store's listening sessions. Everything here
# is pure: callers load the records and sessions, and get back plain
# hashes ready to write as JSON.
#
# Listening figures are published only in aggregate. Days are reduced to a
# shading level (0-4), never minutes, and there is no time of day.

require "date"

module YearInReading
  Book = Struct.new(:title, :authors, :started, :finished, :rating, :formats, :reviewed_on, keyword_init: true) do
    def audiobook = formats.find { |f| f["type"] == "Audiobook" }
    def days_to_finish = (finished - started).to_i + 1
  end

  LEVELS = 4

  module_function

  # Builds a Book from a record's frontmatter hash.
  def book(fm)
    Book.new(title: fm["title"], authors: Array(fm["authors"]), started: to_date(fm["date_started"]),
             finished: to_date(fm["date_finished"]), rating: fm["rating"], formats: Array(fm["formats"]),
             reviewed_on: to_date(fm["date"]))
  end

  def to_date(value)
    return nil if value.nil? || value.to_s.strip.empty?

    Date.parse(value.to_s)
  end

  # "9 hours and 59 minutes" => 599. Returns nil for anything else.
  def runtime_minutes(text)
    m = text.to_s.match(/\A(?:(\d+) hours?)?(?: and )?(?:(\d+) minutes?)?\z/)
    return nil if m.nil? || (m[1].nil? && m[2].nil?)

    (m[1].to_i * 60) + m[2].to_i
  end

  def reading(books, year)
    range = Date.new(year, 1, 1)..Date.new(year, 12, 31)
    done = books.select { |b| b.finished && range.cover?(b.finished) && b.started }.sort_by(&:finished)
    runtimes = done.filter_map { |b| runtime_minutes(b.audiobook&.dig("runtime")) }
    days = done.map(&:days_to_finish).sort

    {
      "books_finished" => done.size,
      "by_month" => (1..12).map { |m| done.count { |b| b.finished.month == m } },
      "by_format" => done.map { |b| b.formats.first&.dig("type") || "Unknown" }.tally,
      "audio_runtime_hours" => (runtimes.sum / 60.0).round(1),
      "authors" => top(done.flat_map(&:authors)),
      "narrators" => top(done.flat_map { |b| Array(b.audiobook&.dig("narrators")) }),
      "translated_books" => done.count { |b| b.formats.any? { |f| Array(f["translators"]).any? } },
      "ratings" => done.map(&:rating).compact.tally.sort.to_h,
      "top_rated" => done.select { |b| b.rating == done.map(&:rating).compact.max }.map(&:title),
      "reviews_written" => books.count { |b| b.reviewed_on && range.cover?(b.reviewed_on) },
      "days_to_finish" => days.empty? ? nil : {
        "median" => median(days),
        "quickest" => brief(done.min_by(&:days_to_finish)),
        "slowest" => brief(done.max_by(&:days_to_finish))
      },
      "in_parallel" => parallel(done, range),
      "timeline" => done.map { |b| { "title" => b.title, "from" => [b.started, range.first].max.iso8601, "to" => b.finished.iso8601 } },
      "started_not_finished" => books.count { |b| b.finished.nil? && b.started && b.started <= range.last }
    }
  end

  # Sessions are { "date", "seconds", "item_id", "from", "to" } (see
  # ABSClient#listening_sessions). Books are needed for playback speed.
  def listening(sessions, year, books: [])
    range = Date.new(year, 1, 1)..Date.new(year, 12, 31)
    first_ever = sessions.map { |s| Date.parse(s["date"]) }.min
    return nil if first_ever.nil? || first_ever > range.last

    covered = [first_ever, range.first].max..range.last
    in_year = sessions.select { |s| covered.cover?(Date.parse(s["date"])) }
    minutes = Hash.new(0.0)
    in_year.each { |s| minutes[Date.parse(s["date"])] += s["seconds"] / 60.0 }
    listened = minutes.select { |_, m| m.positive? }

    {
      "covers" => { "from" => covered.first.iso8601, "to" => covered.last.iso8601 },
      "hours" => (listened.values.sum / 60).round(1),
      "days_listened" => listened.size,
      "days_covered" => covered.count,
      "by_month_hours" => (1..12).map { |m| (listened.select { |d, _| d.month == m }.values.sum / 60).round(1) },
      "weekday_average_minutes" => weekday_averages(listened, covered),
      "longest_streak" => longest_streak(listened.keys),
      "biggest_week" => biggest_week(listened),
      "playback_speed" => playback_speed(books, sessions, covered),
      "days" => levels(listened).sort.map { |d, l| [d.iso8601, l] }.to_h
    }
  end

  def top(names, limit: 10)
    names.tally.sort_by { |n, c| [-c, n] }.first(limit).map { |n, c| { "name" => n, "books" => c } }
  end

  def median(sorted)
    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : ((sorted[mid - 1] + sorted[mid]) / 2.0)
  end

  def brief(book) = { "title" => book.title, "days" => book.days_to_finish }

  # Books in progress on each day, the most on one day, and the average.
  # A book counts from the day it was started to the day before it was
  # finished, so finishing one book and starting the next on the same day
  # isn't two at once. A book started and finished on one day counts on it.
  def parallel(books, range)
    counts = range.map { |d| [d, books.count { |b| in_progress?(b, d) }] }
    max = counts.map(&:last).max.to_i
    { "most" => max, "first_day_at_most" => counts.find { |_, c| c == max }&.first&.iso8601,
      "average" => (counts.sum(&:last).to_f / counts.size).round(2), "by_day" => counts.map(&:last) }
  end

  def in_progress?(book, day)
    return day == book.started if book.started == book.finished

    book.started <= day && day < book.finished
  end

  def weekday_averages(listened, covered)
    names = Date::DAYNAMES.rotate(1) # Monday first
    names.each_with_index.to_h do |name, i|
      wday = (i + 1) % 7
      days = covered.count { |d| d.wday == wday }
      total = listened.select { |d, _| d.wday == wday }.values.sum
      [name, days.zero? ? 0 : (total / days).round]
    end
  end

  def longest_streak(dates)
    best = nil
    run = []
    dates.sort.each do |d|
      run = run.last == d - 1 ? run + [d] : [d]
      best = run if best.nil? || run.size > best.size
    end
    best && { "days" => best.size, "from" => best.first.iso8601, "to" => best.last.iso8601 }
  end

  def biggest_week(listened)
    return nil if listened.empty?

    monday, mins = listened.group_by { |d, _| d - ((d.wday - 1) % 7) }.transform_values { |v| v.sum(&:last) }.max_by(&:last)
    { "week_of" => monday.iso8601, "hours" => (mins / 60).round(1) }
  end

  # The median, over audiobooks started and finished within the period, of
  # runtime divided by time spent listening to that book. Comparing whole
  # books, not sessions, means skipping ahead doesn't inflate it; listening
  # to a stretch twice pulls it below 1.
  def playback_speed(books, sessions, covered)
    listened = Hash.new(0)
    sessions.each { |s| listened[s["item_id"]] += s["seconds"] }
    ratios = books.filter_map do |b|
      a = b.audiobook
      next unless a && b.started && b.finished && covered.cover?(b.started) && covered.cover?(b.finished)

      runtime = runtime_minutes(a["runtime"])
      seconds = listened[a["library_item_id"]]
      (runtime * 60.0 / seconds) if runtime && seconds.positive?
    end
    return nil if ratios.empty?

    { "median" => median(ratios.sort).round(2), "books" => ratios.size }
  end

  # Shading levels like a contributions graph: 0 for no listening, then
  # 1 to 4 by quartile of the days that had some.
  def levels(listened)
    sorted = listened.values.sort
    return {} if sorted.empty?

    # A day's level comes from its rank among the days with listening; equal
    # minutes share the lower rank, so they share a level.
    listened.transform_values { |m| 1 + (sorted.index(m) * LEVELS / sorted.size) }
  end
end
