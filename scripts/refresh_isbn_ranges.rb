# Rebuild _data/isbn_ranges.json from the International ISBN Agency's
# range data, which scripts/support/isbn.rb uses to hyphenate ISBN-13s.
#
# Download the agency's RangeMessage.xml first, then pass its path:
#
#   curl -o RangeMessage.xml https://www.isbn-international.org/export_rangemessage.xml
#   bundle exec ruby scripts/refresh_isbn_ranges.rb RangeMessage.xml
#
# The agency updates the file as it assigns new ranges, so refresh it when
# an ISBN fails to hyphenate as "not in an assigned range".

require "json"
require "rexml/document"

module IsbnRanges
  SOURCE = "https://www.isbn-international.org/export_rangemessage.xml".freeze
  OUTPUT = File.expand_path("../_data/isbn_ranges.json", __dir__)

  module_function

  # Turns RangeMessage.xml into { "source", "serial", "date", "prefixes",
  # "groups" }. "prefixes" maps "978" to the rules that give a registration
  # group's length; "groups" maps "978-0" to the rules that give a
  # registrant's length. Each rule is [first, last, length] over 7 digits.
  def from_xml(xml)
    doc = REXML::Document.new(xml)
    root = doc.root
    raise ArgumentError, "not an ISBN range message" unless root&.name == "ISBNRangeMessage"

    {
      "source" => SOURCE,
      "serial" => root.elements["MessageSerialNumber"]&.text.to_s.strip,
      "date" => root.elements["MessageDate"]&.text.to_s.strip,
      "prefixes" => rules_by_prefix(root, "EAN.UCCPrefixes/EAN.UCC"),
      "groups" => rules_by_prefix(root, "RegistrationGroups/Group")
    }
  end

  def rules_by_prefix(root, path)
    root.get_elements(path).to_h do |el|
      rules = el.get_elements("Rules/Rule").map do |rule|
        first, last = rule.elements["Range"].text.strip.split("-")
        length = Integer(rule.elements["Length"].text.strip, 10)
        raise ArgumentError, "bad range #{first}-#{last}" unless first =~ /\A\d{7}\z/ && last =~ /\A\d{7}\z/
        [first, last, length]
      end
      [el.elements["Prefix"].text.strip, rules]
    end
  end

  def write(data, path = OUTPUT)
    File.write(path, JSON.pretty_generate(data) + "\n")
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: #{$PROGRAM_NAME} RangeMessage.xml" unless ARGV.size == 1
  data = IsbnRanges.from_xml(File.read(ARGV[0]))
  IsbnRanges.write(data)
  puts "Wrote #{data["prefixes"].size} prefixes and #{data["groups"].size} groups " \
       "(message #{data["serial"]}, #{data["date"]}) to #{IsbnRanges::OUTPUT}"
end
