# Tests for the parts of scripts/support/wikidata_writer.rb that need no
# network: building statements with references, and the notability gate.
#
#   bundle exec ruby test/wikidata_writer_test.rb

require "minitest/autorun"
require "minitest/mock"
require_relative "../scripts/support/wikidata_writer"

class WikidataWriterTest < Minitest::Test
  def writer = WikidataWriter.allocate

  def test_statements_carry_references
    stmts = [{ "property" => "P212", "value_type" => "string", "value" => "978-1-83674-297-5",
               "references" => [{ "P854" => "https://openlibrary.org/books/OL1M", "P813" => "+2026-12-19T00:00:00Z" }] }]
    built = writer.send(:build_statements, stmts)["P212"].first
    parts = built[:references].first[:parts]
    assert_equal %w[P854 P813], parts.map { |p| p[:property][:id] }
    assert_equal "https://openlibrary.org/books/OL1M", parts[0][:value][:content]
    assert_equal({ time: "+2026-12-19T00:00:00Z", precision: 11, calendarmodel: WikidataWriter::CALENDAR_MODEL }, parts[1][:value][:content])
  end

  def test_statements_without_references_are_unchanged
    built = writer.send(:build_statements, [{ "property" => "P31", "value_type" => "qid", "value" => "Q3331189" }])["P31"].first
    refute built.key?(:references)
  end

  def gate(level, data = {})
    fake = Object.new
    fake.define_singleton_method(:proposal) { |_| ["x", "y", level] }
    Notability.stub(:new, fake) { writer.send(:ensure_notable!, { "slug" => "book" }.merge(data), []) }
  end

  def test_gate_allows_a_strong_proposal
    assert_nil gate("strong")
  end

  def test_gate_refuses_a_weak_proposal
    error = assert_raises(WikidataWriter::NotNotable) { gate("partial-strong") }
    assert_match(/Nothing was written/, error.message)
  end

  def test_gate_accepts_a_written_override
    _, err = capture_io { gate("partial-strong", "notability_override" => "structural: author of a notable work") }
    assert_match(/structural/, err)
  end
end
