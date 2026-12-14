require "test_helper"

class PersonAliasTest < ActiveSupport::TestCase
  test "stores the folded form of the alias" do
    person_alias = people(:caio_demo).aliases.create!(name: "  Caíque-DEMO\u2028")

    assert_equal "caique-demo", person_alias.folded_name
  end

  test "refuses an alias the person already has, in any spelling" do
    assert_not people(:marina_demo).aliases.new(name: "MÁRI-demo").valid?
  end

  test "lets two people share an alias, which makes it ambiguous" do
    assert people(:caio_demo).aliases.new(name: "Mari-demo").valid?
  end

  test "requires a name" do
    assert_not people(:caio_demo).aliases.new(name: " ").valid?
  end
end
