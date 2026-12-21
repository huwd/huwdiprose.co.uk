require 'json'
require 'fileutils'
require_relative 'helpers'
require_relative 'frontmatter_updater'
require_relative 'wikidata_sparql'
require_relative 'notability'

class WikidataWriter
  include Helpers

  # Raised before creating an item whose proposal would not show strong
  # evidence of notability: a strong identifier and a strong source.
  class NotNotable < StandardError; end

  class CaptchaRequired < StandardError
    # Wikidata stops honouring skipcaptcha for accounts with fewer than 10
    # local edits or no recent edits; one edit through the website restores
    # it. Accounts with the bot right are exempt. See
    # https://www.mediawiki.org/wiki/Product_Safety_and_Integrity/hCaptcha
    HOW_TO_FIX = "Make one edit through the Wikidata website with this account: inactive accounts, " \
                 "and those with fewer than 10 Wikidata edits, lose skipcaptcha until they edit there. " \
                 "For lasting automation, use an account with the bot right."
  end

  ACCEPTED_DIR         = "_data/accepted_changes"
  ACCEPTED_EDITION_DIR = "_data/accepted_edition_changes"
  CALENDAR_MODEL       = "http://www.wikidata.org/entity/Q1985727"
  WIKIDATA_BASE        = "https://www.wikidata.org/wiki/"

  # ── Works ──────────────────────────────────────────────────────────────────

  def create!(slug)
    data = load_accepted(slug, ACCEPTED_DIR)
    raise "Expected create_work, got #{data['action']}" unless data['action'] == 'create_work'

    ensure_notable!(data, data.fetch('statements'))

    payload = {
      item: {
        labels:       { en: data.fetch('label_en') },
        descriptions: { en: data.fetch('description_en') },
        statements:   build_statements(data.fetch('statements'))
      },
      comment: data.fetch('edit_summary')
    }

    r = write { api.post_item(payload) }
    raise "Wikidata API error #{r.code}: #{r.body}" unless r.code.to_i == 201

    qid = r.parsed_content['id']
    FrontmatterUpdater.new(dry_run: false).update_work_iri(data['book_file'], qid)
    FileUtils.rm(accepted_path(slug, ACCEPTED_DIR))
    puts "✓ Created #{qid} — work_iri written to #{data['book_file']}"
    puts "  #{WIKIDATA_BASE}#{qid}"
    qid
  end

  def update!(slug)
    data = load_accepted(slug, ACCEPTED_DIR)
    raise "Expected patch_work, got #{data['action']}" unless data['action'] == 'patch_work'

    item_id = data.fetch('item_id')
    summary = data.fetch('edit_summary')

    data.fetch('statements').each do |stmt|
      payload = {
        statement: {
          property: { id: stmt['property'] },
          value: { type: 'value', content: build_value_content(stmt) }
        },
        comment: summary
      }
      r = write { api.post_item_statement(item_id, payload) }
      raise "Wikidata API error #{r.code}: #{r.body}" unless r.code.to_i == 201
      puts "  + #{stmt['property']} added to #{item_id}"
    end

    FileUtils.rm(accepted_path(slug, ACCEPTED_DIR))
    puts "✓ Patched #{item_id}"
    puts "  #{WIKIDATA_BASE}#{item_id}"
  end

  # ── Editions ───────────────────────────────────────────────────────────────

  def create_edition!(slug)
    data = load_accepted(slug, ACCEPTED_EDITION_DIR)
    raise "Expected create_edition, got #{data['action']}" unless data['action'] == 'create_edition'

    label       = data['label_en']       || data.fetch('book_title')
    description = data['description_en'] || edition_description(data)
    stmts_key   = data.key?('statements') ? 'statements' : 'proposed_statements'
    summary     = data['edit_summary']   || edition_summary(data)

    ensure_notable!(data, data.fetch(stmts_key))
    statements = build_statements(data.fetch(stmts_key))
    edition_qid = post_item_with_dedup(label, description, statements, summary, data)
    updater = FrontmatterUpdater.new(dry_run: false)
    updater.update_edition_iri(data['book_file'], edition_qid, format_index: data.fetch('format_index', 0))

    add_p747_to_work(data.fetch('work_qid'), edition_qid, summary)

    FileUtils.rm(accepted_path(slug, ACCEPTED_EDITION_DIR))
    puts "✓ Created edition #{edition_qid} — edition_iri written to #{data['book_file']}"
    puts "  #{WIKIDATA_BASE}#{edition_qid}"
    edition_qid
  end

  def frontmatter_only!(slug)
    data = load_accepted(slug, ACCEPTED_EDITION_DIR)
    raise "Expected frontmatter_only, got #{data['action']}" unless data['action'] == 'frontmatter_only'

    edition_qid = data['edition_qid'] || data.fetch('item_id')
    FrontmatterUpdater.new(dry_run: false).update_edition_iri(data['book_file'], edition_qid, format_index: data.fetch('format_index', 0))
    FileUtils.rm(accepted_path(slug, ACCEPTED_EDITION_DIR))
    puts "✓ Written edition_iri #{edition_qid} → #{data['book_file']}"
    puts "  #{WIKIDATA_BASE}#{edition_qid}"
  end

  def link_edition!(slug)
    data = load_accepted(slug, ACCEPTED_EDITION_DIR)
    raise "Expected link_edition, got #{data['action']}" unless data['action'] == 'link_edition'

    edition_qid = data.fetch('edition_qid')
    FrontmatterUpdater.new(dry_run: false).update_edition_iri(data['book_file'], edition_qid, format_index: data.fetch('format_index', 0))

    add_p747_to_work(data.fetch('work_qid'), edition_qid, data.fetch('edit_summary'))

    FileUtils.rm(accepted_path(slug, ACCEPTED_EDITION_DIR))
    puts "✓ Linked edition #{edition_qid} — edition_iri written to #{data['book_file']}"
    puts "  #{WIKIDATA_BASE}#{edition_qid}"
  end

  private

  def post_item_with_dedup(label, description, statements, summary, data)
    try_post = lambda do |desc|
      payload = {
        item: {
          labels:       { en: label },
          descriptions: { en: desc },
          statements:   statements
        },
        comment: summary
      }
      r = with_exponential_backoff(max_retries: 5, base_delay: 2.0) { write { api.post_item(payload) } }
      raise "Wikidata API error #{r.code}: #{r.body}" unless r.code.to_i == 201
      r.parsed_content['id']
    end

    begin
      try_post.call(description)
    rescue => e
      raise unless e.message.include?('item-label-description-duplicate')

      stmts    = data['proposed_statements'] || data['statements'] || []
      narrator = stmts.find { |s| s['property'] == 'P2438' }
      suffix   = narrator ? narrator['note'] : label
      new_desc = "#{description} (#{suffix})"
      warn "  ⚠ Duplicate label+description — retrying with #{new_desc.inspect}"
      try_post.call(new_desc)
    end
  end

  def edition_description(data)
    case data['edition_type']
    when 'audiobook' then 'audiobook'
    when 'print'     then 'print edition'
    else                  'edition'
    end
  end

  def edition_summary(data)
    authors = Array(data['book_authors']).first(2).join(', ')
    "Create #{data['edition_type']} edition of #{data['book_title']} (#{authors})"
  end

  def add_p747_to_work(work_qid, edition_qid, summary)
    existing = sparql.query("SELECT * WHERE { wd:#{work_qid} wdt:P747 wd:#{edition_qid} }")
    if existing.any?
      puts "  = P747 → #{edition_qid} already set on #{work_qid}, skipping"
      return
    end

    payload = {
      statement: {
        property: { id: 'P747' },
        value:    { type: 'value', content: edition_qid }
      },
      comment: summary
    }
    r = write { api.post_item_statement(work_qid, payload) }
    raise "Failed to add P747 to #{work_qid}: #{r.code} #{r.body}" unless r.code.to_i == 201
    puts "  + P747 → #{edition_qid} added to #{work_qid}"
  end

  def load_accepted(slug, dir)
    path = accepted_path(slug, dir)
    raise "No accepted change for '#{slug}' — expected #{path}" unless File.exist?(path)
    JSON.parse(File.read(path))
  end

  def accepted_path(slug, dir)
    File.join(dir, "#{slug}.json")
  end

  def build_statements(stmts)
    stmts.group_by { |s| s['property'] }.transform_values do |group|
      group.map do |s|
        statement = { property: { id: s['property'] }, value: build_value(s) }
        statement[:qualifiers] = s['qualifiers'].map { |q| { property: { id: q['property'] }, value: build_value(q) } } if s['qualifiers']
        statement[:references] = build_references(s['references']) if s['references']
        statement
      end
    end
  end

  # References come as [{ "P854" => url, "P813" => "+2026-12-19T00:00:00Z" }, ...]:
  # one hash per reference, one key per part. A value like a QID becomes an
  # item, a "+YYYY-MM-DDT00:00:00Z" string a day-precision date, a hash a
  # monolingual text, and anything else a string.
  def build_references(refs)
    refs.map do |ref|
      { parts: ref.map { |prop, value| { property: { id: prop }, value: { type: 'value', content: reference_content(value) } } } }
    end
  end

  def reference_content(value)
    case value
    when Hash then value
    when /\A\+\d{4}-\d{2}-\d{2}T00:00:00Z\z/ then { time: value, precision: 11, calendarmodel: CALENDAR_MODEL }
    else value
    end
  end

  # Refuse to create an item that would have no strong evidence of
  # notability (see scripts/support/notability.rb). A proposal can opt out
  # only with a written reason in "notability_override", which is printed
  # when the item is created.
  def ensure_notable!(data, statements)
    n2a, n2b, n2 = Notability.new.proposal(statements)
    return if n2 == 'strong'

    if (reason = data['notability_override'].to_s.strip).empty?
      raise NotNotable, "#{data['slug'] || data['book_title']}: proposal is #{n2} (identifiers #{n2a}, sources #{n2b}). " \
                        "Add a strong identifier (an ISBN, ASIN, OCLC or Open Library ID) and a reference URL " \
                        "before creating it. Nothing was written."
    end
    warn "  ⚠ creating with notability #{n2}: #{reason}"
  end

  # "somevalue" is Wikidata's "unknown value": someone holds the role but no
  # item names them. Pair it with an "object named as" (P1932) qualifier to
  # keep the name as printed, e.g. a narrator not yet on Wikidata.
  def build_value(stmt)
    return { type: 'somevalue' } if stmt['value_type'] == 'somevalue'

    { type: 'value', content: build_value_content(stmt) }
  end

  def build_value_content(stmt)
    case stmt['value_type']
    when 'qid', 'string'
      stmt['value']
    when 'monolingual_text'
      stmt['value']
    when 'time'
      {
        time:          stmt['value'],
        precision:     stmt.fetch('precision'),
        calendarmodel: CALENDAR_MODEL
      }
    when 'quantity'
      {
        amount: "+#{stmt['value']}",
        unit:   "http://www.wikidata.org/entity/#{stmt.fetch('unit')}"
      }
    else
      raise "Unknown value_type '#{stmt['value_type']}' in statement #{stmt.inspect}"
    end
  end

  def api
    @api ||= wikidata_rest_client
  end

  # Since 2026-12-01 Wikidata requires an hCaptcha on API edits by accounts
  # without the skipcaptcha right, and a script cannot solve one. Check the
  # account once, before the first write, and stop with an explanation
  # rather than failing part-way through. Reads are unaffected.
  # https://www.wikidata.org/wiki/Wikidata:REST_API
  # Seconds between edits. Wikidata rate-limits scripts that edit as fast
  # as they can; WIKIDATA_EDIT_PAUSE overrides the default.
  def edit_pause = Float(ENV.fetch('WIKIDATA_EDIT_PAUSE', '1'))

  # Rate-limited edits are retried after waits that double from
  # RATE_LIMIT_FIRST_WAIT seconds. Wikidata refused them, so retrying
  # cannot duplicate anything. Timeouts are not retried: the edit may
  # have landed.
  RATE_LIMIT_RETRIES    = 4
  RATE_LIMIT_FIRST_WAIT = 10

  def write
    ensure_can_edit_without_captcha!
    pace_edits
    retry_when_rate_limited { yield }
  rescue ApiAdaptor::HTTPForbidden => e
    raise unless captcha_required?(e)

    raise CaptchaRequired, "Wikidata refused the edit with captcha-required " \
                           "(#{captcha_error(e) || 'no detail'}). This edit was not written; earlier edits " \
                           "in this run may have been. #{CaptchaRequired::HOW_TO_FIX}"
  end

  def pace_edits
    if @last_edit_at
      wait = edit_pause - (monotonic_now - @last_edit_at)
      pause(wait) if wait.positive?
    end
  end

  def retry_when_rate_limited
    attempts = 0
    begin
      yield
    rescue *rate_limit_errors
      raise if attempts >= RATE_LIMIT_RETRIES

      wait = RATE_LIMIT_FIRST_WAIT * (2**attempts)
      attempts += 1
      warn "  Wikidata rate limit: waiting #{wait}s, then retrying (#{attempts}/#{RATE_LIMIT_RETRIES})"
      pause(wait)
      retry
    end
  ensure
    @last_edit_at = monotonic_now
  end

  def rate_limit_errors
    [ApiAdaptor::HTTPTooManyRequests, (RestClient::TooManyRequests if defined?(RestClient::TooManyRequests))].compact
  end

  def pause(seconds) = sleep(seconds)

  def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def ensure_can_edit_without_captcha!
    return if @can_edit_without_captcha

    info = api.get_json("https://www.wikidata.org/w/api.php?action=query&meta=userinfo&uiprop=rights&format=json")
    info = info.to_hash if info.respond_to?(:to_hash)
    user = info.dig("query", "userinfo") || {}
    raise CaptchaRequired, "The Wikidata token is not authenticating (requests run as an anonymous user)." if user.key?("anon")
    unless Array(user["rights"]).include?("skipcaptcha")
      raise CaptchaRequired, "This Wikidata account lacks the skipcaptcha right, so API edits will be " \
                             "refused with captcha-required. Nothing was written. #{CaptchaRequired::HOW_TO_FIX}"
    end

    @can_edit_without_captcha = true
  end

  def captcha_required?(error)
    error.error_details.to_h["code"] == "captcha-required" || error.http_body.to_s.include?('"captcha-required"')
  end

  def captcha_error(error)
    error.error_details.to_h.dig("context", "captcha", "error")
  end

  def sparql
    @sparql ||= WikidataSparql.new
  end
end
