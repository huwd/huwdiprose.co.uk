# Validate book and review frontmatter against SHACL shapes.
#
# Each src/_books/*.md frontmatter block is mapped to RDF with
# schema/book.context.jsonld and typed hd:BookRecord. Each
# src/_reviews/*.md block, a review covering one or more books, is typed
# schema:Review. All the records are validated together as one graph
# against schema/book.shapes.ttl, so a review's books_reviewed can be
# checked against the books that exist. Results are reported against the
# file each one belongs to.
#
# Usage:
#   bundle exec ruby scripts/validate_books.rb                 # summary, with up to 3 files per problem
#   bundle exec ruby scripts/validate_books.rb --full          # summary listing every file
#   bundle exec ruby scripts/validate_books.rb --match aisn    # only problems whose message matches
#   bundle exec ruby scripts/validate_books.rb FILE...         # full results for these files
#   bundle exec ruby scripts/validate_books.rb --turtle FILE   # print the file's graph as Turtle
#   bundle exec ruby scripts/validate_books.rb --jsonld FILE   # print it as JSON-LD
#
# Exits 1 if any file has a violation. Warnings never fail the run.

require "date"
require "json"
require "json/ld"
require "rdf"
require "rdf/turtle"
require "shacl"
require "time"
require "yaml"

module BookValidation
  ROOT     = File.expand_path("..", __dir__)
  BOOKS    = File.join(ROOT, "src/_books")
  REVIEWS  = File.join(ROOT, "src/_reviews")
  CONTEXT  = File.join(ROOT, "schema/book.context.jsonld")
  SHAPES   = File.join(ROOT, "schema/book.shapes.ttl")
  SITE     = "https://www.huwdiprose.co.uk"
  UNMAPPED = "https://www.huwdiprose.co.uk/ns/unmapped#"
  FILENAME = /\A(\d{4})-(\d{2})-(\d{2})-(.+)\.md\z/
  SAMPLE   = 3 # files listed under each summary line without --full

  Record = Struct.new(:path, :document, :graph, :error)

  module_function

  def context
    @context ||= JSON.parse(File.read(CONTEXT))["@context"]
  end

  def shapes
    @shapes ||= SHACL.open(SHAPES)
  end

  # IRI => frontmatter key, so results name the key the author typed.
  def key_names
    @key_names ||= begin
      names = {}
      collect = lambda do |ctx, prefix|
        ctx.each do |term, definition|
          next if term.start_with?("@")
          iri = definition.is_a?(Hash) ? definition["@id"] : definition
          next unless iri.is_a?(String) && iri.include?(":")
          names[expand(iri)] ||= "#{prefix}#{term}"
          collect.call(definition["@context"], "#{prefix}#{term}.") if definition.is_a?(Hash) && definition["@context"]
        end
      end
      collect.call(context, "")
      names
    end
  end

  def expand(curie)
    prefix, local = curie.split(":", 2)
    base = context[prefix]
    base.is_a?(String) && !local.start_with?("//") ? base + local : curie
  end

  def key_for(iri)
    return nil unless iri
    iri = iri.to_s
    key_names[iri] || (iri.start_with?(UNMAPPED) ? iri.delete_prefix(UNMAPPED) : iri)
  end

  # YAML gives Time and Date objects for unquoted timestamps. Turn them back
  # into the lexical forms the context expects.
  def normalise(value)
    case value
    when Hash  then value.transform_values { |v| normalise(v) }
    when Array then value.map { |v| normalise(v) }
    when Time, DateTime then value.to_time.utc.iso8601
    when Date then value.iso8601
    else value
    end
  end

  def frontmatter(path)
    text = File.read(path)
    yaml = text[/\A---\n(.*?)\n---/m, 1] or raise "no frontmatter"
    YAML.safe_load(yaml, permitted_classes: [Date, Time]) || {}
  end

  def review?(path)
    File.basename(File.dirname(path)) == "_reviews"
  end

  # A book's or review's page URL. A book record's IRI is its page URL
  # plus #record: the page itself is the review, when it has one.
  def page_path(fm, match)
    date = (fm["date"] || match.captures.first(3).join("-")).to_s[0, 10]
    "/review/book/#{date.tr('-', '/')}/#{match[4]}/"
  end

  # A review's books_reviewed lists the books' page paths. Each names the
  # book record at that path.
  def book_iri(page)
    page.is_a?(String) && page.start_with?("/") ? "#{SITE}#{page}#record" : page
  end

  def record_for(path, review: review?(path))
    name = File.basename(path)
    match = FILENAME.match(name) or raise "filename does not start with a date"
    text = File.read(path)
    fm = normalise(frontmatter(path))
    document = {
      "@context" => context,
      "filename_date" => match.captures.first(3).join("-"),
    }
    if review
      fm["books_reviewed"] = Array(fm["books_reviewed"]).map { |page| book_iri(page) } if fm.key?("books_reviewed")
      document.merge!("@id" => "#{SITE}#{page_path(fm, match)}", "@type" => "schema:Review")
    else
      document.merge!("@id" => "#{SITE}#{page_path(fm, match)}#record", "@type" => "hd:BookRecord")
      document["has_review_text"] = true unless text.sub(/\A---\n.*?\n---\n?/m, "").strip.empty?
    end
    document.merge!(fm)
    graph = RDF::Graph.new
    JSON::LD::API.toRdf(document) { |statement| graph << statement }
    Record.new(path, document, graph, nil)
  rescue StandardError => e
    Record.new(path, nil, nil, e)
  end

  # Validate records together as one graph, so a review is checked against
  # the books it covers. Returns { path => [result, ...] } for each record
  # in `records`; `others` are only there to be pointed at.
  def results_by_path(records, others: [])
    graph = RDF::Graph.new
    owner = {}
    (records + others).uniq(&:path).each do |record|
      next if record.error
      record.graph.each do |statement|
        graph << statement
        owner[statement.subject] ||= record.path
      end
    end
    found = Hash.new { |h, k| h[k] = [] }
    shapes.execute(graph).results.each do |result|
      next if result.resultSeverity.nil?
      found[owner[result.focus]] << result
    end
    records.to_h { |record| [record.path, found[record.path]] }
  end

  def results_for(record, others: [])
    results_by_path([record], others: others)[record.path]
  end

  def all_paths
    Dir[File.join(BOOKS, "*.md")].sort + Dir[File.join(REVIEWS, "*.md")].sort
  end

  def severity(result)
    result.resultSeverity.to_s.split("#").last
  end

  def message(result)
    texts = Array(result.message).map(&:to_s).reject(&:empty?)
    component = result.component.to_s.split("#").last
    key = key_for(result.path)
    return "unknown key '#{key}'" if component == "ClosedConstraintComponent"
    return texts.first unless texts.empty?
    [key, component].compact.join(": ")
  end

  # The offending value, unless it is just the book itself.
  def shown_value(result)
    result.value.to_s[0, 60] if result.value && result.value != result.focus
  end

  def describe(result)
    value = shown_value(result)
    "#{severity(result).ljust(9)} #{message(result)}#{value ? " (#{value})" : ""}"
  end

  def relative(path)
    path.delete_prefix("#{ROOT}/")
  end

  def run(argv)
    mode = %w[--turtle --jsonld].include?(argv.first) ? argv.shift : nil
    full  = !argv.delete("--full").nil?
    match = (i = argv.index("--match")) ? Regexp.new(argv.slice!(i, 2).last, Regexp::IGNORECASE) : nil
    paths = argv.empty? ? all_paths : argv.map { |p| File.expand_path(p) }
    records = paths.map { |p| record_for(p) }

    if mode
      records.each do |record|
        raise record.error if record.error
        if mode == "--turtle"
          puts record.graph.dump(:turtle, prefixes: {
            schema: "https://schema.org/", xsd: "http://www.w3.org/2001/XMLSchema#",
            hd: "https://www.huwdiprose.co.uk/ns/book#", old: "https://www.huwdiprose.co.uk/ns/deprecated#",
            unmapped: UNMAPPED,
          })
        else
          puts JSON.pretty_generate(JSON::LD::API.compact(record.document, { "@context" => context }).tap { |d| d["@context"] = "schema/book.context.jsonld" })
        end
      end
      return 0
    end

    detailed = !argv.empty?
    hits = Hash.new { |h, k| h[k] = [] } # [severity, message] => [[path, value], ...]
    failing = 0
    others = detailed ? (all_paths - paths).map { |p| record_for(p) } : []
    by_path = results_by_path(records, others: others)

    records.each do |record|
      name = File.basename(record.path)
      if record.error
        failing += 1
        hits[["Violation", "could not read: #{record.error.message}"]] << [relative(record.path), nil]
        puts "#{relative(record.path)}\n  Violation could not read: #{record.error.message}" if detailed
        next
      end
      results = by_path[record.path]
      failing += 1 if results.any? { |r| severity(r) == "Violation" }
      results.each { |r| hits[[severity(r), message(r)]] << [relative(record.path), shown_value(r)] }
      next unless detailed

      puts relative(record.path)
      puts(results.empty? ? "  conforms" : results.map { |r| "  #{describe(r)}" })
    end

    unless detailed
      reviews = records.count { |r| review?(r.path) }
      puts "#{records.size - reviews} books and #{reviews} reviews, #{failing} with violations\n\n"
      hits.select { |(_, msg), _| match.nil? || msg.match?(match) }
          .sort_by { |(sev, msg), where| [sev == "Violation" ? 0 : 1, -where.size, msg] }
          .each do |(sev, msg), where|
        puts format("%4d  %-9s %s", where.size, sev, msg)
        shown = full ? where : where.first(SAMPLE)
        shown.each { |path, value| puts "        #{path}#{value ? "  (#{value})" : ""}" }
        puts "        ... and #{where.size - shown.size} more (--full to list all)" if where.size > shown.size
      end
    end

    failing.zero? ? 0 : 1
  end
end

exit BookValidation.run(ARGV.dup) if $PROGRAM_NAME == __FILE__
