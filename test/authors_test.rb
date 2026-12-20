# Tests for scripts/support/authors.rb.
#
#   bundle exec ruby test/authors_test.rb

require "minitest/autorun"
require "tmpdir"
require_relative "../scripts/support/authors"

class AuthorsTest < Minitest::Test
  ENTRIES = {
    "Iain M. Banks" => { "qid" => "Q312579", "library_ids" => { "audiobooks" => ["aeebb119-5afa-4da2-9cbc-de2a040e483a"] } },
    "Iain Banks" => { "qid" => "Q312579" },
    "Someone New" => {},
  }.freeze

  def authors = Authors.new(Marshal.load(Marshal.dump(ENTRIES)), "unused")

  def test_qids_skips_authors_without_one
    assert_equal({ "Iain M. Banks" => "Q312579", "Iain Banks" => "Q312579" }, authors.qids)
  end

  def test_qid_by_name
    assert_equal "Q312579", authors.qid("Iain Banks")
    assert_nil authors.qid("Nobody")
  end

  def test_library_ids_default_to_empty
    assert_equal ["aeebb119-5afa-4da2-9cbc-de2a040e483a"], authors.library_ids("Iain M. Banks", "audiobooks")
    assert_empty authors.library_ids("Iain M. Banks", "ebooks")
    assert_empty authors.library_ids("Nobody", "audiobooks")
  end

  def test_unknown_library_is_an_error
    assert_raises(ArgumentError) { authors.library_ids("Iain Banks", "podcasts") }
  end

  def test_set_qid_keeps_library_ids
    a = authors
    a.set_qid("Iain M. Banks", "Q1")
    assert_equal "Q1", a.qid("Iain M. Banks")
    assert_equal 1, a.library_ids("Iain M. Banks", "audiobooks").size
  end

  def test_save_sorts_and_round_trips
    Dir.mktmpdir do |dir|
      path = File.join(dir, "authors.json")
      Authors.new({ "Zed" => { "qid" => "Q2" }, "Abe" => { "qid" => "Q1" } }, path).save
      assert_equal %w[Abe Zed], JSON.parse(File.read(path)).keys
      assert_equal({ "Abe" => "Q1", "Zed" => "Q2" }, Authors.load(path).qids)
    end
  end

  def test_missing_file_loads_empty
    assert_equal 0, Authors.load("/nonexistent/authors.json").count
  end

  def test_the_real_file_has_a_qid_for_every_author
    a = Authors.load
    assert_operator a.count, :>, 200
    assert_equal a.count, a.qids.size
    assert(a.qids.values.all? { _1.match?(/\AQ\d+\z/) })
  end
end
