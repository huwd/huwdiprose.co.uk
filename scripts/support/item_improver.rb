require_relative 'wikidata_writer'

# Adds identifiers, statements and references to items that already exist,
# from a reviewed proposal:
#
#   { "people" => [{ "qid" => "Q1", "name" => "...", "changes" => [
#       { "add" => "P244", "value_type" => "string", "value" => "n123",
#         "references" => [{ "P854" => url, "P813" => "+2026-12-19T00:00:00Z" }] },
#       { "reference_existing" => "P106", "value" => "Q188094", "references" => [...] },
#       { "add" => "P123", "value" => "Q7190491",
#         "qualifiers" => [{ "property" => "P1932", "value_type" => "string", "value" => "Picador UK" }],
#         "references" => [...] },
#       { "add" => "P123", "value_type" => "somevalue",
#         "qualifiers" => [{ "property" => "P1932", "value_type" => "string", "value" => "SNR Audio" }] }
#   ] }] }
#
# "qualifiers" are written only with a new statement. "somevalue" is
# Wikidata's "unknown value": it matches an existing unknown value only
# when that statement has the same qualifiers, so each credited name gets
# one statement.
#
# "add" creates the statement with its references, or, when the item
# already has that value, adds only the references it lacks.
# "reference_existing" adds references to a statement that should already
# be there, and creates it when it is not. Nothing is duplicated: a
# reference counts as present when the statement has one with the same
# reference URL (P854).
class ItemImprover < WikidataWriter
  Step = Struct.new(:qid, :kind, :property, :value, :statement_id, :references, :value_type, :unit, :precision,
                    :qualifiers, keyword_init: true) do
    def describe
      what = "#{property} #{value_type == 'somevalue' ? 'unknown value' : value}"
      what += " (#{Array(qualifiers).map { |q| "#{q['property']} #{q['value'].inspect}" }.join(', ')})" if Array(qualifiers).any?
      case kind
      when :create    then "+ #{what}#{references.any? ? " with #{references.size} reference(s)" : ''}"
      when :reference then "+ #{references.size} reference(s) on existing #{what}"
      else                 "= #{what} already present"
      end
    end
  end

  # Work out what each change needs, given the item's current statements
  # as the REST API returns them ({ "P31" => [{ "id", "value" => { "content" }, "references" }] }).
  def self.plan(qid, existing, changes)
    changes.map do |c|
      prop  = c['add'] || c['reference_existing']
      value = c['value']
      refs  = Array(c['references'])
      quals = Array(c['qualifiers'])
      found = Array(existing[prop]).find do |s|
        if c['value_type'] == 'somevalue'
          s.dig('value', 'type') == 'somevalue' && same_qualifiers?(s['qualifiers'], quals)
        else
          s.dig('value', 'type') != 'somevalue' && same_value?(s.dig('value', 'content'), value)
        end
      end

      if found.nil?
        Step.new(qid:, kind: :create, property: prop, value:, references: refs, qualifiers: quals,
                 value_type: c['value_type'] || guess_type(value), unit: c['unit'], precision: c['precision'])
      else
        have = Array(found['references']).flat_map { |r| r['parts'] }.select { |p| p.dig('property', 'id') == 'P854' }
                                         .map { |p| p.dig('value', 'content') }
        missing = refs.reject { |r| r['P854'] && have.include?(r['P854']) }
        Step.new(qid:, kind: missing.empty? ? :skip : :reference, property: prop, value:,
                 statement_id: found['id'], references: missing)
      end
    end
  end

  # A quantity matches on its amount and a date on its time, so a rerun
  # finds a runtime or publication date it has already written.
  def self.same_value?(content, value)
    norm = lambda do |v|
      v = v['id'] || v['text'] || v['amount'] || v['time'] if v.is_a?(Hash)
      v.to_s.sub(%r{/\z}, '').sub(/\A\+(?=\d+(\.\d+)?\z)/, '')
    end
    norm.(content) == norm.(value)
  end

  def self.same_qualifiers?(have, want)
    pairs = lambda do |qs|
      Array(qs).map do |q|
        prop, val = q.values_at('property', 'value')
        [prop.is_a?(Hash) ? prop['id'] : prop, (val.is_a?(Hash) ? val['content'] : val).to_s]
      end.sort
    end
    pairs.(have) == pairs.(want)
  end

  def self.guess_type(value) = value.to_s.match?(/\AQ\d+\z/) ? 'qid' : 'string'

  def initialize(summary:)
    super()
    @summary = summary
  end

  # Returns the steps for every item, without writing.
  def plan_all(people)
    people.flat_map do |person|
      existing = api.get_item_statements(person.fetch('qid'))
      existing = existing.to_hash if existing.respond_to?(:to_hash)
      self.class.plan(person['qid'], existing, person.fetch('changes'))
    end
  end

  # Writes each step in order. If one fails, says how many were written
  # first: rerunning the same proposal carries on, because plan_all skips
  # what is already there.
  def apply!(steps)
    written = 0
    steps.each do |step|
      case step.kind
      when :create
        statement = { property: { id: step.property },
                      value: build_value(step.to_h.slice(:value_type, :value, :unit, :precision).transform_keys(&:to_s)) }
        if Array(step.qualifiers).any?
          statement[:qualifiers] = step.qualifiers.map { |q| { property: { id: q['property'] }, value: build_value(q) } }
        end
        statement[:references] = build_references(step.references) if step.references.any?
        r = write { api.post_item_statement(step.qid, { statement:, comment: @summary }) }
        raise "Wikidata API error #{r.code}: #{r.body}" unless r.code.to_i == 201
      when :reference
        patch = build_references(step.references).map { |ref| { op: 'add', path: '/references/-', value: ref } }
        r = write { api.patch_item_statement(step.qid, step.statement_id, { patch:, comment: @summary }) }
        raise "Wikidata API error #{r.code}: #{r.body}" unless r.code.to_i == 200
      else
        next
      end
      puts "  #{step.qid} #{step.describe}"
      written += 1
    end
  rescue StandardError
    warn "\n#{written} edit(s) were written before this one failed. " \
         "Rerun the same proposal to carry on: edits already made are skipped."
    raise
  end
end
