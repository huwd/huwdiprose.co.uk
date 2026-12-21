require "fileutils"
require "json"

module Builders
  # Publishes linked data for book reviews and the reading log (#261):
  #
  # - index.ttl and index.jsonld next to each review page's index.html,
  #   and next to /reading/'s
  # - the book vocabulary and its SHACL shapes at /ns/book.ttl and
  #   /ns/book.jsonld
  # - the JSON-LD embedded in each review page (linked_data_jsonld helper)
  # - <link rel="alternate"> discovery links, through rdf_alternates
  #
  # The functions/ handlers serve these from the pages' own URLs by
  # content negotiation; see docs/linked-data.md. Every representation
  # comes from BookGraph, so the HTML's embedded data, the Turtle and the
  # JSON-LD describe the same graph.
  class LinkedData < SiteBuilder
    ALTERNATES = [
      { "type" => "text/turtle", "file" => "index.ttl" },
      { "type" => "application/ld+json", "file" => "index.jsonld" },
    ].freeze
    VOCABULARY = "/ns/book".freeze

    def build
      # Runs after UnpublishEmptyBooks has decided which books have pages.
      hook :site, :post_read, priority: :low do |site|
        @graphs = nil
        @model = BookGraph.new(site_url: site.config.url, person: site.data.webid.person, person_name: site.data.webid.name)
        pages_with_data(site).each do |resource|
          resource.data.rdf_alternates = ALTERNATES.map do |alt|
            { "type" => alt["type"], "href" => "#{resource.relative_url}#{alt["file"]}" }
          end
        end
      end

      helper "linked_data_jsonld" do |resource|
        graph = graphs(site)[resource.relative_url] or next ""
        json = JSON.generate(@model.jsonld_hash(graph))
        # Inside <script>, "</" could end the element early.
        json.gsub("</", '<\/').html_safe
      end

      hook :site, :post_write do |site|
        graphs(site).each do |relative_url, graph|
          write(site, "#{relative_url}index.ttl", @model.turtle(graph))
          write(site, "#{relative_url}index.jsonld", @model.jsonld(graph))
        end
        vocabulary = vocabulary_graph(site)
        write(site, "#{VOCABULARY}.ttl", @model.turtle(vocabulary))
        write(site, "#{VOCABULARY}.jsonld", JSON.pretty_generate(JSON::LD::API.fromRdf(vocabulary)))
      end
    end

    private

    def books(site) = site.collections["books"].resources
    def reviews(site) = site.collections["reviews"]&.resources || []
    def reading_page(site) = site.collections["pages"].resources.find { |r| r.relative_url == "/reading/" }

    def pages_with_data(site)
      books(site).select { |book| book.data.has_review } + reviews(site) + [reading_page(site)].compact
    end

    # { page path => RDF::Graph }, built once per build.
    def graphs(site)
      @graphs ||= begin
        entries = entries_for(site)
        by_url = entries.to_h { |book, entry| [book.relative_url, entry] }
        result = {}

        entries.each do |book, entry|
          result[book.relative_url] = @model.review_page(entry) if entry.page
        end

        reviews(site).each do |review|
          covered = Array(review.data.books_reviewed).filter_map { |path| by_url[path] }
          result[review.relative_url] = @model.multi_review_page(@model.page_url(review.relative_url), review.data, covered)
        end

        if (reading = reading_page(site))
          finished = entries.select { |_, entry| entry.data["date_finished"] }
                            .sort_by { |_, entry| Time.parse(entry.data["date_finished"].to_s) }
                            .reverse.map(&:last)
          result[reading.relative_url] = @model.reading_page(finished, title: "Everything I've read")
        end
        result
      end
    end

    def entries_for(site)
      covering = {}
      reviews(site).each do |review|
        Array(review.data.books_reviewed).each { |path| covering[path] = "#{@model.page_url(review.relative_url)}#review" }
      end

      books(site).to_h do |book|
        page = @model.page_url(book.relative_url) if book.data.has_review
        entry = BookGraph::Entry.new(
          key: File.basename(book.relative_path.to_s, ".md"),
          data: book.data.to_h.transform_keys(&:to_s),
          page: page,
          review: page ? "#{page}#review" : covering[book.relative_url],
        )
        [book, entry]
      end
    end

    # The SHACL shapes, plus a declaration for every hd: term the
    # frontmatter context maps, so each term's IRI resolves to something.
    def vocabulary_graph(site)
      root = site.root_dir
      graph = RDF::Graph.load(File.join(root, "schema/book.shapes.ttl"))
      context = JSON.parse(File.read(File.join(root, "schema/book.context.jsonld")))["@context"]
      base = context.fetch("hd")
      ontology = RDF::URI("#{site.config.url.chomp("/")}#{VOCABULARY}")
      graph << [ontology, RDF.type, RDF::OWL.Ontology]
      graph << [ontology, RDF::RDFS.label, "Huw Diprose's book record vocabulary"]
      graph << [RDF::URI("#{base}BookRecord"), RDF.type, RDF::RDFS.Class]
      graph << [RDF::URI("#{base}BookRecord"), RDF::RDFS.isDefinedBy, ontology]
      hd_terms(context).each do |term|
        iri = RDF::URI("#{base}#{term}")
        graph << [iri, RDF.type, RDF.Property]
        graph << [iri, RDF::RDFS.label, term]
        graph << [iri, RDF::RDFS.isDefinedBy, ontology]
      end
      graph
    end

    def hd_terms(context)
      context.flat_map do |key, definition|
        next [] if key.start_with?("@")

        iri = definition.is_a?(Hash) ? definition["@id"] : definition
        own = iri.is_a?(String) && iri.start_with?("hd:") ? [iri.delete_prefix("hd:")] : []
        nested = definition.is_a?(Hash) && definition["@context"] ? hd_terms(definition["@context"]) : []
        own + nested
      end.uniq.sort
    end

    def write(site, relative_path, content)
      path = site.in_dest_dir(relative_path)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end
end
