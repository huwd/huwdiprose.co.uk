# bridgetown-sitemap 3.0.3 renders each page's <lastmod> with
# `sitemap_last_modified_at.localtime`. When a file has no git history yet
# (new or renamed and not committed, or a shallow clone), that method falls
# back to the resource's own `date` object, and Time#localtime converts it in
# place. With the site timezone set to UTC, a review dated
# 2026-05-31 00:00 +01:00 becomes 2026-05-30 23:00 UTC, and any permalink
# worked out after the sitemap reaches it lands on the previous day.
#
# Hand the sitemap a copy so the resource's date is never changed.
module SitemapDateCopy
  def sitemap_last_modified_at
    super&.dup
  end
end

Bridgetown::Resource::Base.prepend(SitemapDateCopy)
