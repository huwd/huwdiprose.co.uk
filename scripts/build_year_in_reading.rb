#!/usr/bin/env ruby
# Builds the data for a year-in-reading report (#393) from the book records
# and the audiobook store's listening sessions, and writes it to
# src/_data/year_in_reading/YEAR.json. Run it once the year has ended.
#
#   with-secrets bundle exec ruby scripts/build_year_in_reading.rb 2025
#   bundle exec ruby scripts/build_year_in_reading.rb 2025 --no-listening
#
# The listening figures need the audiobook store's AUDIOBOOKSTORE_*
# variables. With --no-listening the report has reading figures only.

require "json"
require "yaml"
require_relative "support/year_in_reading"

year = Integer(ARGV.first || abort("usage: #{$PROGRAM_NAME} YEAR [--no-listening]"))
root = File.expand_path("..", __dir__)

books = Dir[File.join(root, "src/_books/*.md")].filter_map do |path|
  fm = YAML.safe_load(File.read(path).split(/^---\s*$/)[1], permitted_classes: [Date, Time])
  YearInReading.book(fm) if fm
end

report = { "year" => year, "generated_on" => Date.today.iso8601, "reading" => YearInReading.reading(books, year) }

unless ARGV.include?("--no-listening")
  require_relative "support/abs_client"
  report["listening"] = YearInReading.listening(ABSClient.new.listening_sessions, year, books:)
end

out = File.join(root, "src/_data/year_in_reading/#{year}.json")
Dir.mkdir(File.dirname(out)) unless Dir.exist?(File.dirname(out))
File.write(out, "#{JSON.pretty_generate(report)}\n")

r = report["reading"]
puts "#{year}: #{r["books_finished"]} books finished, #{r["audio_runtime_hours"]} hours of audiobook runtime"
if (l = report["listening"])
  puts "  listened #{l["hours"]} hours on #{l["days_listened"]} of #{l["days_covered"]} days " \
       "(#{l["covers"]["from"]} to #{l["covers"]["to"]})"
end
puts "Wrote #{out.delete_prefix("#{root}/")}"
