# Tests for ItemImprover.plan, which decides what each proposed change
# needs against an item's current statements.
#
#   bundle exec ruby test/item_improver_test.rb

require "minitest/autorun"
require_relative "../scripts/support/item_improver"

class ItemImproverTest < Minitest::Test
  REF = { "P854" => "https://example.org/record", "P813" => "+2026-12-19T00:00:00Z" }.freeze

  def statement(id, value, ref_urls = [])
    { "id" => id, "value" => { "content" => value },
      "references" => ref_urls.map { |u| { "parts" => [{ "property" => { "id" => "P854" }, "value" => { "content" => u } }] } } }
  end

  def plan(existing, *changes) = ItemImprover.plan("Q1", existing, changes)

  def test_missing_statement_is_created_with_its_references
    step = plan({}, { "add" => "P244", "value_type" => "string", "value" => "n1", "references" => [REF] }).first
    assert_equal :create, step.kind
    assert_equal [REF], step.references
  end

  def test_existing_value_is_not_duplicated
    step = plan({ "P244" => [statement("s1", "n1")] }, { "add" => "P244", "value" => "n1" }).first
    assert_equal :skip, step.kind
  end

  def test_reference_is_added_to_an_existing_statement
    step = plan({ "P106" => [statement("s1", "Q188094")] }, { "reference_existing" => "P106", "value" => "Q188094", "references" => [REF] }).first
    assert_equal :reference, step.kind
    assert_equal "s1", step.statement_id
  end

  def test_reference_already_present_is_skipped
    existing = { "P106" => [statement("s1", "Q188094", [REF["P854"]])] }
    step = plan(existing, { "reference_existing" => "P106", "value" => "Q188094", "references" => [REF] }).first
    assert_equal :skip, step.kind
  end

  def test_missing_statement_for_a_reference_is_created_as_an_item_value
    step = plan({}, { "reference_existing" => "P106", "value" => "Q188094", "references" => [REF] }).first
    assert_equal :create, step.kind
    assert_equal "qid", step.value_type
  end

  def test_urls_match_with_or_without_a_trailing_slash
    step = plan({ "P856" => [statement("s1", "https://jwmason.org")] }, { "add" => "P856", "value" => "https://jwmason.org/" }).first
    assert_equal :skip, step.kind
  end

  MINUTES = "http://www.wikidata.org/entity/Q7727".freeze

  def test_an_existing_runtime_is_not_duplicated
    existing = { "P2047" => [statement("s1", { "amount" => "+760", "unit" => MINUTES })] }
    step = plan(existing, { "add" => "P2047", "value_type" => "quantity", "value" => "760", "unit" => "Q7727" }).first
    assert_equal :skip, step.kind
  end

  def test_a_different_runtime_is_created
    existing = { "P2047" => [statement("s1", { "amount" => "+654", "unit" => MINUTES })] }
    step = plan(existing, { "add" => "P2047", "value_type" => "quantity", "value" => "760", "unit" => "Q7727" }).first
    assert_equal :create, step.kind
  end

  def test_an_existing_date_is_not_duplicated
    existing = { "P577" => [statement("s1", { "time" => "+2014-08-14T00:00:00Z", "precision" => 11 })] }
    step = plan(existing, { "add" => "P577", "value_type" => "time", "value" => "+2014-08-14T00:00:00Z", "precision" => 11 }).first
    assert_equal :skip, step.kind
  end

  def test_a_new_quantity_and_date_are_written_with_their_unit_and_precision
    posted = []
    api = Object.new
    api.define_singleton_method(:post_item_statement) { |_, body| posted << body; Struct.new(:code, :body).new(201, "") }
    improver = ItemImprover.new(summary: "test")
    improver.define_singleton_method(:api) { api }
    improver.define_singleton_method(:write) { |&blk| blk.call }
    steps = plan({}, { "add" => "P2047", "value_type" => "quantity", "value" => "760", "unit" => "Q7727" },
                     { "add" => "P577", "value_type" => "time", "value" => "+2014-08-14T00:00:00Z", "precision" => 11 })

    capture_io { improver.apply!(steps) }
    assert_equal({ amount: "+760", unit: MINUTES }, posted[0][:statement][:value][:content])
    assert_equal 11, posted[1][:statement][:value][:content][:precision]
  end

  NAMED_AS = [{ "property" => "P1932", "value_type" => "string", "value" => "SNR Audio" }].freeze

  def unknown_value(id, named_as)
    { "id" => id, "value" => { "type" => "somevalue" },
      "qualifiers" => [{ "property" => { "id" => "P1932" }, "value" => { "type" => "value", "content" => named_as } }] }
  end

  def test_an_unknown_value_is_created_with_its_qualifiers
    step = plan({}, { "add" => "P123", "value_type" => "somevalue", "qualifiers" => NAMED_AS }).first
    assert_equal :create, step.kind
    assert_equal NAMED_AS, step.qualifiers
  end

  def test_an_unknown_value_with_the_same_name_is_not_duplicated
    existing = { "P123" => [unknown_value("s1", "SNR Audio")] }
    step = plan(existing, { "add" => "P123", "value_type" => "somevalue", "qualifiers" => NAMED_AS }).first
    assert_equal :skip, step.kind
  end

  def test_an_unknown_value_with_another_name_is_created
    existing = { "P123" => [unknown_value("s1", "Another Audio")] }
    step = plan(existing, { "add" => "P123", "value_type" => "somevalue", "qualifiers" => NAMED_AS }).first
    assert_equal :create, step.kind
  end

  def test_a_statement_is_written_with_its_qualifiers_and_an_unknown_value
    posted = []
    api = Object.new
    api.define_singleton_method(:post_item_statement) { |_, body| posted << body; Struct.new(:code, :body).new(201, "") }
    improver = ItemImprover.new(summary: "test")
    improver.define_singleton_method(:api) { api }
    improver.define_singleton_method(:write) { |&blk| blk.call }
    steps = plan({}, { "add" => "P123", "value" => "Q7190491", "qualifiers" => NAMED_AS },
                     { "add" => "P123", "value_type" => "somevalue", "qualifiers" => NAMED_AS })

    capture_io { improver.apply!(steps) }
    assert_equal({ type: "value", content: "Q7190491" }, posted[0][:statement][:value])
    assert_equal [{ property: { id: "P1932" }, value: { type: "value", content: "SNR Audio" } }], posted[0][:statement][:qualifiers]
    assert_equal({ type: "somevalue" }, posted[1][:statement][:value])
  end

  def test_a_failed_run_says_how_many_edits_were_written
    created = Struct.new(:code, :body).new(201, "")
    api = Object.new
    calls = 0
    api.define_singleton_method(:post_item_statement) { |*| (calls += 1) == 1 ? created : raise(ApiAdaptor::TimedOutException) }
    improver = ItemImprover.new(summary: "test")
    improver.define_singleton_method(:api) { api }
    improver.define_singleton_method(:write) { |&blk| blk.call }
    steps = %w[P1 P2 P3].map { |p| ItemImprover::Step.new(qid: "Q1", kind: :create, property: p, value: "x", references: [], value_type: "string") }

    _, err = capture_io { assert_raises(ApiAdaptor::TimedOutException) { improver.apply!(steps) } }
    assert_match(/1 edit\(s\) were written before this one failed/, err)
    assert_match(/Rerun the same proposal/, err)
  end
end
