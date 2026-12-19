require 'yaml'
require 'dotenv/load'
require 'wikidata_adaptor'
require_relative 'user_agent'

module Helpers
  class UnknownInstanceType < StandardError; end

  def load_scraped_books
    JSON.parse(File.read('_data/scraped_books.json'))
  end

  def load_stored_books
    Dir.glob("src/_books/*.md").each_with_object({}) do |file, acc|
      frontmatter = File.read(file)[/\A---\s*\n(.*?)\n---/m, 1]
      acc[file] = YAML.safe_load(frontmatter || "", permitted_classes: [Time, Date], aliases: true) || {}
    end
  end

  def load_wikidata_works_to_improve
    JSON.parse(File.read('_data/wikidata_works_to_improve.json'))
  end

  # Strip subtitle (anything after " : ", " — ", " – ", " - ") for shorter search queries.
  def main_title(title)
    title.to_s.split(/\s*[:\-–—]\s*/).first.strip
  end

  # Treat only Q followed by digits as complete, e.g. https://www.wikidata.org/wiki/Q55360383
  # A book's formats: one entry per copy read, each optionally linked to
  # its Wikidata edition.
  def formats_of(fm)
    Array(fm["formats"]).select { |f| f.is_a?(Hash) }
  end

  def edition_iris(fm)
    formats_of(fm).map { |f| f["edition_iri"] }.select { |iri| complete_wikidata_iri?(iri) }
  end

  # [index, entry] for each format still without an edition. A book with no
  # formats yields one empty entry, so it can still be matched by title.
  def formats_needing_edition(fm)
    entries = formats_of(fm)
    return [[0, {}]] if entries.empty?

    entries.each_with_index.reject { |f, _| complete_wikidata_iri?(f["edition_iri"]) }.map { |f, i| [i, f] }
  end

  def complete_wikidata_iri?(iri)
    iri.is_a?(String) && iri.strip.match?(%r{\Ahttps?://(?:www\.)?wikidata\.org/(?:wiki|entity)/Q\d+\z}i)
  end

  def wikidata_rest_client
    WikidataAdaptor::RestApi.new(
      WikidataAdaptor.rest_endpoint,
      bearer_token: ENV.fetch("WIKIDATA_ACCESS_TOKEN")
    )
  end

  # Executes a block with exponential backoff retry logic for rate limiting
  # @param max_retries [Integer] Maximum number of retry attempts (default: 5)
  # @param base_delay [Float] Initial delay in seconds (default: 1.0)
  # @yield The block to execute with retry logic
  # @return The result of the block execution
  def with_exponential_backoff(max_retries: 5, base_delay: 1.0)
    retries = 0

    begin
      yield
    rescue RestClient::TooManyRequests, ApiAdaptor::HTTPTooManyRequests => e
      if retries < max_retries
        delay = base_delay * (2 ** retries)
        retries += 1
        print "\n⚠️  Rate limited. Retry #{retries}/#{max_retries} after #{delay.round(1)}s..."
        sleep(delay)
        retry
      else
        print "\n❌ Max retries (#{max_retries}) exceeded. Giving up.\n"
        raise
      end
    end
  end
end
