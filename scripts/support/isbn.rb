# Hyphenates an ISBN-13 into its five parts: prefix, registration group,
# registrant (publisher), publication and check digit.
#
#   Isbn.hyphenate("9780306406157") # => "978-0-306-40615-7"
#
# The group and registrant lengths vary, so they come from the
# International ISBN Agency's range data in _data/isbn_ranges.json, never
# from fixed positions. Refresh that with scripts/refresh_isbn_ranges.rb.

require "json"

module Isbn
  class Invalid < ArgumentError; end

  # The number is well formed but falls in a range the agency hasn't
  # assigned, or one newer than our copy of the range data.
  class Unassigned < Invalid; end

  RANGES_FILE = File.expand_path("../../_data/isbn_ranges.json", __dir__)

  module_function

  def hyphenate(isbn, ranges: self.ranges)
    digits = isbn.to_s.delete("-").delete(" ")
    raise Invalid, "#{isbn.inspect} is not 13 digits" unless digits.match?(/\A\d{13}\z/)
    raise Invalid, "#{isbn} has the wrong check digit" unless valid_check_digit?(digits)

    prefix = digits[0, 3]
    rest = digits[3, 9]
    group_length = length_for(ranges.fetch("prefixes")[prefix], rest, "#{prefix} prefix", isbn)
    group = rest[0, group_length]

    after_group = rest[group_length..]
    registrant_length = length_for(ranges.fetch("groups")["#{prefix}-#{group}"], after_group, "#{prefix}-#{group} group", isbn)
    registrant = after_group[0, registrant_length]
    publication = after_group[registrant_length..]

    [prefix, group, registrant, publication, digits[12]].join("-")
  end

  def valid_check_digit?(digits)
    sum = digits[0, 12].chars.each_with_index.sum { |d, i| d.to_i * (i.even? ? 1 : 3) }
    (10 - (sum % 10)) % 10 == digits[12].to_i
  end

  # The rules compare the next seven digits, padded with zeros where fewer
  # remain, against each range. A length of 0 marks an unassigned range.
  def length_for(rules, digits, where, isbn)
    raise Unassigned, "#{isbn}: no range data for the #{where}" if rules.nil?

    key = digits[0, 7].ljust(7, "0")
    rule = rules.find { |first, last, _| key.between?(first, last) }
    length = rule&.last.to_i
    raise Unassigned, "#{isbn} is not in an assigned range of the #{where}" if length.zero? || length >= digits.size

    length
  end

  def ranges
    @ranges ||= JSON.parse(File.read(RANGES_FILE))
  end
end
