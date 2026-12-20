# Tests for scripts/support/stub_check.rb, which the sync script runs on
# every stub and patch before writing it.
#
#   bundle exec ruby test/stub_check_test.rb

# Dependencies (sxp) emit frozen-string deprecation warnings under -w.
Warning[:deprecated] = false

require "minitest/autorun"
require_relative "../scripts/support/stub_check"

class StubCheckTest < Minitest::Test
  STUB = <<~MD
    ---
    layout: book
    title: Complicit
    authors:
    - Peter Oborne
    work_iri: https://www.wikidata.org/wiki/Q142838000
    categories: book
    version: 1.0.0
    date_started: '2026-12-13T12:17:00Z'
    formats:
      - type: Digital Book
        isbn13: '9781682194522'
    ---
  MD

  NAME = "2026-12-13-complicit.md"

  def test_a_valid_stub_has_no_violations
    assert_empty StubCheck.violations(STUB, NAME)
  end

  def test_warnings_alone_do_not_stop_a_stub
    # No edition_iri is a warning, not a violation.
    refute_match(/edition_iri/, StubCheck.violations(STUB, NAME).join)
  end

  def test_a_stub_without_authors_is_reported
    found = StubCheck.violations(STUB.sub("authors:\n- Peter Oborne\n", ""), NAME)
    assert found.any? { _1.include?("authors must list at least one name") }, found.inspect
  end

  def test_a_patch_that_finishes_before_it_starts_is_reported
    patched = STUB.sub("date_started: '2026-12-13T12:17:00Z'\n",
                       "date_started: '2026-12-13T12:17:00Z'\ndate_finished: '2026-12-01T00:00:00Z'\n")
    refute_empty StubCheck.violations(patched, "2026-12-01-complicit.md")
  end

  def test_a_finished_stub_without_its_rating_yet_may_be_written
    # The sync-abs-books skill asks for the rating after the sync writes it.
    finished = STUB.sub("date_started: '2026-12-13T12:17:00Z'\n",
                        "date_started: '2026-12-13T12:17:00Z'\ndate_finished: '2026-12-18T00:00:00Z'\n")
    assert_empty StubCheck.violations(finished, "2026-12-18-complicit.md")
  end

  def test_unreadable_frontmatter_is_reported
    assert_match(/could not be read/, StubCheck.violations("---\ntitle: [\n---\n", NAME).join)
  end
end
