require 'net/http'
require 'json'
require 'uri'
require_relative 'user_agent'

# Scores Wikidata items for evidence of notability, following the
# detectors of Bovlb's wd-notability tool, which Wikidata administrators
# use to find items at risk of deletion:
# https://wd-notability.toolforge.org/detectors.md
#
#   N1   sitelinks       a Wikipedia (or sister project) page
#   N2a  identifiers     an external identifier; online accounts are weak
#   N2b  sources         a reference URL, "described by source" or
#                        "described at URL"; "stated in" alone is weak
#   N2   both of N2a and N2b; one without the other is "partial"
#   N3   structural      linked from an item that passes N1 or N2
#
# Levels, weakest first: none, partial-weak, partial-strong, weak, strong.
# The tool's own rules are richer; this covers what book, edition and
# person items use. It only reads.
class Notability
  API    = "https://www.wikidata.org/w/api.php"
  LEVELS = %w[none partial-weak partial-strong weak strong].freeze

  ONLINE_ACCOUNT_ID = "Q105388954"
  WEAK_ID_PROPS     = %w[P625 P281 P856 P963 P6375 P1433 P1957 P996 P953 P2888].freeze
  STRONG_SOURCE_IN_REFERENCE = %w[P854 P1065 P1343].freeze
  STRONG_SOURCE_CLAIMS       = %w[P973 P1343 P854].freeze
  WEAK_SOURCE_PROPS          = %w[P248 P856 P1441 P4656 P2699].freeze
  SISTER_PROJECT = /wiki(voyage|source|quote|news|books|versity|species|tionary)?\z/

  Result = Struct.new(:qid, :label, :n1, :n2a, :n2b, :n2, :n3, :overall, :inlinks, keyword_init: true) do
    # Bovlb's lenient filter: anything above "none" is an indication.
    def indicated? = overall != "none"
    def strong?    = overall == "strong"
  end

  def self.best(*levels) = levels.max_by { |l| LEVELS.index(l) }
  def self.weakest(a, b) = LEVELS.index(a) < LEVELS.index(b) ? a : b

  # Combine identifier and source levels into N2.
  def self.n2(n2a, n2b)
    if n2a != "none" && n2b != "none" then weakest(n2a, n2b)
    elsif n2a != "none" || n2b != "none" then "partial-#{best(n2a, n2b)}"
    else "none"
    end
  end

  def initialize(http: nil, pause: 0.2)
    @http     = http || method(:get_json)
    @pause    = pause
    @entities = {}
    @props    = {}
  end

  # Score each QID. Returns { qid => Result }.
  def score(qids, &progress)
    fetch_entities(qids)
    qids.each_with_index.to_h do |qid, i|
      progress&.call(i + 1, qids.size, qid)
      [qid, score_one(qid)]
    end
  end

  # Score proposed statements for an item that does not exist yet, in the
  # pipeline's JSON format ({ "property", "value_type", "value",
  # "references" => [{ "P854" => url, ... }] }). Returns [n2a, n2b, n2].
  def proposal(statements)
    fetch_props(statements.map { |s| s['property'] } +
                statements.flat_map { |s| Array(s['references']).flat_map(&:keys) })
    n2a = statements.map { |s| identifier_level(s['property']) }.reduce("none") { |a, b| self.class.best(a, b) }
    refs = statements.flat_map { |s| Array(s['references']).flat_map(&:keys) }
    n2b = source_level(statements.map { |s| s['property'] }, refs)
    [n2a, n2b, self.class.n2(n2a, n2b)]
  end

  private

  def score_one(qid)
    e = @entities[qid]
    return Result.new(qid:, n1: "none", n2a: "none", n2b: "none", n2: "none", n3: "none", overall: "none", inlinks: 0) unless e && e["claims"]

    n1, n2a, n2b, n2 = intrinsic(e)
    linkers = backlinks(qid)
    fetch_entities(linkers)
    n3 = if linkers.size >= 100 then "strong"
         else
           linkers.map { |l| @entities[l] ? self.class.best(*intrinsic(@entities[l]).values_at(0, 3)) : "none" }
                  .reject { |l| l.start_with?("partial") }
                  .reduce("none") { |a, b| self.class.best(a, b) }
         end
    Result.new(qid:, label: e.dig("labels", "en", "value"), n1:, n2a:, n2b:, n2:, n3:,
               overall: self.class.best(n1, n2, n3), inlinks: linkers.size)
  end

  def intrinsic(e)
    sitelinks = (e["sitelinks"] || {}).keys
    n1 = if sitelinks.any? { |k| k.match?(SISTER_PROJECT) && k != "commonswiki" } then "strong"
         elsif sitelinks.any? then "weak"
         else "none"
         end
    claims = e["claims"] || {}
    fetch_props(claims.keys)
    n2a  = claims.keys.map { |p| identifier_level(p) }.reduce("none") { |a, b| self.class.best(a, b) }
    refs = claims.values.flatten.flat_map { |c| Array(c["references"]) }.flat_map { |r| r["snaks"].keys }
    n2b  = source_level(claims.keys, refs)
    [n1, n2a, n2b, self.class.n2(n2a, n2b)]
  end

  def identifier_level(prop)
    info = @props[prop] || {}
    if info[:type] == "external-id" then info[:online_account] ? "weak" : "strong"
    elsif WEAK_ID_PROPS.include?(prop) || info[:type] == "url" then "weak"
    else "none"
    end
  end

  def source_level(claim_props, reference_props)
    return "strong" if (claim_props & STRONG_SOURCE_CLAIMS).any? || (reference_props & STRONG_SOURCE_IN_REFERENCE).any?
    return "weak" if ((claim_props + reference_props) & WEAK_SOURCE_PROPS).any?

    "none"
  end

  def fetch_entities(ids)
    (ids.uniq - @entities.keys).each_slice(50) do |batch|
      data = @http.call(action: "wbgetentities", ids: batch.join("|"), props: "claims|sitelinks|labels", languages: "en")
      @entities.merge!(data["entities"] || {})
      sleep @pause
    end
  end

  def fetch_props(pids)
    (pids.uniq - @props.keys).each_slice(50) do |batch|
      data = @http.call(action: "wbgetentities", ids: batch.join("|"), props: "datatype|claims")
      (data["entities"] || {}).each do |pid, e|
        p31 = Array(e.dig("claims", "P31")).map { |c| c.dig("mainsnak", "datavalue", "value", "id") }
        @props[pid] = { type: e["datatype"], online_account: p31.include?(ONLINE_ACCOUNT_ID) }
      end
      sleep @pause
    end
  end

  def backlinks(qid)
    data = @http.call(action: "query", list: "backlinks", bltitle: qid, blnamespace: 0, bllimit: 100)
    sleep @pause / 2
    Array(data.dig("query", "backlinks")).map { |b| b["title"] }
  end

  # Network blips (DNS, timeouts, resets) are retried with backoff, so a
  # long audit does not die part-way through.
  NETWORK_ERRORS = [SocketError, Socket::ResolutionError, Timeout::Error, Errno::ECONNRESET,
                    Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Net::OpenTimeout, Net::ReadTimeout,
                    OpenSSL::SSL::SSLError, JSON::ParserError].freeze

  ATTEMPTS = 5

  # Takes the request parameters as one positional hash: callers pass
  # them as keywords, and a keyword parameter here would swallow them.
  def get_json(params)
    uri = URI(API)
    uri.query = URI.encode_www_form(params.merge(format: "json"))
    tries = 0
    begin
      JSON.parse(Net::HTTP.get(uri, { "User-Agent" => UserAgent.header }))
    rescue *NETWORK_ERRORS => e
      tries += 1
      raise if tries >= ATTEMPTS

      warn "\n  #{e.class}: retrying in #{2**tries}s"
      sleep 2**tries
      retry
    end
  end
end
