# Tests for FrontmatterUpdater#update_edition_iri, which writes an edition
# into one entry of a book's formats list.
#
#   bundle exec ruby test/frontmatter_updater_test.rb

require "minitest/autorun"
require "tmpdir"
require "yaml"
require "date"
require_relative "../scripts/support/frontmatter_updater"

class FrontmatterUpdaterTest < Minitest::Test
  IRI = "https://www.wikidata.org/wiki/"

  # Indented lists, as the book files are written by hand.
  INDENTED = <<~MD
    ---
    title: Involution
    work_iri: https://www.wikidata.org/wiki/Q142838004
    formats:
      - type: Digital Book
        isbn13: '9781836742975'
        publisher:
          name: Verso Books
    date_started: '2026-11-30T00:00:00Z'
    ---

    Review text.
  MD

  # Unindented lists, as YAML.dump writes new stubs.
  DUMPED = <<~MD
    ---
    title: Stub
    formats:
    - type: Audiobook
      narrators:
      - One
      - Two
    date_started: '2026-12-01T00:00:00Z'
    ---
  MD

  NO_FORMATS = <<~MD
    ---
    title: Bare
    date_started: '2026-12-01T00:00:00Z'
    ---
  MD

  def update(text, qid, **opts)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "book.md")
      File.write(path, text)
      result = FrontmatterUpdater.new(dry_run: false).update_edition_iri(path, qid, **opts)
      [result, File.read(path)]
    end
  end

  def formats(text)
    YAML.safe_load(text[/\A---\n(.*?)\n---/m, 1])["formats"]
  end

  def test_adds_edition_to_an_entry_without_one
    result, text = update(INDENTED, "Q1")
    assert_equal :updated, result
    assert_equal "#{IRI}Q1", formats(text)[0]["edition_iri"]
    assert_includes text, "Review text."
  end

  def test_replaces_an_existing_edition
    _, once = update(INDENTED, "Q1")
    result, text = update(once, "Q2")
    assert_equal :updated, result
    assert_equal "#{IRI}Q2", formats(text)[0]["edition_iri"]
  end

  def test_reports_an_edition_already_set
    _, once = update(INDENTED, "Q1")
    assert_equal :already_set, update(once, "Q1").first
  end

  def test_adds_a_second_format
    _, text = update(INDENTED, "Q9", format_index: 1)
    assert_equal [{ "edition_iri" => "#{IRI}Q9" }], formats(text)[1..]
    assert_equal "Digital Book", formats(text)[0]["type"]
  end

  def test_handles_unindented_lists
    _, text = update(DUMPED, "Q5")
    assert_equal "#{IRI}Q5", formats(text)[0]["edition_iri"]
    assert_equal %w[One Two], formats(text)[0]["narrators"]
    _, text = update(text, "Q6", format_index: 1)
    assert_equal "#{IRI}Q6", formats(text)[1]["edition_iri"]
  end

  def test_creates_formats_when_missing
    _, text = update(NO_FORMATS, "Q7")
    assert_equal [{ "edition_iri" => "#{IRI}Q7" }], formats(text)
  end

  def test_refuses_an_index_past_the_end
    assert_equal :no_match, update(INDENTED, "Q8", format_index: 3).first
    assert_equal :no_match, update(NO_FORMATS, "Q8", format_index: 1).first
  end
end
