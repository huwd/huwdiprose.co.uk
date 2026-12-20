# Tests for how scripts/support/abs_client.rb reads contributor names.
#
#   bundle exec ruby test/abs_client_test.rb

require "minitest/autorun"
require_relative "../scripts/support/abs_client"

class ABSClientTest < Minitest::Test
  def people(names) = ABSClient.allocate.send(:people, names)

  def test_translators_and_editors_are_split_from_authors
    found = people(["Andrzej Sapkowski", "David French - translator", "Michael Berry (Translator)", "John Schoeffel - editor"])
    assert_equal ["Andrzej Sapkowski"], found[:authors]
    assert_equal ["David French", "Michael Berry"], found[:translators]
    assert_equal ["John Schoeffel"], found[:editors]
  end

  def test_a_role_after_an_en_or_em_dash_is_split_too
    found = people(["Jacqueline Harpman", "Ros Schwartz — Translator", "Jane Doe – editor"])
    assert_equal ["Jacqueline Harpman"], found[:authors]
    assert_equal ["Ros Schwartz"], found[:translators]
    assert_equal ["Jane Doe"], found[:editors]
  end

  def test_a_repeated_role_is_split_off_whole
    assert_equal ["Lin King"], people(["Yang Shuang-Zi", "Lin King - Translator - translator"])[:translators]
  end

  def test_hyphenated_names_stay_authors
    assert_equal({ authors: ["Reni Eddo-Lodge"], translators: [], editors: [] }, people(["Reni Eddo-Lodge"]))
  end
end
