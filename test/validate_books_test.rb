# Tests for scripts/validate_books.rb and the SHACL shapes it applies.
#
#   bundle exec ruby test/validate_books_test.rb
#
# Each test writes one book to a temporary directory, starting from a
# valid book and changing one thing, then checks what the shapes report.

# Dependencies (sxp) emit frozen-string deprecation warnings under -w.
Warning[:deprecated] = false

require "minitest/autorun"
require "fileutils"
require "tmpdir"
require "yaml"
require_relative "../scripts/validate_books"

class ValidateBooksTest < Minitest::Test
  VALID = {
    "layout" => "book",
    "title" => "Invisible Women",
    "subtitle" => "Exposing data bias in a world designed for men",
    "authors" => ["Caroline Criado Perez"],
    "work_iri" => "https://www.wikidata.org/wiki/Q106771034",
    "categories" => "review book",
    "date" => "2023-12-05",
    "version" => "1.0.0",
    "date_started" => "2023-11-28T00:00:00Z",
    "rating" => 4,
    "date_finished" => "2023-12-02T00:00:00Z",
    "formats" => [{
      "type" => "Audiobook",
      "asin" => "B07N4NW2XH",
      "narrators" => ["Caroline Criado Perez"],
      "runtime" => "11 hours and 52 minutes",
      "publisher" => { "name" => "Vintage Digital" },
      "edition_iri" => "https://www.wikidata.org/wiki/Q123916557",
    }],
  }.freeze

  FORMAT = VALID["formats"].first

  # Validate one book and return [[severity, message], ...].
  def results(frontmatter, filename: "2023-12-02-invisible-women.md", body: "")
    Dir.mktmpdir do |dir|
      path = File.join(dir, filename)
      File.write(path, "#{YAML.dump(frontmatter)}---\n#{body}")
      record = BookValidation.record_for(path)
      raise record.error if record.error
      BookValidation.results_for(record).map { |r| [BookValidation.severity(r), BookValidation.message(r)] }
    end
  end

  def with(changes)
    deep_merge(VALID, changes)
  end

  # VALID with its one format changed.
  def with_format(changes)
    VALID.merge("formats" => [deep_merge(FORMAT, changes)])
  end

  def without(*keys)
    VALID.reject { |k, _| keys.include?(k) }
  end

  def deep_merge(a, b)
    a.merge(b) { |_, x, y| x.is_a?(Hash) && y.is_a?(Hash) ? deep_merge(x, y) : y }
  end

  def violations(found) = found.select { |sev, _| sev == "Violation" }.map(&:last)
  def warnings(found) = found.select { |sev, _| sev == "Warning" }.map(&:last)

  def assert_violation(pattern, found)
    assert violations(found).any? { _1.match?(pattern) }, "expected a Violation matching #{pattern.inspect}, got #{found.inspect}"
  end

  def assert_warning(pattern, found)
    assert warnings(found).any? { _1.match?(pattern) }, "expected a Warning matching #{pattern.inspect}, got #{found.inspect}"
    assert_empty violations(found), "expected only Warnings, got #{found.inspect}"
  end

  # --- A valid book ---------------------------------------------------------

  def test_valid_book_conforms
    assert_empty results(VALID)
  end

  def test_in_progress_book_without_rating_or_finish_conforms
    assert_empty results(without("rating", "date_finished"), filename: "2023-11-28-invisible-women.md")
  end

  def test_unquoted_yaml_timestamps_are_accepted
    assert_empty results(with("date_started" => Time.utc(2023, 11, 28), "date_finished" => Time.utc(2023, 12, 2)))
  end

  # --- Violations -----------------------------------------------------------

  def test_unknown_key_is_reported_by_name
    assert_violation(/unknown key 'authours'/, results(VALID.merge("authours" => ["Typo"])))
  end

  def test_unknown_format_key_is_reported_by_name
    assert_violation(/unknown key 'colour'/, results(with_format({ "colour" => "blue" })))
  end

  def test_title_is_required
    assert_violation(/title is required/, results(without("title")))
  end

  def test_numeric_title_is_rejected
    assert_violation(/title .* single string/, results(with("title" => 2001)))
  end

  def test_authors_are_required
    assert_violation(/authors must list/, results(without("authors")))
  end

  def test_finish_before_start_is_rejected
    assert_violation(/earlier than date_started/, results(with("date_finished" => "2023-11-01T00:00:00Z")))
  end

  def test_rating_without_finish_is_rejected
    assert_violation(/rating and date_finished/, results(without("date_finished")))
  end

  def test_finish_without_rating_is_rejected
    assert_violation(/rating and date_finished/, results(without("rating")))
  end

  def test_rating_out_of_range_is_rejected
    assert_violation(/whole number from 1 to 5/, results(with("rating" => 7)))
  end

  def test_non_canonical_format_type_is_rejected
    assert_violation(/formats\[\]\.type must be/, results(with_format({ "type" => "Unabridged Audiobook" })))
  end

  def test_hyphenated_isbn13_is_rejected
    assert_violation(/isbn13/, results(with_format({ "isbn13" => "978-0241983683" })))
  end

  def test_malformed_asin_is_rejected
    assert_violation(/asin/, results(with_format({ "asin" => "B0XYZ" })))
  end

  # --- Warnings only --------------------------------------------------------

  def test_placeholder_work_iri_only_warns
    assert_warning(/work_iri is still a placeholder/, results(with("work_iri" => "https://www.wikidata.org/wiki/Q")))
  end

  def test_missing_edition_iri_only_warns
    assert_warning(/edition_iri is missing/, results(VALID.merge("formats" => [FORMAT.reject { |k, _| k == "edition_iri" }])))
  end

  def test_deprecated_key_warns_with_its_replacement
    assert_warning(/full_title is deprecated: split it into title and subtitle/, results(VALID.merge("full_title" => "Invisible Women: Exposing data bias")))
  end

  def test_misspelt_aisn_warns
    assert_warning(/formats\[\]\.aisn is a misspelling/, results(with_format({ "aisn" => "B07N4NW2XH" })))
  end

  def test_review_without_date_is_rejected
    assert_violation(/needs a date/, results(without("date")))
    assert_empty results(without("date").merge("categories" => "book"))
  end

  def test_numeric_series_entry_conforms
    assert_empty results(with("series" => "Karla Trilogy", "series_entry" => 2))
    assert_empty results(with("series" => "Captive's War", "series_entry" => 0.5))
  end

  def test_book_n_series_entry_warns
    assert_warning(/series_entry should be a bare number/, results(with("series" => "Karla Trilogy", "series_entry" => "Book 2")))
    assert_warning(/series_entry should be a bare number/, results(with("series" => "Karla Trilogy", "series_entry" => "2")))
  end

  def test_runtime_needs_both_hours_and_minutes
    assert_empty results(with_format({ "runtime" => "1 hour and 1 minute" }))
    assert_warning(/formats\[\]\.runtime should read/, results(with_format({ "runtime" => "7 hours" })))
    assert_warning(/formats\[\]\.runtime should read/, results(with_format({ "runtime" => "9 hrs and 59 mins" })))
  end

  REVIEW = "A review.\n"

  def test_reviewed_book_filename_uses_the_finish_date
    assert_empty violations(results(VALID, body: REVIEW))
    assert_violation(/filename date must be its date_finished/, results(VALID, filename: "2023-11-28-invisible-women.md", body: REVIEW))
  end

  def test_unreviewed_book_filename_may_use_either_date
    stub = VALID.merge("categories" => "book")
    assert_empty results(stub, filename: "2023-11-28-invisible-women.md")
    assert_empty results(stub, filename: "2023-12-02-invisible-women.md")
    in_progress = without("rating", "date_finished").merge("categories" => "book")
    assert_empty results(in_progress, filename: "2023-11-28-invisible-women.md")
  end

  # --- The collection -------------------------------------------------------

  def test_every_book_and_review_in_the_collection_has_no_violations
    records = BookValidation.all_paths.map { |path| BookValidation.record_for(path) }
    by_path = BookValidation.results_by_path(records)
    failing = records.filter_map do |record|
      next "#{File.basename(record.path)}: #{record.error.message}" if record.error
      found = by_path[record.path].select { |r| BookValidation.severity(r) == "Violation" }
      "#{File.basename(record.path)}: #{found.map { |r| BookValidation.message(r) }.join('; ')}" if found.any?
    end
    assert_empty failing, "files with violations:\n#{failing.join("\n")}"
  end

  # --- Reviews of one or more books (src/_reviews/) ------------------------

  REVIEW = {
    "layout" => "review",
    "title" => "Invisible Women, reconsidered",
    "date" => "2024-01-10",
    "categories" => "review book",
    "books_reviewed" => ["/review/book/2023/12/05/invisible-women/"],
    "version" => "1.0.0",
  }.freeze

  # Write VALID as a book (with `book_body` below its frontmatter) and
  # `review` as a review, validate them together, and return
  # { book: [[severity, message], ...], review: [...] }.
  def review_results(review, book_body: "")
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "_books"), File.join(dir, "_reviews")])
      book = File.join(dir, "_books", "2023-12-02-invisible-women.md")
      File.write(book, "#{YAML.dump(VALID)}---\n#{book_body}")
      rev = File.join(dir, "_reviews", "2024-01-10-invisible-women-reconsidered.md")
      File.write(rev, "#{YAML.dump(review)}---\nText.\n")
      records = [book, rev].map { |p| BookValidation.record_for(p) }
      records.each { |r| raise r.error if r.error }
      by_path = BookValidation.results_by_path(records)
      { book: by_path[book], review: by_path[rev] }.transform_values do |rs|
        rs.map { |r| [BookValidation.severity(r), BookValidation.message(r)] }
      end
    end
  end

  def test_review_of_an_existing_book_conforms
    assert_equal({ book: [], review: [] }, review_results(REVIEW))
  end

  def test_review_of_a_missing_book_is_rejected
    found = review_results(REVIEW.merge("books_reviewed" => ["/review/book/2023/12/06/invisible-women/"]))
    assert_violation(/books_reviewed must name existing books/, found[:review])
  end

  def test_review_with_no_books_is_rejected
    assert_violation(/books_reviewed must list at least one book/, review_results(REVIEW.reject { |k, _| k == "books_reviewed" })[:review])
  end

  def test_review_without_a_date_is_rejected
    assert_violation(/a review needs a date/, review_results(REVIEW.reject { |k, _| k == "date" })[:review])
  end

  def test_unknown_review_key_is_reported_by_name
    assert_violation(/unknown key 'rating'/, review_results(REVIEW.merge("rating" => 4))[:review])
  end

  def test_covered_book_with_its_own_review_text_warns
    found = review_results(REVIEW, book_body: "A review of its own.\n")
    assert_warning(/has its own review text and is also covered/, found[:book])
  end

  def test_review_url_on_a_book_is_deprecated
    assert_warning(/review_url is deprecated/, results(with("review_url" => "/review/book/2024/01/10/invisible-women-reconsidered/")))
  end

  def test_unreadable_frontmatter_is_an_error_not_a_crash
    Dir.mktmpdir do |dir|
      path = File.join(dir, "2023-11-28-broken.md")
      File.write(path, "no frontmatter here\n")
      refute_nil BookValidation.record_for(path).error
    end
  end

  def test_two_formats_are_valid
    hardback = { "type" => "Hardcover", "isbn13" => "9781784706289",
                 "edition_iri" => "https://www.wikidata.org/wiki/Q123916558" }
    assert_empty results(VALID.merge("formats" => [FORMAT, hardback]))
  end

  def test_format_without_a_type_is_a_violation
    found = results(VALID.merge("formats" => [{ "edition_iri" => FORMAT["edition_iri"] }]))
    assert_violation(/formats\[\]\.type is missing/, found)
  end

  def test_audiobook_without_an_asin_or_isbn_warns
    found = results(VALID.merge("formats" => [FORMAT.reject { |k, _| k == "asin" }]))
    assert_warning(/Audiobook entry has no asin or isbn13/, found)
    assert_equal ["Warning"], found.map(&:first).uniq
  end

  def test_audiobook_with_only_an_isbn_conforms
    assert_empty results(VALID.merge("formats" => [FORMAT.reject { |k, _| k == "asin" }.merge("isbn13" => "9781473569003")]))
  end

  def test_print_copy_needs_no_asin_or_isbn
    hardback = { "type" => "Hardcover", "edition_iri" => "https://www.wikidata.org/wiki/Q123916558" }
    assert_empty results(VALID.merge("formats" => [FORMAT, hardback]))
  end

  def test_format_with_only_a_type_just_warns_about_the_edition
    found = results(VALID.merge("formats" => [{ "type" => "Audiobook" }]))
    assert_warning(/edition_iri is missing/, found)
    assert_equal ["Warning"], found.map(&:first).uniq
  end

  LECTURE = { "type" => "Lecture recording", "narrators" => ["Stafford Beer"],
              "source" => "a home compilation of the 1973 broadcasts" }.freeze

  def test_lecture_recording_with_a_source_and_no_edition_conforms
    assert_empty results(VALID.merge("formats" => [LECTURE]))
  end

  def test_lecture_recording_needs_a_source
    found = results(VALID.merge("formats" => [LECTURE.reject { |k, _| k == "source" }]))
    assert_violation(/Lecture recording entry needs a source/, found)
  end

  def test_lecture_recording_takes_no_edition
    found = results(VALID.merge("formats" => [LECTURE.merge("edition_iri" => FORMAT["edition_iri"])]))
    assert_violation(/Lecture recording entry needs a source and no edition_iri/, found)
  end

  def test_other_entries_take_no_source
    assert_violation(/other entries take no source/, results(with_format("source" => "a shop")))
  end

  def test_format_needs_a_type_or_an_edition
    assert_violation(/needs a type or an edition_iri/, results(VALID.merge("formats" => [{ "asin" => "B07N4NW2XH" }])))
  end

  def test_missing_formats_only_warns
    found = results(without("formats"))
    assert_warning(/formats is missing/, found)
    assert_equal ["Warning"], found.map(&:first).uniq
  end

  GUID = "ce09af28-9055-48af-913c-c707166b9e80"

  def test_audiobook_with_a_library_guid_conforms
    assert_empty results(with_format("library_item_id" => GUID))
  end

  def test_digital_book_with_a_numeric_library_id_conforms
    book = VALID.merge("formats" => [FORMAT, { "type" => "Digital Book", "library_item_id" => "1849",
                                               "edition_iri" => "https://www.wikidata.org/wiki/Q1" }])
    assert_empty results(book)
  end

  def test_unquoted_library_id_is_rejected
    assert_violation(/library_item_id must be a quoted library ID/, results(with_format("library_item_id" => 1849)))
  end

  def test_malformed_library_id_is_rejected
    assert_violation(/library_item_id must be a quoted library ID/, results(with_format("library_item_id" => "item-42")))
  end

  def test_library_id_that_does_not_match_the_type_warns
    assert_warning(/GUID on an Audiobook entry or a number on a Digital Book/, results(with_format("library_item_id" => "1849")))
    assert_warning(/GUID on an Audiobook entry or a number on a Digital Book/, results(with_format("type" => "Paperback", "library_item_id" => GUID)))
  end

  def test_translators_and_editors_on_a_format_conform
    assert_empty results(with_format("translators" => ["Michael Berry"], "editors" => ["John Schoeffel"]))
  end

  def test_author_with_a_role_is_rejected
    ["Michael Berry (translator)", "Elizabeth Chandler - translator", "John Schoeffel - Editor", "Ros Schwartz — Translator"].each do |name|
      found = results(with("authors" => ["Fang Fang", name]))
      assert_violation(/authors must be names only/, found)
    end
  end

  def test_hyphenated_author_name_conforms
    assert_empty results(with("authors" => ["Reni Eddo-Lodge"]))
  end

  def test_old_format_block_is_deprecated
    old = without("formats").merge("format" => { "type" => "Audiobook" }, "edition_iri" => FORMAT["edition_iri"])
    found = results(old)
    assert_warning(/format is replaced by formats/, found)
    assert_warning(/edition_iri now goes inside/, found)
  end
end
