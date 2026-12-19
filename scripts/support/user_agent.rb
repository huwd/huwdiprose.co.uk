# User-Agent for every request the book scripts make to Wikimedia.
#
# Wikimedia's User-Agent policy asks automated clients for a tool name, a
# version and contact details: https://meta.wikimedia.org/wiki/User-Agent_policy
# api_adaptor (used by wikidata_adaptor) and WikidataSparql both build the
# header from APP_NAME, APP_VERSION and APP_CONTACT, so set them here once.
# Values already in the environment win.
module UserAgent
  NAME    = "huwdiprose-book-pipeline"
  CONTACT = "https://www.huwdiprose.co.uk/; https://www.wikidata.org/wiki/User:Huw_Diprose"

  module_function

  def version
    sha = `git -C #{File.expand_path('../..', __dir__)} rev-parse --short HEAD 2>/dev/null`.strip
    sha.empty? ? "dev" : sha
  end

  def apply!
    ENV["APP_NAME"]    ||= NAME
    ENV["APP_VERSION"] ||= version
    ENV["APP_CONTACT"] ||= CONTACT
  end

  def header
    apply!
    "#{ENV['APP_NAME']}/#{ENV['APP_VERSION']} (#{ENV['APP_CONTACT']})"
  end
end

UserAgent.apply!
