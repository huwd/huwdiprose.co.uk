require "json"

# The authors we have identified, from _data/authors.json. Each name, as
# book frontmatter writes it, maps to the author's Wikidata QID and, where
# known, the author's IDs in our own libraries:
#
#   {
#     "Iain M. Banks": {
#       "qid": "Q312579",
#       "library_ids": { "audiobooks": ["aeebb119-…"], "ebooks": ["57"] }
#     }
#   }
#
# One person can appear under more than one name, so several entries can
# share a QID.
class Authors
  PATH = File.expand_path("../../_data/authors.json", __dir__)
  LIBRARIES = %w[audiobooks ebooks].freeze

  def self.load(path = PATH)
    new(File.exist?(path) ? JSON.parse(File.read(path)) : {}, path)
  end

  attr_reader :path

  def initialize(entries, path = PATH)
    @entries = entries
    @path = path
  end

  # { name => qid } for every author with a QID.
  def qids
    @entries.filter_map { |name, entry| [name, entry["qid"]] if entry["qid"] }.to_h
  end

  def qid(name) = @entries.dig(name, "qid")

  def key?(name) = @entries.key?(name)

  def count = @entries.size

  def set_qid(name, qid)
    (@entries[name] ||= {})["qid"] = qid
  end

  def library_ids(name, library)
    raise ArgumentError, "unknown library #{library.inspect}" unless LIBRARIES.include?(library)

    Array(@entries.dig(name, "library_ids", library))
  end

  def save
    File.write(@path, "#{JSON.pretty_generate(@entries.sort.to_h)}\n")
  end
end
