require_relative "../year_in_reading_inserts"

module Builders
  # Helpers for a year-in-reading page's markdown (#393). Both read the
  # report for the page's `year` from src/_data/year_in_reading/YEAR.json.
  #
  #   <%= wrapped :listening_days %>              a chart, with its table
  #   <%= fact "listening.longest_streak.days" %> a figure, for the copy
  #
  # An unknown insert or fact fails the build, so a typo can't publish.
  class YearInReadingHelpers < SiteBuilder
    def build
      helper "wrapped" do |name|
        report, year = page_report
        YearInReadingInserts.render(name, report, year).html_safe
      end

      helper "fact" do |path|
        report, = page_report
        YearInReadingInserts.fact(report, path)
      end

      helper "year_in_reading" do |year|
        site.data.dig("year_in_reading", year.to_s)
      end
    end

    private

    def page_report
      year = @helpers.view.resource.data.year.to_s
      report = site.data.dig("year_in_reading", year)
      raise ArgumentError, "No year-in-reading report for #{year.inspect}" unless report

      [report, year]
    end
  end
end
