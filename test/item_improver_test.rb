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
end
