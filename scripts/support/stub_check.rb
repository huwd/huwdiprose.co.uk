require 'tmpdir'
require_relative '../validate_books'

# Validates a book file's content against the SHACL shapes before it is
# written to src/_books/ (#292). The content goes to a temporary file with
# the name it will have, since the validator reads the filename date.
module StubCheck
  # A finished stub is written before it has a rating: the sync-abs-books
  # skill asks for the rating straight after the sync writes the file. So
  # this one violation is expected here, and is left to the validator and
  # CI to catch if the rating is never added.
  PENDING_RATING = /rating and date_finished must appear together/

  # Returns the violations as readable lines; empty means it may be written.
  # Warnings are not returned: a new stub is expected to have some, such as
  # a missing edition_iri.
  def self.violations(content, filename)
    Dir.mktmpdir do |dir|
      path = File.join(dir, filename)
      File.write(path, content)
      record = BookValidation.record_for(path, review: false)
      return ["could not be read: #{record.error}"] if record.error

      BookValidation.results_for(record)
                    .select { |r| BookValidation.severity(r) == "Violation" }
                    .reject { |r| BookValidation.message(r).match?(PENDING_RATING) }
                    .map { |r| BookValidation.describe(r) }
    end
  end
end
