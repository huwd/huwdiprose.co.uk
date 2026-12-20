# Tests for the checks in scripts/library_audit.rb.
#
#   bundle exec ruby test/library_audit_test.rb

require "minitest/autorun"
require "set"
require_relative "../scripts/library_audit"

class LibraryAuditTest < Minitest::Test
  AUDIO = "11111111-1111-1111-1111-111111111111".freeze
  GONE  = "22222222-2222-2222-2222-222222222222".freeze

  def record(id, library: "audiobooks", asin: nil) = { "file" => "x.md", "title" => "X", "library" => library, "id" => id, "asin" => asin }

  def findings(record_items: [], audiobook_items: {}, ebook_ids: [], author_records: [], author_ids: [])
    LibraryAudit.findings(record_items:, audiobook_items:, ebook_ids:, author_records:, author_ids:)
  end

  def test_items_still_in_their_library_are_fine
    f = findings(record_items: [record(AUDIO, asin: "B0001"), record("450", library: "ebooks")],
                 audiobook_items: { AUDIO => "B0001" }, ebook_ids: ["450"])
    assert_empty f["stale_items"]
    assert_empty f["asin_differs"]
  end

  def test_an_item_missing_from_its_library_is_stale
    f = findings(record_items: [record(GONE), record("9", library: "ebooks")], audiobook_items: { AUDIO => nil }, ebook_ids: ["450"])
    assert_equal [GONE, "9"], f["stale_items"].map { _1["id"] }
  end

  def test_an_ebook_id_is_not_looked_for_among_audiobooks
    f = findings(record_items: [record(AUDIO, library: "ebooks")], audiobook_items: { AUDIO => nil })
    assert_equal [AUDIO], f["stale_items"].map { _1["id"] }
  end

  def test_a_differing_or_missing_library_asin_is_reported
    f = findings(record_items: [record(AUDIO, asin: "B0001"), record(GONE, asin: "B0002")],
                 audiobook_items: { AUDIO => "B0009", GONE => nil })
    assert_equal [["B0001", "B0009"], ["B0002", ""]], f["asin_differs"].map { [_1["asin"], _1["library_asin"]] }
  end

  def test_an_entry_without_an_asin_is_not_compared
    assert_empty findings(record_items: [record(AUDIO)], audiobook_items: { AUDIO => "B0009" })["asin_differs"]
  end

  def test_stale_author_ids
    f = findings(author_records: [{ "id" => AUDIO, "name" => "A" }],
                 author_ids: [["A", "audiobooks", AUDIO], ["B", "audiobooks", GONE], ["C", "ebooks", "57"]])
    assert_equal [{ "name" => "B", "library" => "audiobooks", "id" => GONE }], f["stale_author_ids"]
  end

  def test_author_records_sharing_a_folded_name
    records = [{ "id" => "1", "name" => "China Miéville" }, { "id" => "2", "name" => "China Mieville" },
               { "id" => "3", "name" => "Emily St. John Mandel" }, { "id" => "4", "name" => "Emily St John Mandel" },
               { "id" => "5", "name" => "Someone Else" }]
    assert_equal [%w[1 2], %w[3 4]], findings(author_records: records)["same_name_authors"].map { |v| v.map { _1["id"] } }
  end

  def test_report_counts_each_section
    text = LibraryAudit.report(findings(record_items: [record(GONE)]))
    assert_match(/^1 library_item_id\(s\) not in their library/, text)
    assert_match(/^0 author library ID/, text)
  end
end
