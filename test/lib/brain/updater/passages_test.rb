require "test_helper"
require "support/signing_keys"

# The papers that lead from one signing key to another (spec/08 §5, P8-21): the root of trust of every update, so what is not
# exactly one unbroken line of papers, each signed by the key it leaves, is refused whole.
class Brain::Updater::PassagesTest < ActiveSupport::TestCase
  include SigningKeys

  setup do
    @first, @second, @third = Array.new(3) { new_key }
    @papers = papers_through(@first, @second, @third)
  end

  test "leads from any of the keys to the last one" do
    [ @first, @second, @third ].each { assert_equal @third.public_to_pem, Passages.new(@papers).follow(it.public_to_pem) }
    assert_equal @first.public_to_pem, Passages.new("").follow(@first.public_to_pem), "with no papers the key held is the one"
  end

  test "writes a paper that says both keys whole, and that the key it leaves signed" do
    lines = papers_through(@first, @second).lines(chomp: true)

    assert_equal "brain-release-signing-key-passage v1", lines.shift
    from, to, signature = lines.map { it[/\A(?:from|to|signature) (.+)\z/, 1].unpack1("m0") }
    assert_equal [ @first.public_to_der, @second.public_to_der ], [ from, to ]
    assert @first.verify(nil, signature, papers_through(@first, @second).lines.first(3).join)
  end

  test "is refused with any one byte changed, taken out or put in" do
    paper = papers_through(@first, @second).b
    held = @first.public_to_pem
    # The base64 of a key's fixed start (12 bytes, 16 characters) included.
    paper.bytesize.times do |at|
      changed, short, long = paper.dup, paper.dup, paper.dup
      changed.setbyte(at, changed.getbyte(at) ^ 1)
      short.slice!(at)
      long.insert(at, "A")
      [ changed, short, long ].each { |text| assert_raises(Passages::Invalid, "byte #{at}") { Passages.new(text).follow(held) } }
    end
  end

  test "refuses every file that is not one line of papers, each signed by the key it leaves" do
    broken_papers(@first, @third).each do |what, text|
      assert_raises(Passages::Invalid, what) { Passages.new(text) }
    end
    assert_equal @third.public_to_pem, Passages.new(papers_through(@first, *Array.new(Passages::MAX - 1) { new_key }, @third)).follow(@first.public_to_pem), "the most papers there can be"
  end

  test "judges the size before it reads, and the longest file fits" do
    longest = papers_through(*Array.new(Passages::MAX + 1) { new_key })

    assert_equal Passages::MAX_BYTES, longest.bytesize
    assert Passages.new(longest).full?
    assert_match(/too big/, assert_raises(Passages::Invalid) { Passages.new(longest).add(@first, @second) }.message)
  end

  test "is refused for a key the Brain does not hold, even when every paper is good" do
    [ new_key.public_to_pem, "not a key", "", OpenSSL::PKey.generate_key("X25519").public_to_pem ].each do |held|
      assert_raises(Passages::Invalid) { Passages.new(@papers).follow(held) }
    end
  end

  test "goes on from the papers the Brain has, so a key it left is never taken again" do
    own = papers_through(@first, @second)
    held = @second.public_to_pem
    assert_equal @third.public_to_pem, Passages.new(@papers).follow(held, own:)
    assert_equal held, Passages.new(own).follow(held, own:)

    { "back to the key it left, signed by the one in force" => paper(@second, @first),
      "who took the first key, once it was left" => papers_through(@first, new_key),
      "the same, with the way on from there" => papers_through(@first, @third, @second),
      "no papers at all" => "" }.each do |what, text|
      assert_raises(Passages::Invalid, what) { Passages.new(text).follow(held, own:) }
    end
  end

  test "is refused when the Brain's own papers are broken, or do not end at the key it holds" do
    [ papers_through(@first, @second), "rubbish" ].each do |own|
      assert_raises(Passages::Invalid) { Passages.new(@papers).follow(@first.public_to_pem, own:) }
    end
  end

  test "is not a list of checksums, and no list is a paper" do
    assert_empty Brain::Updater::Package.sums(@papers)
    assert_raises(Passages::Invalid) { Passages.new(FakeRelease.new("3.0.1").sums) }
  end

  test "adds nothing that it would refuse: a key that was left, or another's signature" do
    papers = Passages.new(@papers)
    [ [ @third, @first ], [ @third, @third ], [ @first, new_key ], [ @third, OpenSSL::PKey.generate_key("X25519") ] ].each do |old, new|
      assert_raises(Passages::Invalid) { papers.add(old, new) }
    end
  end
end
