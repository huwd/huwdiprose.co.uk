require_relative "../year_in_reading_charts"

module Builders
  # Helpers for the year_in_reading layout: the year's data from
  # src/_data/year_in_reading/YEAR.json, and its charts as inline SVG.
  class YearInReadingHelpers < SiteBuilder
    def build
      helper "year_in_reading" do |year|
        site.data.dig("year_in_reading", year.to_s)
      end

      helper "yir_columns" do |values, labels, title, unit|
        YearInReadingCharts.columns(values, labels:, title:, unit:).html_safe
      end

      helper "yir_contributions" do |days, year, from, title|
        YearInReadingCharts.contributions(days, year: year.to_i, from:, title:).html_safe
      end

      helper "yir_contributions_legend" do
        YearInReadingCharts.contributions_legend.html_safe
      end

      helper "yir_in_progress" do |counts, year, title|
        YearInReadingCharts.in_progress(counts, year: year.to_i, title:).html_safe
      end
    end
  end
end
