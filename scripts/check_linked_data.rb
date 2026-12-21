# Verifies the linked-data contract in docs/linked-data.md (#261).
#
#   ruby scripts/check_linked_data.rb --build [output]     # built files only
#   ruby scripts/check_linked_data.rb <base_url> [page]    # a running site
#
# Build mode checks every review page and /reading/: the Turtle, the
# JSON-LD and the JSON-LD embedded in the HTML must parse and be the same
# graph, with only absolute IRIs, no Wikidata placeholders and no www
# identifiers. HTTP mode works against `wrangler pages dev`, a Pages
# preview or the custom domain, and exercises negotiation on one review
# page (the newest in the build, unless given) plus /reading/ and /ns/book.
#
# As in check_webid.rb, RDF is parsed against the host actually fetched,
# so a relative IRI fails here instead of resolving correctly only in
# production, and JSON-LD is parsed without loading remote documents.

require 'json'
require 'stringio'
require 'net/http'
require 'uri'
require 'rdf'
require 'rdf/turtle'
require 'rdf/isomorphic'
require 'json/ld'

SITE = 'https://huwdiprose.co.uk'.freeze
PERSON = RDF::URI("#{SITE}/profile#me")
SCHEMA = RDF::Vocabulary.new('https://schema.org/')
BROWSER_ACCEPT = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'.freeze
EMBEDDED = %r{<script type="application/ld\+json">(.*?)</script>}m

$failures = 0

def check(description)
  ok = yield
  puts "  #{ok ? 'ok  ' : 'FAIL'} #{description}"
  $failures += 1 unless ok
rescue StandardError => e
  puts "  FAIL #{description} (#{e.class}: #{e.message})"
  $failures += 1
end

def parse_turtle(body, base_uri)
  RDF::Graph.new << RDF::Turtle::Reader.new(body, base_uri: base_uri, validate: true)
end

NO_REMOTE_DOCUMENTS = lambda do |url, **|
  raise JSON::LD::JsonLdError::LoadingDocumentFailed, "refusing to load remote document #{url}"
end

def parse_jsonld(body, base_uri)
  RDF::Graph.new.tap do |graph|
    JSON::LD::API.toRdf(JSON.parse(body), base: base_uri, documentLoader: NO_REMOTE_DOCUMENTS) do |statement|
      graph << statement
    end
  end
end

def iris(graph)
  graph.each_statement.flat_map { |s| [s.subject, s.predicate, s.object] }.select(&:uri?).map(&:to_s).uniq
end

# Checks that hold for any published graph.
def hygiene_checks(graph, label)
  all = iris(graph)
  check("#{label}: only absolute #{SITE} or external IRIs") { all.none? { |i| i.include?('.invalid') || i.include?('localhost') } }
  check("#{label}: no www identifiers") { all.none? { |i| i.start_with?('https://www.huwdiprose.co.uk') } }
  check("#{label}: no Wikidata page URLs or placeholders") do
    all.none? { |i| i.include?('wikidata.org/wiki/') || i.match?(%r{wikidata\.org/entity/Q?\z}) }
  end
end

def review_checks(graph, page, label)
  review = RDF::URI("#{page}#review")
  check("#{label}: #{review} is a schema:Review") { graph.has_statement?(RDF::Statement(review, RDF.type, SCHEMA.Review)) }
  check("#{label}: the review's author is the WebID, named") do
    graph.has_statement?(RDF::Statement(review, SCHEMA.author, PERSON)) && graph.query([PERSON, SCHEMA.name, nil]).any?
  end
  books = graph.query([review, SCHEMA.itemReviewed, nil]).map(&:object)
  check("#{label}: reviews at least one book, each described as a schema:Book") do
    books.any? && books.all? { |b| graph.has_statement?(RDF::Statement(b, RDF.type, SCHEMA.Book)) }
  end
  check("#{label}: book authors are not the review's author") do
    books.all? { |b| !graph.has_statement?(RDF::Statement(b, SCHEMA.author, PERSON)) }
  end
end

def build_mode(dir)
  puts "Build output: #{dir}"
  pages = Dir[File.join(dir, 'review/book/**/index.ttl')].map { |f| File.dirname(f) }.sort
  check('review pages have linked data') { pages.size > 50 }
  check('every review page has its data files') do
    Dir[File.join(dir, 'review/book/*/*/*/*/index.html')].all? { |html| File.exist?(html.sub(/index\.html\z/, 'index.ttl')) }
  end

  (pages + [File.join(dir, 'reading')]).each do |page_dir|
    path = "#{page_dir.delete_prefix(dir)}/"
    page = "#{SITE}#{path}"
    base = "https://build.invalid#{path}"
    label = path
    turtle = parse_turtle(File.read(File.join(page_dir, 'index.ttl')), "#{base}index.ttl")
    jsonld = parse_jsonld(File.read(File.join(page_dir, 'index.jsonld')), "#{base}index.jsonld")
    html = File.read(File.join(page_dir, 'index.html'))
    failures_before = $failures
    quietly = path != '/reading/' && pages.index(page_dir).to_i.positive?
    run = lambda do
      check("#{label}: Turtle and JSON-LD are the same graph") { turtle.isomorphic_with?(jsonld) }
      check("#{label}: advertises both alternates") do
        html.include?(%(<link rel="alternate" type="text/turtle" href="#{path}index.ttl" />)) &&
          html.include?(%(<link rel="alternate" type="application/ld+json" href="#{path}index.jsonld" />))
      end
      hygiene_checks(turtle, label)
      if path == '/reading/'
        list = RDF::URI("#{page}#books")
        check("#{label}: numberOfItems matches the listed books") do
          count = graph_count = turtle.query([list, SCHEMA.itemListElement, nil]).count
          turtle.query([list, SCHEMA.numberOfItems, nil]).first.object.to_i == count && graph_count.positive?
        end
      else
        embedded = html[EMBEDDED, 1]
        check("#{label}: embedded JSON-LD is the same graph") do
          embedded && parse_jsonld(embedded, page).isomorphic_with?(turtle)
        end
        review_checks(turtle, page, label)
      end
    end
    if quietly
      # Report each further page as one line unless something fails.
      out = $stdout
      $stdout = StringIO.new
      run.call
      captured = $stdout.string
      $stdout = out
      $failures > failures_before ? puts(captured) : nil
    else
      run.call
    end
  end
  puts "  ok   #{pages.size} review pages and /reading/ checked" if $failures.zero?

  vocab_ttl = parse_turtle(File.read(File.join(dir, 'ns/book.ttl')), 'https://build.invalid/ns/book.ttl')
  vocab_jsonld = parse_jsonld(File.read(File.join(dir, 'ns/book.jsonld')), 'https://build.invalid/ns/book.jsonld')
  check('/ns/book: Turtle and JSON-LD are the same graph') { vocab_ttl.isomorphic_with?(vocab_jsonld) }
  check('/ns/book: declares the ontology') do
    vocab_ttl.has_statement?(RDF::Statement(RDF::URI("#{SITE}/ns/book"), RDF.type, RDF::OWL.Ontology))
  end
  %w[functions/review/book/[[path]].js functions/reading/[[path]].js functions/ns/book.js lib/linked_data.js].each do |file|
    check("#{file} exists") { File.exist?(file) }
  end
end

def request(uri, accept: nil, method: Net::HTTP::Get, headers: {})
  req = method.new(uri)
  req['Accept'] = accept if accept
  req['User-Agent'] = 'huwdiprose-linked-data-check'
  headers.each { |k, v| req[k] = v }
  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 10, read_timeout: 30) do |http|
    http.request(req)
  end
end

def type_of(response) = response['content-type'].to_s.split(';').first.to_s
def varies?(response) = response['vary'].to_s.split(/,\s*/).map(&:downcase).include?('accept')

def negotiation_checks(url, label, cases)
  cases.each do |accept, status, type|
    r = request(URI(url), accept: accept)
    check("#{label} Accept #{accept.inspect}: #{status} #{type}") { r.code == status.to_s && type_of(r) == type }
    check("#{label} Accept #{accept.inspect}: Vary: Accept") { varies?(r) }
  end
end

def http_mode(base, sample)
  base = base.chomp('/')
  sample ||= Dir['output/review/book/*/*/*/*/index.ttl'].max&.then { |f| "#{File.dirname(f).delete_prefix('output')}/" }
  abort 'No review page to check: build the site or name one' unless sample
  puts "Site: #{base}, sample review: #{sample}"
  page = "#{base}#{sample}"

  negotiation_checks(page, sample, [
    [BROWSER_ACCEPT, 200, 'text/html'],
    [nil, 200, 'text/html'],
    ['*/*', 200, 'text/html'],
    ['text/turtle', 200, 'text/turtle'],
    ['application/ld+json', 200, 'application/ld+json'],
    ['text/turtle;charset=utf-8', 200, 'text/turtle'],
    ['application/ld+json;profile="http://www.w3.org/ns/json-ld#compacted"', 200, 'application/ld+json'],
    ['text/turtle;q=0.5, application/ld+json', 200, 'application/ld+json'],
    ['application/ld+json, text/turtle', 200, 'text/turtle'],
    ['text/html;q=0, */*', 200, 'text/turtle'],
    ['text/*', 200, 'text/html'],
    ['application/rdf+xml', 406, 'text/plain'],
    ['application/json', 406, 'text/plain'],
    ['text/turtle;q=0', 406, 'text/plain'],
  ])

  turtle = request(URI(page), accept: 'text/turtle')
  jsonld = request(URI(page), accept: 'application/ld+json')
  html = request(URI(page), accept: BROWSER_ACCEPT)
  t_graph = parse_turtle(turtle.body, page)
  check('negotiated Turtle and JSON-LD are the same graph') { t_graph.isomorphic_with?(parse_jsonld(jsonld.body, page)) }
  check('embedded JSON-LD in the HTML is the same graph') do
    parse_jsonld(html.body[EMBEDDED, 1], page).isomorphic_with?(t_graph)
  end
  review_checks(t_graph, "#{SITE}#{sample}", 'negotiated Turtle')
  hygiene_checks(t_graph, 'negotiated Turtle')
  [['Turtle', turtle], ['JSON-LD', jsonld], ['HTML', html]].each do |name, r|
    check("#{name}: public CORS") { r['access-control-allow-origin'] == '*' }
    check("#{name}: Link advertises both data formats") do
      r['link'].to_s.include?('type="text/turtle"') && r['link'].to_s.include?('type="application/ld+json"')
    end
  end
  # Deployed Pages sends no ETag on HTML (local wrangler does), so only
  # the data formats must have one; HTML is revalidated when it has one.
  [['Turtle', turtle], ['JSON-LD', jsonld]].each do |name, r|
    check("#{name}: has an ETag") { !r['etag'].to_s.empty? }
  end
  check('each representation has its own ETag') do
    etags = [turtle, jsonld, html].map { |r| r['etag'] }.compact
    etags.size >= 2 && etags.uniq.size == etags.size
  end

  %w[text/turtle application/ld+json text/html].each do |accept|
    etag = request(URI(page), accept: accept)['etag']
    if etag.nil? && accept == 'text/html'
      puts '  note HTML has no ETag here (deployed Pages omits it), so no 304 check'
      next
    end
    again = request(URI(page), accept: accept, headers: { 'If-None-Match' => etag })
    check("#{accept}: If-None-Match with its own ETag gives 304") { again.code == '304' && again.body.to_s.empty? }
  end
  cross = request(URI(page), accept: 'text/html', headers: { 'If-None-Match' => turtle['etag'].to_s })
  check("HTML request with the Turtle ETag isn't validated (200 HTML)") { cross.code == '200' && type_of(cross) == 'text/html' }

  head = request(URI(page), accept: 'text/turtle', method: Net::HTTP::Head)
  check('HEAD: 200 Turtle, no body, same ETag as GET') do
    head.code == '200' && type_of(head) == 'text/turtle' && head.body.to_s.empty? && head['etag'] == turtle['etag']
  end

  %w[index.ttl index.jsonld].each do |file|
    direct = request(URI("#{page}#{file}"), accept: 'text/html')
    expected = file.end_with?('ttl') ? 'text/turtle' : 'application/ld+json'
    check("#{sample}#{file}: served as #{expected} whatever Accept says") { direct.code == '200' && type_of(direct) == expected }
  end

  no_slash = request(URI(page.chomp('/')), accept: 'text/turtle')
  check('page without trailing slash: 308 to the slashed URL, for data too') do
    no_slash.code == '308' && URI.join(page, no_slash['location']).path == sample
  end
  # Pages skips _redirects for requests a Function handles; the Function
  # must still send a moved review's old URL on, whatever format is asked.
  old_path, new_path = File.readlines('src/_redirects').map(&:split).find { |from, *| from&.start_with?('/review/book/') }
  if old_path
    %w[text/turtle text/html].each do |accept|
      moved = request(URI("#{base}#{old_path}"), accept: accept)
      check("moved review #{old_path} asked for as #{accept}: 301 to its new URL") do
        moved.code == '301' && URI.join(page, moved['location']).path == URI(new_path).path
      end
    end
  end

  missing = request(URI("#{base}/review/book/1999/01/01/no-such-book/"), accept: 'text/turtle')
  check('missing review asked for as Turtle: 404, not RDF or HTML') { missing.code == '404' && type_of(missing) == 'text/plain' }
  missing_html = request(URI("#{base}/review/book/1999/01/01/no-such-book/"), accept: BROWSER_ACCEPT)
  check('missing review asked for as HTML: 404') { missing_html.code == '404' }
  post = request(URI(page), method: Net::HTTP::Post)
  check('POST: 405') { post.code == '405' }
  options = request(URI(page), method: Net::HTTP::Options)
  check('CORS preflight (OPTIONS): 204 with Allow-Origin *') { options.code == '204' && options['access-control-allow-origin'] == '*' }

  reading = "#{base}/reading/"
  negotiation_checks(reading, '/reading/', [
    [BROWSER_ACCEPT, 200, 'text/html'],
    ['text/turtle', 200, 'text/turtle'],
    ['application/ld+json', 200, 'application/ld+json'],
    ['application/rdf+xml', 406, 'text/plain'],
  ])
  r_turtle = parse_turtle(request(URI(reading), accept: 'text/turtle').body, reading)
  check('/reading/: Turtle and JSON-LD are the same graph') do
    r_turtle.isomorphic_with?(parse_jsonld(request(URI(reading), accept: 'application/ld+json').body, reading))
  end
  check('/reading/: the sample review\'s book is listed') do
    r_turtle.has_statement?(RDF::Statement(RDF::URI("#{SITE}/reading/#books"), SCHEMA.itemListElement, RDF::URI("#{SITE}#{sample}#book")))
  end
  year = request(URI("#{base}/reading/#{Time.now.year}/"), accept: 'text/turtle')
  check('/reading/<year>/ is untouched by negotiation (static HTML, no Vary)') { type_of(year) == 'text/html' && !varies?(year) }

  vocab = "#{base}/ns/book"
  negotiation_checks(vocab, '/ns/book', [
    [nil, 200, 'text/turtle'],
    [BROWSER_ACCEPT, 200, 'text/turtle'],
    ['application/ld+json', 200, 'application/ld+json'],
    ['application/rdf+xml', 200, 'text/turtle'],
  ])
end

puts "Reader: rdf #{RDF::VERSION}, rdf-turtle #{RDF::Turtle::VERSION}, json-ld #{JSON::LD::VERSION}"
if ARGV[0] == '--build'
  build_mode(ARGV[1] || 'output')
else
  http_mode(ARGV[0] || 'http://localhost:8788', ARGV[1])
end

if $failures.zero?
  puts 'Linked-data checks passed.'
else
  abort "#{$failures} linked-data check(s) failed."
end
