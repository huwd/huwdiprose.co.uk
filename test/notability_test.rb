# Tests for scripts/support/notability.rb, with canned Wikidata API
# responses instead of the network.
#
#   bundle exec ruby test/notability_test.rb

require "minitest/autorun"
require_relative "../scripts/support/notability"

class NotabilityTest < Minitest::Test
  PROPS = {
    "P31"   => { "datatype" => "wikibase-item" },
    "P50"   => { "datatype" => "wikibase-item" },
    "P212"  => { "datatype" => "external-id" },
    "P2002" => { "datatype" => "external-id", "claims" => { "P31" => [{ "mainsnak" => { "datavalue" => { "value" => { "id" => "Q105388954" } } } }] } },
    "P854"  => { "datatype" => "url" },
    "P248"  => { "datatype" => "wikibase-item" },
    "P1343" => { "datatype" => "wikibase-item" },
    "P747"  => { "datatype" => "wikibase-item" },
  }.freeze

  def claim(prop, refs: [])
    { prop => [{ "mainsnak" => {}, "references" => refs.map { |r| { "snaks" => r.to_h { |p| [p, []] } } } }] }
  end

  # A fake API: entities by id, and backlinks by title.
  def notability(entities, backlinks = {})
    http = lambda do |params|
      case params[:action]
      when "wbgetentities"
        ids = params[:ids].split("|")
        { "entities" => ids.to_h { |id| [id, id.start_with?("P") ? PROPS.fetch(id, { "datatype" => "string" }) : entities[id]] }.compact }
      when "query"
        { "query" => { "backlinks" => Array(backlinks[params[:bltitle]]).map { |t| { "title" => t } } } }
      end
    end
    Notability.new(http: http, pause: 0)
  end

  def test_bare_item_has_no_indications
    r = notability("Q1" => { "claims" => claim("P31").merge(claim("P50")) }).score(["Q1"])["Q1"]
    assert_equal "none", r.overall
    refute r.indicated?
  end

  def test_identifier_and_reference_url_is_strong
    item = { "claims" => claim("P212").merge(claim("P31", refs: [["P854"]])) }
    r = notability("Q1" => item).score(["Q1"])["Q1"]
    assert_equal %w[strong strong strong], [r.n2a, r.n2b, r.n2]
    assert r.strong?
  end

  def test_identifier_without_source_is_partial
    r = notability("Q1" => { "claims" => claim("P212") }).score(["Q1"])["Q1"]
    assert_equal "partial-strong", r.n2
    assert r.indicated?
  end

  def test_online_account_and_stated_in_are_weak
    item = { "claims" => claim("P2002").merge(claim("P31", refs: [["P248"]])) }
    r = notability("Q1" => item).score(["Q1"])["Q1"]
    assert_equal %w[weak weak weak], [r.n2a, r.n2b, r.n2]
  end

  def test_wikipedia_sitelink_is_strong
    r = notability("Q1" => { "claims" => {}, "sitelinks" => { "enwiki" => {} } }).score(["Q1"])["Q1"]
    assert_equal "strong", r.n1
  end

  def test_link_from_a_strong_item_is_structural
    strong = { "claims" => claim("P212").merge(claim("P747", refs: [["P1343"]])) }
    bare   = { "claims" => claim("P31") }
    r = notability({ "Q1" => bare, "Q2" => strong }, { "Q1" => ["Q2"] }).score(["Q1"])["Q1"]
    assert_equal "strong", r.n3
    assert_equal "strong", r.overall
  end

  def test_link_from_a_partial_item_does_not_count
    partial = { "claims" => claim("P212") }
    r = notability({ "Q1" => { "claims" => claim("P31") }, "Q2" => partial }, { "Q1" => ["Q2"] }).score(["Q1"])["Q1"]
    assert_equal "none", r.n3
  end

  def test_proposal_needs_an_identifier_and_a_source
    n = notability({})
    bare = [{ "property" => "P31", "value_type" => "qid", "value" => "Q3331189" }]
    assert_equal "none", n.proposal(bare).last
    with_isbn = bare + [{ "property" => "P212", "value_type" => "string", "value" => "978-1-83674-297-5" }]
    assert_equal "partial-strong", n.proposal(with_isbn).last
    sourced = with_isbn.map { |s| s["property"] == "P212" ? s.merge("references" => [{ "P854" => "https://example.org/record" }]) : s }
    assert_equal "strong", n.proposal(sourced).last
  end
end
