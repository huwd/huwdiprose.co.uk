#!/usr/bin/env ruby
# Adds identifiers, statements and references to existing Wikidata items
# from a reviewed proposal (see scripts/support/item_improver.rb for the
# format), then re-scores their notability.
#
#   bundle exec ruby scripts/improve_items.rb PROPOSAL.json           # show the plan
#   bundle exec ruby scripts/improve_items.rb PROPOSAL.json --write   # write it
#
# Writing needs WIKIDATA_ACCESS_TOKEN.

require 'json'
require_relative 'support/item_improver'
require_relative 'support/notability'

path, *flags = ARGV
abort "usage: #{$PROGRAM_NAME} PROPOSAL.json [--write]" unless path && File.exist?(path)

proposal = JSON.parse(File.read(path))
people   = proposal.fetch('people')
summary  = proposal['edit_summary'] || 'Add identifiers and references to establish notability'
improver = ItemImprover.new(summary:)

steps = improver.plan_all(people)
steps.group_by(&:qid).each do |qid, item_steps|
  name = people.find { |p| p['qid'] == qid }&.fetch('name', nil)
  puts "#{qid} #{name}"
  item_steps.each { |s| puts "  #{s.describe}" }
end
todo = steps.reject { |s| s.kind == :skip }
puts "\n#{todo.size} edit(s) to make, #{steps.size - todo.size} already present"

if flags.include?('--write') && todo.any?
  puts "\nWriting…"
  improver.apply!(todo)
end

if flags.include?('--write')
  puts "\nNotability now:"
  Notability.new.score(people.map { |p| p['qid'] }).each_value do |r|
    puts "  #{r.qid.ljust(11)} #{r.overall.ljust(15)} #{r.label} (identifiers #{r.n2a}, sources #{r.n2b})"
  end
end
