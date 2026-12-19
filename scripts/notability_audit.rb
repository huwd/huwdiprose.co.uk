# Audits the notability of every Wikidata item the book collection links
# to: each book's work, each format's edition, and the cached author
# items. See scripts/support/notability.rb for how items are scored.
#
#   bundle exec ruby scripts/notability_audit.rb              summary by role
#   bundle exec ruby scripts/notability_audit.rb --full       list every weak item
#   bundle exec ruby scripts/notability_audit.rb --qids Q1,Q2 score only these
#   bundle exec ruby scripts/notability_audit.rb --json out.json
#
# Read-only: it never writes to Wikidata or the book files.
require 'json'
require 'yaml'
require 'date'
require_relative 'support/notability'

module NotabilityAudit
  module_function

  QID = %r{/(Q\d+)\z}

  # { qid => [roles] } for everything the collection links to.
  def linked_items(root = '.')
    roles = Hash.new { |h, k| h[k] = [] }
    Dir[File.join(root, 'src/_books/*.md')].sort.each do |file|
      fm = YAML.safe_load(File.read(file)[/\A---\n(.*?)\n---/m, 1], permitted_classes: [Time, Date]) || {}
      fm['work_iri'].to_s[QID, 1]&.then { |q| roles[q] << 'work' }
      Array(fm['formats']).each do |f|
        f.is_a?(Hash) && f['edition_iri'].to_s[QID, 1]&.then { |q| roles[q] << 'edition' }
      end
    end
    authors = File.join(root, '_data/author_qids.json')
    if File.exist?(authors)
      JSON.parse(File.read(authors)).each_value do |v|
        Array(v.is_a?(Hash) ? v.values : v).flatten.grep(/\AQ\d+\z/).each { |q| roles[q] << 'author' }
      end
    end
    roles.transform_values(&:uniq)
  end

  def run(argv)
    full = argv.delete('--full')
    json = (i = argv.index('--json')) && argv.slice!(i, 2).last
    only = (i = argv.index('--qids')) && argv.slice!(i, 2).last.split(',')

    items = only ? only.to_h { |q| [q, ['requested']] } : linked_items
    $stderr.puts "Scoring #{items.size} items..."
    results = Notability.new.score(items.keys) { |n, total, _| $stderr.print "\r  #{n}/#{total}" if (n % 10).zero? || n == total }
    $stderr.puts

    by_role = Hash.new { |h, k| h[k] = Hash.new(0) }
    items.each { |q, rs| rs.each { |r| by_role[r][results[q].overall] += 1 } }
    puts format("%-10s %6s %6s %8s %8s %6s", 'role', 'strong', 'weak', 'partial', 'none', 'total')
    by_role.sort.each do |role, c|
      partial = c['partial-strong'] + c['partial-weak']
      puts format("%-10s %6d %6d %8d %8d %6d", role, c['strong'], c['weak'], partial, c['none'], c.values.sum)
    end

    weak = results.values.reject(&:strong?).sort_by { |r| Notability::LEVELS.index(r.overall) }
    puts "\n#{weak.size} items are not strong#{full ? '' : ' (weakest 20; --full for all)'}:"
    (full ? weak : weak.first(20)).each do |r|
      puts format("  %-11s %-15s %-34s id:%-14s src:%-14s links:%d  %s",
                  r.qid, r.overall, (r.label || '?')[0, 34], r.n2a, r.n2b, r.inlinks, items[r.qid].join(','))
    end

    File.write(json, JSON.pretty_generate(results.transform_values { |r| r.to_h.merge(roles: items[r.qid]) })) if json
  end
end

NotabilityAudit.run(ARGV.dup) if __FILE__ == $PROGRAM_NAME
