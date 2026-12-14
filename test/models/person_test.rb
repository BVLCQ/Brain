require "test_helper"

class PersonTest < ActiveSupport::TestCase
  test "finds the one owner" do
    assert_equal people(:voce), Person.owner
  end

  test "refuses a second owner" do
    person = Person.new(slug: "dono-demo", name: "Dono-demo", owner: true)

    assert_not person.valid?
    assert person.errors.of_kind?(:owner, :taken)
  end

  test "keeps a second owner out of the database too" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Person.new(slug: "dono-demo", name: "Dono-demo", owner: true).save(validate: false)
    end
  end

  test "never hands the ownership over" do
    assert_raises(ActiveRecord::ReadonlyAttributeError) { people(:voce).owner = false }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { people(:marina_demo).owner = true }
  end

  test "refuses to delete the owner" do
    assert_not people(:voce).destroy
    assert Person.exists?(people(:voce).id)
  end

  test "requires a unique slug made of folded words" do
    assert Person.new(slug: "lia-demo-2", name: "Lia-demo").valid?

    [ nil, "", "Lia-demo", "lia demo", "lia--demo", "-lia", "lia-", "líá", "a" * 49 ].each do |slug|
      assert_not Person.new(slug:, name: "Lia-demo").valid?, slug.inspect
    end
    assert Person.new(slug: "marina-demo", name: "Outra-demo").invalid?
  end

  test "keeps \"eu\" for the owner" do
    assert_not Person.new(slug: "eu", name: "Eu-demo").valid?
  end

  test "requires a name and a well-formed e-mail" do
    assert_not Person.new(slug: "lia-demo").valid?
    assert_not Person.new(slug: "lia-demo", name: "Lia-demo", email: "lia-demo").valid?
    assert Person.new(slug: "lia-demo", name: "Lia-demo", email: "lia-demo@example.com").valid?
  end

  test "uses the slug in its URL" do
    assert_equal "marina-demo", people(:marina_demo).to_param
  end

  test "lists every name it answers to" do
    assert_equal [ "Marina-demo", "marina-demo", "Mari-demo", "Chef-demo", "marina-demo@example.com" ].sort,
      people(:marina_demo).names.sort
  end
end
