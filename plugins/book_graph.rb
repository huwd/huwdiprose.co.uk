require "json/ld"
require "rdf"
require "rdf/turtle"
require "time"

# The published linked-data graph for book reviews and the reading log
# (issue #261). One model feeds every representation: the Turtle and
# JSON-LD companions written next to each page, and the JSON-LD embedded
# in the page's HTML, so they can't drift apart.
#
# Each reviewed book page describes separate nodes:
#
#   <page>          schema:WebPage, the document itself
#   <page#review>   schema:Review, by Huw (his WebID), with its rating
#   <page#book>     schema:Book, the work, sameAs its Wikidata entity
#   <page#edition-N> schema:Book, each copy Huw read, sameAs its edition
#   <page#reading>  schema:ReadAction, Huw reading those copies, with dates
#
# Books without a page of their own (reading-log stubs) live on /reading/
# as fragments - /reading/#<file name>, -reading and -edition-N - so the
# data never implies a URL the site doesn't serve. A stub's file name can
# change when it is finished or reviewed, and then its IRIs move: that is
# a known limit of this spike.
#
# Frontmatter keeps Wikidata page URLs (/wiki/Q…); the graph uses entity
# IRIs (/entity/Q…). Anything that isn't a complete QID is left out, never
# published as a placeholder. Book authors are named people (blank nodes);
# the review's author is always Huw's WebID, so the two can't be confused.
class BookGraph
  SCHEMA = RDF::Vocabulary.new("https://schema.org/")
  WDT    = RDF::Vocabulary.new("http://www.wikidata.org/prop/direct/")
  WD     = "http://www.wikidata.org/entity/".freeze
  XSD    = RDF::Vocabulary.new("http://www.w3.org/2001/XMLSchema#")
  QID    = %r{\Ahttps?://(?:www\.)?wikidata\.org/(?:wiki|entity)/(Q[1-9]\d*)\z}

  FORMATS = {
    "audiobook" => "AudiobookFormat",
    "digital book" => "EBook",
    "ebook" => "EBook",
    "paperback" => "Paperback",
    "hardcover" => "Hardcover",
  }.freeze

  PREFIXES = {
    schema: SCHEMA.to_uri.to_s,
    wd: WD,
    wdt: WDT.to_uri.to_s,
    xsd: XSD.to_uri.to_s,
  }.freeze

  # Inline, so readers never fetch a remote context. Terms typed as dates
  # compact to plain strings, which is what schema.org consumers expect.
  CONTEXT = {
    "@vocab" => SCHEMA.to_uri.to_s,
    "schema" => SCHEMA.to_uri.to_s,
    "wd" => WD,
    "wdt" => WDT.to_uri.to_s,
    "xsd" => XSD.to_uri.to_s,
    "subtitle" => WDT.P1680.to_s,
    "startTime" => { "@type" => "xsd:dateTime" },
    "endTime" => { "@type" => "xsd:dateTime" },
    "datePublished" => { "@type" => "xsd:dateTime" },
    "duration" => { "@type" => "xsd:duration" },
    "sameAs" => { "@type" => "@id" },
    "bookFormat" => { "@type" => "@vocab" },
    "actionStatus" => { "@type" => "@vocab" },
  }.freeze

  # One book, as the site knows it. `page` is its own review page's URL,
  # when it has one; `review` is the IRI of the review that covers it, on
  # its own page or in a multi-book review.
  Entry = Struct.new(:key, :data, :page, :review, keyword_init: true)

  attr_reader :site_url, :person, :person_name

  def initialize(site_url:, person:, person_name:)
    @site_url = site_url.to_s.chomp("/")
    @person = RDF::URI(person)
    @person_name = person_name.to_s
  end

  def reading_url = "#{site_url}/reading/"

  def page_url(relative_url) = "#{site_url}#{relative_url}"

  def book_iri(entry)    = node(entry, "book", "")
  def reading_iri(entry) = node(entry, "reading", "-reading")
  def edition_iri(entry, n) = node(entry, "edition-#{n}", "-edition-#{n}")

  # A review page for one book.
  def review_page(entry)
    graph = RDF::Graph.new
    page = RDF::URI(entry.page)
    review = RDF::URI(entry.review)
    graph << [page, RDF.type, SCHEMA.WebPage]
    graph << [page, SCHEMA.name, entry.data["title"].to_s]
    graph << [page, SCHEMA.mainEntity, review]
    graph << [page, SCHEMA.about, book_iri(entry)]
    describe_review(graph, review, page, entry.data, [entry])
    describe_book(graph, entry)
    graph
  end

  # A review page covering several books (src/_reviews).
  def multi_review_page(page_url, data, entries)
    graph = RDF::Graph.new
    page = RDF::URI(page_url)
    review = RDF::URI("#{page_url}#review")
    graph << [page, RDF.type, SCHEMA.WebPage]
    graph << [page, SCHEMA.name, data["title"].to_s]
    graph << [page, SCHEMA.mainEntity, review]
    describe_review(graph, review, page, data, entries)
    entries.each { |entry| describe_book(graph, entry) }
    graph
  end

  # /reading/: every finished book, newest first as the page lists them.
  def reading_page(entries, title:)
    graph = RDF::Graph.new
    page = RDF::URI(reading_url)
    list = RDF::URI("#{reading_url}#books")
    graph << [page, RDF.type, SCHEMA.CollectionPage]
    graph << [page, SCHEMA.name, title.to_s]
    graph << [page, SCHEMA.mainEntity, list]
    graph << [list, RDF.type, SCHEMA.ItemList]
    graph << [list, SCHEMA.numberOfItems, entries.size]
    entries.each do |entry|
      graph << [list, SCHEMA.itemListElement, book_iri(entry)]
      describe_book(graph, entry)
    end
    graph
  end

  def turtle(graph)
    RDF::Turtle::Writer.buffer(prefixes: PREFIXES) { |writer| writer << graph }
  end

  def jsonld_hash(graph)
    expanded = JSON::LD::API.fromRdf(graph, useNativeTypes: true)
    JSON::LD::API.compact(expanded, CONTEXT)
  end

  def jsonld(graph) = JSON.pretty_generate(jsonld_hash(graph))

  private

  def node(entry, page_fragment, reading_suffix)
    iri = entry.page ? "#{entry.page}##{page_fragment}" : "#{reading_url}##{entry.key}#{reading_suffix}"
    RDF::URI(iri).tap { |uri| raise ArgumentError, "invalid IRI #{iri.inspect}" unless uri.valid? }
  end

  # Huw's WebID, named in every graph: consumers such as search engines
  # want a review's author to have a name, not just an identifier.
  def describe_person(graph)
    graph << [person, RDF.type, SCHEMA.Person]
    graph << [person, SCHEMA.name, person_name]
  end

  def describe_review(graph, review, page, data, entries)
    describe_person(graph)
    graph << [review, RDF.type, SCHEMA.Review]
    graph << [review, SCHEMA.author, person]
    graph << [review, SCHEMA.mainEntityOfPage, page]
    entries.each { |entry| graph << [review, SCHEMA.itemReviewed, book_iri(entry)] }
    graph << [review, SCHEMA.datePublished, date_time(data["date"])] if data["date"]
    return unless (value = data["rating"]).is_a?(Numeric)

    rating = RDF::URI("#{page}#rating")
    graph << [review, SCHEMA.reviewRating, rating]
    graph << [rating, RDF.type, SCHEMA.Rating]
    graph << [rating, SCHEMA.ratingValue, value]
    graph << [rating, SCHEMA.bestRating, 5]
    graph << [rating, SCHEMA.worstRating, 1]
  end

  def describe_book(graph, entry)
    data = entry.data
    book = book_iri(entry)
    graph << [book, RDF.type, SCHEMA.Book]
    graph << [book, SCHEMA.name, data["title"].to_s]
    graph << [book, WDT.P1680, data["subtitle"].to_s] if data["subtitle"]
    Array(data["authors"]).each { |name| person_node(graph, book, SCHEMA.author, name) }
    same_as(graph, book, data["work_iri"])
    graph << [book, SCHEMA.review, RDF::URI(entry.review)] if entry.review

    editions = Array(data["formats"]).each_with_index.map do |format, i|
      describe_edition(graph, entry, book, format, i + 1)
    end
    describe_reading(graph, entry, editions.empty? ? [book] : editions)
  end

  def describe_edition(graph, entry, book, format, n)
    edition = edition_iri(entry, n)
    kind = FORMATS[format["type"].to_s.downcase]
    graph << [edition, RDF.type, kind == "AudiobookFormat" ? SCHEMA.Audiobook : SCHEMA.Book]
    graph << [edition, SCHEMA.exampleOfWork, book]
    graph << [book, SCHEMA.workExample, edition]
    graph << [edition, SCHEMA.bookFormat, SCHEMA[kind]] if kind
    same_as(graph, edition, format["edition_iri"])
    graph << [edition, SCHEMA.isbn, format["isbn13"].to_s] if format["isbn13"]
    graph << [edition, SCHEMA.numberOfPages, format["pages"]] if format["pages"].is_a?(Integer)
    graph << [edition, SCHEMA.inLanguage, format["language"].to_s] if format["language"]
    if (duration = iso_duration(format["runtime"]))
      graph << [edition, SCHEMA.duration, RDF::Literal(duration, datatype: XSD.duration)]
    end
    Array(format["narrators"]).each { |name| person_node(graph, edition, SCHEMA.readBy, name) }
    Array(format["translators"]).each { |name| person_node(graph, edition, SCHEMA.translator, name) }
    Array(format["editors"]).each { |name| person_node(graph, edition, SCHEMA.editor, name) }
    if (publisher = format.dig("publisher", "name"))
      org = RDF::Node.new
      graph << [edition, SCHEMA.publisher, org]
      graph << [org, RDF.type, SCHEMA.Organization]
      graph << [org, SCHEMA.name, publisher.to_s]
    end
    edition
  end

  def describe_reading(graph, entry, objects)
    data = entry.data
    reading = reading_iri(entry)
    describe_person(graph)
    graph << [reading, RDF.type, SCHEMA.ReadAction]
    graph << [reading, SCHEMA.agent, person]
    objects.each { |object| graph << [reading, SCHEMA.object, object] }
    graph << [reading, SCHEMA.startTime, date_time(data["date_started"])] if data["date_started"]
    if data["date_finished"]
      graph << [reading, SCHEMA.endTime, date_time(data["date_finished"])]
      graph << [reading, SCHEMA.actionStatus, SCHEMA.CompletedActionStatus]
    else
      graph << [reading, SCHEMA.actionStatus, SCHEMA.ActiveActionStatus]
    end
  end

  def person_node(graph, subject, predicate, name)
    who = RDF::Node.new
    graph << [subject, predicate, who]
    graph << [who, RDF.type, SCHEMA.Person]
    graph << [who, SCHEMA.name, name.to_s]
  end

  def same_as(graph, subject, wikidata_url)
    qid = QID.match(wikidata_url.to_s)&.[](1) or return
    graph << [subject, SCHEMA.sameAs, RDF::URI("#{WD}#{qid}")]
  end

  # Dates are quoted in some files and bare in others; YAML gives a String
  # or a Time. Both normalise to a UTC xsd:dateTime.
  def date_time(value)
    RDF::Literal(Time.parse(value.to_s).utc.iso8601, datatype: XSD.dateTime)
  end

  # "8 hours and 56 minutes" => "PT8H56M"; anything else is left out.
  def iso_duration(runtime)
    text = runtime.to_s.strip
    return nil unless text.match?(/\A(\d+ hours?)?( and )?(\d+ minutes?)?\z/) && !text.empty?

    hours = text[/(\d+) hours?/, 1]
    minutes = text[/(\d+) minutes?/, 1]
    "PT#{"#{hours}H" if hours}#{"#{minutes}M" if minutes}"
  end
end
