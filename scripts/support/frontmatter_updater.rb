require 'yaml'
require 'date'
require_relative 'helpers'

class FrontmatterUpdater
  include Helpers

  WIKIDATA_BASE = "https://www.wikidata.org/wiki/"

  def initialize(dry_run: true)
    @dry_run = dry_run
  end

  # Write a work_iri back to the book's frontmatter.
  # Returns :updated, :already_set, or :no_match.
  def update_work_iri(file, qid)
    content = File.read(file)
    new_iri = "#{WIKIDATA_BASE}#{qid}"
    return :already_set if content.match?(/^work_iri:\s*#{Regexp.escape(new_iri)}\s*$/)

    updated = content.sub(/^(work_iri:\s*).*$/, "\\1#{new_iri}")
    return :no_match if updated == content

    File.write(file, updated) unless @dry_run
    :updated
  end

  # Write an edition_iri into one entry of the book's formats list: the
  # entry at format_index, or a new entry if the index is one past the end
  # (or the book has no formats yet). The file is edited as text, keeping
  # its formatting, then re-parsed to check only that entry changed.
  # Returns :updated, :already_set, or :no_match.
  def update_edition_iri(file, qid, format_index: 0)
    content = File.read(file)
    fm_text = content[/\A---\n.*?\n---\n/m] or return :no_match
    before  = parse(fm_text)
    entries = Array(before["formats"])
    new_iri = "#{WIKIDATA_BASE}#{qid}"

    return :no_match if format_index > entries.size
    return :already_set if entries[format_index].is_a?(Hash) && entries[format_index]["edition_iri"] == new_iri

    lines = fm_text.lines
    start = lines.index("formats:\n")
    if start.nil?
      return :no_match unless format_index.zero?

      lines.insert(lines.size - 1, "formats:\n", "  - edition_iri: #{new_iri}\n")
    else
      # Entries start "- " at the list's indent (two spaces, or none as
      # YAML.dump writes it); an entry's other keys sit two spaces deeper.
      first = lines[start + 1].to_s
      ind   = first[/\A( *)- /, 1] || "  "
      stop  = start + 1
      stop += 1 while stop < lines.size && (lines[stop].start_with?("#{ind}- ") || lines[stop].start_with?("#{ind}  "))
      heads = (start + 1...stop).select { |i| lines[i].start_with?("#{ind}- ") }

      if format_index == heads.size
        lines.insert(stop, "#{ind}- edition_iri: #{new_iri}\n")
      else
        from = heads[format_index]
        to   = heads[format_index + 1] || stop
        own  = (from...to).find { |i| lines[i] =~ /\A#{ind}(- |  )edition_iri:/ }
        if own
          lines[own] = lines[own].sub(/edition_iri:.*$/, "edition_iri: #{new_iri}")
        else
          lines.insert(to, "#{ind}  edition_iri: #{new_iri}\n")
        end
      end
    end

    updated  = content.sub(fm_text, lines.join)
    expected = Marshal.load(Marshal.dump(before))
    expected["formats"] = Array(expected["formats"])
    if format_index == expected["formats"].size
      expected["formats"] << { "edition_iri" => new_iri }
    else
      expected["formats"][format_index] = expected["formats"][format_index].merge("edition_iri" => new_iri)
    end
    raise "edition_iri edit of #{file} changed more than format #{format_index}" unless parse(updated[/\A---\n.*?\n---\n/m]) == expected

    File.write(file, updated) unless @dry_run
    :updated
  end

  private

  def parse(fm_text)
    YAML.safe_load(fm_text[/\A---\n(.*?)\n---/m, 1], permitted_classes: [Time, Date]) || {}
  end
end
