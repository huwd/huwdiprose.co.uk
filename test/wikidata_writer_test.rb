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

  def test_unknown_value_carries_the_printed_name
    stmts = [{ "property" => "P2438", "value_type" => "somevalue",
               "qualifiers" => [{ "property" => "P1932", "value_type" => "string", "value" => "Mikhail Sen" }] }]
    built = writer.send(:build_statements, stmts)["P2438"].first
    assert_equal({ type: "somevalue" }, built[:value])
    assert_equal [{ property: { id: "P1932" }, value: { type: "value", content: "Mikhail Sen" } }], built[:qualifiers]
  end

  def test_statements_without_qualifiers_have_none
    built = writer.send(:build_statements, [{ "property" => "P31", "value_type" => "qid", "value" => "Q3331189" }])["P31"].first
    refute built.key?(:qualifiers)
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

  # A writer that records its pauses instead of sleeping, on a clock the
  # test moves by hand, and skips the account check.
  def paced_writer(clock: [0.0])
    w = writer
    pauses = []
    w.define_singleton_method(:ensure_can_edit_without_captcha!) { nil }
    w.define_singleton_method(:pause) { |s| pauses << s; clock[0] += s }
    w.define_singleton_method(:monotonic_now) { clock[0] }
    w.define_singleton_method(:edit_pause) { 1.0 }
    [w, pauses]
  end

  def rate_limited = ApiAdaptor::HTTPTooManyRequests.new(429, "too many requests")

  def test_first_edit_is_not_delayed
    w, pauses = paced_writer
    w.send(:write) { :ok }
    assert_empty pauses
  end

  def test_edits_are_spaced_by_the_pause
    clock = [0.0]
    w, pauses = paced_writer(clock:)
    w.send(:write) { :ok }
    clock[0] += 0.25
    w.send(:write) { :ok }
    assert_equal [0.75], pauses
  end

  def test_rate_limited_edit_is_retried_after_doubling_waits
    w, pauses = paced_writer
    calls = 0
    _, err = capture_io do
      assert_equal :ok, w.send(:write) { (calls += 1) <= 2 ? raise(rate_limited) : :ok }
    end
    assert_equal 3, calls
    assert_equal [10, 20], pauses
    assert_match(/rate limit/, err)
  end

  def test_rate_limit_gives_up_after_the_last_retry
    w, pauses = paced_writer
    calls = 0
    capture_io do
      assert_raises(ApiAdaptor::HTTPTooManyRequests) { w.send(:write) { calls += 1; raise rate_limited } }
    end
    assert_equal WikidataWriter::RATE_LIMIT_RETRIES + 1, calls
    assert_equal [10, 20, 40, 80], pauses
  end

  def test_timeout_is_not_retried
    w, pauses = paced_writer
    calls = 0
    assert_raises(ApiAdaptor::TimedOutException) { w.send(:write) { calls += 1; raise ApiAdaptor::TimedOutException } }
    assert_equal 1, calls
    assert_empty pauses
  end

  def test_gate_accepts_a_written_override
    _, err = capture_io { gate("partial-strong", "notability_override" => "structural: author of a notable work") }
    assert_match(/structural/, err)
  end
end
