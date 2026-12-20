# Audits the IDs our records hold for our own libraries: each format's
# library_item_id, the ASIN of each audiobook entry, and each author's
# library IDs in _data/authors.json. Reports
#
#   - library items that no longer exist, for example after a re-import;
#   - audiobook entries whose ASIN differs from their library item's;
#   - author IDs that no longer exist;
#   - library author records that share a name, which may need merging.
#
# Our records are the reference: a difference means the library needs
# fixing, unless the record is wrong.
#
#   with-secrets --only AUDIOBOOKSTORE_HOST,AUDIOBOOKSTORE_HOST_LAN,AUDIOBOOKSTORE_JWT_TOKEN,AUDIOBOOKSTORE_LIBRARY_ID,BOOKSTORE_HOST,BOOKSTORE_USER,BOOKSTORE_PASSWORD \
#     bundle exec ruby scripts/library_audit.rb [--json out.json]
#
# Read-only: it never writes to the libraries or the book files.
require "json"
require "yaml"
require "date"
require "set"
require_relative "support/authors"

module LibraryAudit
  module_function

  LIBRARY_FOR_TYPE = { "Audiobook" => "audiobooks", "Digital Book" => "ebooks" }.freeze

  # [{ file, title, library, id, asin }] for every format entry with a library ID.
  def record_items(root = ".")
    Dir[File.join(root, "src/_books/*.md")].sort.flat_map do |file|
      fm = YAML.safe_load(File.read(file)[/\A---\n(.*?)\n---/m, 1], permitted_classes: [Time, Date]) || {}
      Array(fm["formats"]).filter_map do |f|
        next unless f.is_a?(Hash) && f["library_item_id"] && LIBRARY_FOR_TYPE[f["type"]]

        { "file" => File.basename(file), "title" => fm["title"], "library" => LIBRARY_FOR_TYPE[f["type"]],
          "id" => f["library_item_id"].to_s, "asin" => f["asin"] }
      end
    end
  end

  # The checks, on data already read. `audiobook_items` is { id => asin },
  # `ebook_ids` a list of IDs, `author_records` the audiobook library's
  # author records, and `author_ids` [[name, library, id]] from authors.json.
  def findings(record_items:, audiobook_items:, ebook_ids:, author_records:, author_ids:)
    ebooks = ebook_ids.to_set
    stale = record_items.reject do |r|
      r["library"] == "audiobooks" ? audiobook_items.key?(r["id"]) : ebooks.include?(r["id"])
    end
    asin = record_items.select do |r|
      r["library"] == "audiobooks" && r["asin"] && audiobook_items.key?(r["id"]) && audiobook_items[r["id"]].to_s != r["asin"]
    end.map { |r| r.merge("library_asin" => audiobook_items[r["id"]].to_s) }
    known_authors = author_records.map { |a| a["id"] }.to_set
    stale_authors = author_ids.select { |_, library, id| library == "audiobooks" && !known_authors.include?(id) }
                              .map { |name, library, id| { "name" => name, "library" => library, "id" => id } }
    same_name = author_records.group_by { |a| fold(a["name"]) }.values.select { |v| v.size > 1 }
                              .map { |v| v.map { |a| a.slice("id", "name", "asin", "numBooks") } }
    { "stale_items" => stale, "asin_differs" => asin, "stale_author_ids" => stale_authors, "same_name_authors" => same_name }
  end

  # A name with accents, case, spacing and punctuation folded away.
  def fold(name) = name.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase.gsub(/[^a-z]/, "")

  def report(f)
    lines = []
    lines << "#{f["stale_items"].size} library_item_id(s) not in their library"
    f["stale_items"].each { |r| lines << "  #{r["file"]}  #{r["library"]} #{r["id"]}" }
    lines << "#{f["asin_differs"].size} audiobook entr(ies) whose ASIN differs from the library item's"
    f["asin_differs"].each { |r| lines << "  #{r["file"]}  ours #{r["asin"]}, library #{r["library_asin"].empty? ? "(none)" : r["library_asin"]}" }
    lines << "#{f["stale_author_ids"].size} author library ID(s) not in the library"
    f["stale_author_ids"].each { |a| lines << "  #{a["name"]}  #{a["library"]} #{a["id"]}" }
    lines << "#{f["same_name_authors"].size} name(s) with more than one author record in the audiobook library"
    f["same_name_authors"].each do |recs|
      lines << "  " + recs.map { |a| "\"#{a["name"]}\" #{a["id"]} (#{a["numBooks"]} books#{a["asin"].to_s.empty? ? "" : ", #{a["asin"]}"})" }.join("; ")
    end
    lines.join("\n")
  end

  def run(argv)
    require_relative "support/abs_client"
    require_relative "support/ebook_catalogue"
    json = (i = argv.index("--json")) && argv.slice!(i, 2).last

    audiobooks = ABSClient.new
    $stderr.puts "Reading the audiobook library..."
    items = audiobooks.all_library_items.to_h { |i| [i["id"], i.dig("media", "metadata", "asin")] }
    author_records = audiobooks.authors
    $stderr.puts "Reading the ebook catalogue..."
    ebook_ids = EbookCatalogue.new.book_ids

    f = findings(record_items: record_items, audiobook_items: items, ebook_ids: ebook_ids,
                 author_records: author_records, author_ids: Authors.load.each_library_id.to_a)
    puts report(f)
    File.write(json, JSON.pretty_generate(f)) if json
  end
end

LibraryAudit.run(ARGV.dup) if __FILE__ == $PROGRAM_NAME
