module Builders
  # A book gets its own page only when it is a review: categorised
  # "review book" and with review text. Every other book (a reading-log
  # stub, or one still in progress) stays in site.collections.books so
  # reading.html can list it, but writes no page. has_review records the
  # decision for the templates that link to review pages.
  #
  # A category without text, or text without the category, is a mistake
  # either way, so it is logged rather than silently published or hidden.
  #
  # data.published = false looked like the obvious equivalent of Jekyll's
  # doc.data['published'] = false, but in Bridgetown that flag is checked
  # by Resource::Base#publishable?, which gates whether a resource is
  # added to the collection at all (Collection#add_resource_from_model) -
  # and that happens at read time, before any post_read hook can run, so
  # it wouldn't even take effect. The actual write-only gate is
  # data.config.output, checked independently by
  # Resource::Base#requires_destination? (aliased to #write?).
  class UnpublishEmptyBooks < SiteBuilder
    REVIEW_CATEGORY = %w[review book].freeze

    def self.review_category?(categories)
      words = Array(categories).flat_map { |c| c.to_s.split }
      words.each_cons(2).include?(REVIEW_CATEGORY)
    end

    def build
      hook :site, :post_read do |site|
        site.collections["books"]&.resources&.each do |resource|
          has_text = !resource.content.to_s.strip.empty?
          reviewed = self.class.review_category?(resource.data.categories)

          if has_text != reviewed
            Bridgetown.logger.warn "Books:", "#{resource.relative_path} " \
              "#{has_text ? "has review text but is not categorised 'review book'" : "is categorised 'review book' but has no review text"}; no page written"
          end

          resource.data.has_review = has_text && reviewed
          resource.data.config = { "output" => false } unless resource.data.has_review
        end
      end
    end
  end
end
