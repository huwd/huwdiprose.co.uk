require "net/http"
require "rexml/document"
require "uri"

# Reads the ebook library's OPDS catalogue. Needs BOOKSTORE_HOST (the
# catalogue's root; the book list is its /catalog feed), BOOKSTORE_USER
# and BOOKSTORE_PASSWORD.
class EbookCatalogue
  def initialize(host: ENV.fetch("BOOKSTORE_HOST"), user: ENV.fetch("BOOKSTORE_USER"), password: ENV.fetch("BOOKSTORE_PASSWORD"))
    @start = URI("#{host.chomp("/")}/catalog")
    @user = user
    @password = password
  end

  # The numeric ID of every book, following the catalogue's "next" links.
  # An entry's id ends in the book's ID.
  def book_ids
    ids = []
    uri = @start
    while uri
      doc = REXML::Document.new(get(uri))
      doc.get_elements("//entry").each { |e| (id = e.elements["id"]&.text.to_s[/\d+\z/]) && ids << id }
      nxt = doc.root.get_elements("link").find { |l| l.attributes["rel"] == "next" }
      uri = nxt && URI.join(@start, nxt.attributes["href"])
    end
    raise "no books found in the ebook catalogue at its /catalog feed: check BOOKSTORE_HOST" if ids.empty?

    ids.uniq
  end

  private

  def get(uri)
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
      req = Net::HTTP::Get.new(uri)
      req.basic_auth(@user, @password)
      http.request(req)
    end
    raise "ebook catalogue error #{res.code}" unless res.is_a?(Net::HTTPSuccess)

    res.body
  end
end
