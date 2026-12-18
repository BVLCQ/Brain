require "test_helper"

# Which folders Repositórios follows (G-04, spec/07 §7, P4-07): a clone or a worktree, never the machine's own folders
# nor the home's hidden ones, where settings and secrets live; the home, the root and Brain's folders are refused too
# (test/models/settings_writes_b_test.rb). A refusal never repeats the path (L-07).
class RepositoryTest < ActiveSupport::TestCase
  setup do
    @home = Dir.mktmpdir("casa-demo")
    @before, ENV["HOME"] = ENV["HOME"], @home
  end

  teardown do
    ENV["HOME"] = @before
  end

  test "follows a worktree by its .git file, and refuses a .git that is no repository's" do
    worktree = File.join(@home, "Github", "forno-site-demo-hotfix").tap { FileUtils.mkdir_p(it) }
    File.write(File.join(worktree, ".git"), "gitdir: #{@home}/Github/forno-site-demo/.git/worktrees/hotfix\n")
    assert_equal "forno-site-demo-hotfix", acting_as(:owner) { Repository.add(path: worktree) }.name

    empty = File.join(@home, "Github", "vazio").tap { FileUtils.mkdir_p(File.join(it, ".git")) }
    note = File.join(@home, "Github", "nota").tap { FileUtils.mkdir_p(it) }
    File.write(File.join(note, ".git"), "não é um ponteiro")

    [ empty, note ].each do |path|
      error = assert_raises(Brain::Error::Validation, path) { acting_as(:owner) { Repository.add(path:) } }
      assert_match "precisa existir e ser um repositório git", error.message
    end
    assert_equal 1, Repository.count
  end

  test "refuses a clone in a hidden folder of the home or in its Library, and one inside them, naming why and never the path" do
    [ ".password-store", ".config/brain", ".ssh/chaves-demo", "Library/Mobile Documents/forno-demo" ].each do |inside|
      folder = clone_at(File.join(@home, inside))

      error = assert_raises(Brain::Error::Validation, inside) { acting_as(:owner) { Repository.add(path: folder) } }
      assert_includes error.message, I18n.t("repositories.refusals.why.private"), inside
      assert_not_includes error.message, inside
    end

    clone_at(File.join(@home, "Github", "forno-demo"))
    assert acting_as(:owner) { Repository.add(path: "~/Github/forno-demo") }
    assert_equal 1, Repository.count
  end

  test "refuses the machine's own folders, through their links too" do
    %w[ /etc /usr/bin /bin /System/Library /dev ].each do |path|
      error = assert_raises(Brain::Error::Validation, path) { acting_as(:owner) { Repository.add(path:) } }
      assert_includes error.message, I18n.t("repositories.refusals.why.private"), path
    end
    assert_equal 0, Repository.count
  end

  test "refuses a link that leads into a hidden folder of the home" do
    secret = clone_at(File.join(@home, ".dotfiles"))
    link = File.join(@home, "Github", "dotfiles").tap { FileUtils.mkdir_p(File.dirname(it)) }
    File.symlink(secret, link)

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Repository.add(path: link) } }
    assert_includes error.message, I18n.t("repositories.refusals.why.private")
  end

  private
    # A folder shaped like a clone at this very path.
    def clone_at(path)
      path.tap { FileUtils.mkdir_p(File.join(it, ".git")); File.write(File.join(it, ".git", "HEAD"), "ref: refs/heads/main\n") }
    end
end
