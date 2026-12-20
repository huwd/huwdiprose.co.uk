# Tests for scripts/support/isbn.rb, which hyphenates ISBN-13s from the
# ISBN agency's range data in _data/isbn_ranges.json.
#
#   bundle exec ruby test/isbn_test.rb

require "minitest/autorun"
require_relative "../scripts/support/isbn"
require_relative "../scripts/refresh_isbn_ranges"

class IsbnTest < Minitest::Test
  # Each value is as Wikidata records it, and matches the agency's ranges.
  KNOWN = %w[
    978-0-306-40615-7
    978-1-4735-9463-0
    978-0-14-199914-2
    978-1-5290-0161-7
    978-1-5019-7782-4
    979-10-323-0556-0
  ].freeze

  def test_known_isbns_hyphenate_as_published
    KNOWN.each { |isbn| assert_equal isbn, Isbn.hyphenate(isbn.delete("-")) }
  end

  def test_an_already_hyphenated_isbn_is_rehyphenated
    assert_equal "978-0-306-40615-7", Isbn.hyphenate("978-0306-406157")
  end

  def test_wrong_length_is_invalid
    assert_raises(Isbn::Invalid) { Isbn.hyphenate("978030640615") }
  end

  def test_non_digits_are_invalid
    assert_raises(Isbn::Invalid) { Isbn.hyphenate("97803064061X7") }
  end

  def test_wrong_check_digit_is_invalid
    error = assert_raises(Isbn::Invalid) { Isbn.hyphenate("9780306406158") }
    assert_match(/check digit/, error.message)
  end

  # A small range table, so the boundary rules are tested without
  # depending on what the agency assigns.
  RANGES = {
    "prefixes" => { "978" => [["0000000", "5999999", 1], ["6000000", "6499999", 3], ["6500000", "9999999", 0]] },
    "groups" => {
      "978-0" => [["0000000", "1999999", 2], ["2000000", "6999999", 3], ["7000000", "9999999", 0]],
      "978-600" => [["0000000", "9999999", 2]]
    }
  }.freeze

  def isbn_with_check(twelve)
    sum = twelve.chars.each_with_index.sum { |d, i| d.to_i * (i.even? ? 1 : 3) }
    twelve + ((10 - (sum % 10)) % 10).to_s
  end

  def test_range_edges_choose_the_registrant_length
    assert_equal 2, Isbn.hyphenate(isbn_with_check("978019999999"), ranges: RANGES).split("-")[2].size
    assert_equal 3, Isbn.hyphenate(isbn_with_check("978020000000"), ranges: RANGES).split("-")[2].size
  end

  def test_a_longer_group_is_read_from_the_prefix_rules
    assert_equal "978-600-12", Isbn.hyphenate(isbn_with_check("978600123456"), ranges: RANGES)[0, 10]
  end

  def test_an_unassigned_range_is_refused
    error = assert_raises(Isbn::Unassigned) { Isbn.hyphenate(isbn_with_check("978070000000"), ranges: RANGES) }
    assert_match(/978-0 group/, error.message)
    assert_raises(Isbn::Unassigned) { Isbn.hyphenate(isbn_with_check("978700000000"), ranges: RANGES) }
  end

  def test_a_group_without_range_data_is_refused
    assert_raises(Isbn::Unassigned) { Isbn.hyphenate(isbn_with_check("978500000000"), ranges: RANGES) }
  end

  XML = <<~XML.freeze
    <?xml version="1.0" encoding="utf-8"?>
    <ISBNRangeMessage>
      <MessageSerialNumber>abc</MessageSerialNumber>
      <MessageDate>Sun, 20 Dec 2026</MessageDate>
      <EAN.UCCPrefixes><EAN.UCC><Prefix>978</Prefix><Agency>International ISBN Agency</Agency>
        <Rules><Rule><Range>0000000-5999999</Range><Length>1</Length></Rule></Rules></EAN.UCC></EAN.UCCPrefixes>
      <RegistrationGroups><Group><Prefix>978-0</Prefix><Agency>English language</Agency>
        <Rules><Rule><Range>0000000-1999999</Range><Length>2</Length></Rule></Rules></Group></RegistrationGroups>
    </ISBNRangeMessage>
  XML

  def test_range_message_converts_to_rules
    data = IsbnRanges.from_xml(XML)
    assert_equal "abc", data["serial"]
    assert_equal({ "978" => [["0000000", "5999999", 1]] }, data["prefixes"])
    assert_equal({ "978-0" => [["0000000", "1999999", 2]] }, data["groups"])
  end

  def test_other_xml_is_refused
    assert_raises(ArgumentError) { IsbnRanges.from_xml("<other/>") }
  end
end
