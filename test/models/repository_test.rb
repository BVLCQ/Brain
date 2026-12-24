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
    %w[ /etc /usr/bin /bin /System/Library /dev /var/log ].each do |path|
      error = assert_raises(Brain::Error::Validation, path) { acting_as(:owner) { Repository.add(path:) } }
      assert_includes error.message, I18n.t("repositories.refusals.why.private"), path
    end
    assert_equal 0, Repository.count
  end

  # Judged as text, as another machine would: /private is only on a Mac, and there its links would hide a name missing here.
  test "refuses what the system keeps in /etc and /var by both of macOS's names, on any machine" do
    read_through_links = Repository.method(:real)
    Repository.define_singleton_method(:real) { |path| Pathname(path) }

    %w[ /etc /var/db /var/log/app /var/mail /VAR/root /var/spool /private/etc /private/var/db /private/var/log /Private/VAR/root ].each do |path|
      assert_equal :private, Repository.forbidden_reason(path), path
    end
    %w[ /var/www/forno-demo /private/var/folders/forno-demo /private/tmp/forno-demo ].each { assert_nil Repository.forbidden_reason(it), it }
  ensure
    Repository.define_singleton_method(:real, read_through_links)
    Repository.private_class_method :real
  end

  test "refuses macOS's Library, Linux's root home and run folders, and the home's hidden folders in another case" do
    [ "/Library/Developer/forno-demo", "/root/forno-demo", "/run/forno-demo", "/lib/forno-demo" ].each do |path|
      assert_equal :private, Repository.forbidden_reason(Pathname(path)), path
    end
    home = File.realpath(@home)
    assert_equal :private, Repository.forbidden_reason(Pathname(File.join(home, "library", "forno-demo")))
    assert_equal :private, Repository.forbidden_reason(Pathname(File.join(home, ".SSH", "chaves-demo")))
    assert_nil Repository.forbidden_reason(Pathname(File.join(home, "Github", "forno-demo")))
  end

  # N-10: the same rule on a Windows machine's folders, judged as text (this machine has none of them).
  test "refuses Windows' own folders, the drive's root and the home's AppData, whatever the case or the slashes" do
    # A home that names no real machine's (the data gate keeps those out): Windows lets a profile live anywhere.
    home = Pathname("E:/perfis/voce-demo")
    {
      "C:\\Windows\\System32\\forno-demo" => :private, "c:/program files/Forno" => :private, "D:/Program Files (x86)/forno" => :private,
      "C:/ProgramData/forno-demo" => :private, "E:/perfis/voce-demo/AppData/Roaming/forno-demo" => :private,
      "e:\\perfis\\voce-demo\\.config\\forno-demo" => :private, "C:/" => :root, "E:/perfis/voce-demo" => :home,
      "E:/perfis/voce-demo/Github/forno-demo" => nil, "D:/projetos/forno-demo" => nil
    }.each do |path, reason|
      found = Repository.forbidden_reason(path, home:, own: [])
      reason ? assert_equal(reason, found, path) : assert_nil(found, path)
    end
  end

  # What P4-09 part B's watcher reads: the new commits, capped and cleaned, on the fetch's event.
  test "records a fetch's new commits on its event, at most 200, as plain lines, and nothing for the same tip again" do
    repository = acting_as(:owner) { Repository.add(path: clone_at(File.join(@home, "Github", "forno-demo"))) }
    # The read's commits, newest first, as Reading lists them: the tip first, the oldest last.
    commits = 201.times.map { |n| { sha: format("%040x", 201 - n), subject: "Fornada \e[1m#{200 - n}\e[0m pronta", author: "heitor-demo", at: "2026-12-18T07:00:00-03:00" } }

    acting_as(:unattended) { repository.record_fetch(commit: "a" * 40, branch: "origin/main", snapshot: "SRC-0901", full: false, commits:) }

    # The read closes in chunks of 24 (P4-09b): each chunk its own event, walked oldest first for the cursor; and each
    # event lists its commits newest first, as a read always did (Brain 2's `repos pull`).
    events = Event.where(action: "repository_fetched").order(:id).to_a
    assert_equal 9, events.count, "200 commits at 24 a chunk"
    assert_equal 200, events.sum { it.particulars["commits"].size }
    assert_equal({ "sha" => format("%040x", 2), "subject" => "Fornada 1 pronta", "author" => "heitor-demo", "at" => "2026-12-18T07:00:00-03:00" },
      events.first.particulars["commits"].last, "the oldest commit the 200 cap keeps, its text one plain line")
    assert_equal [ format("%040x", 25), format("%040x", 201) ], [ events.first, events.last ].map { it.particulars["commits"].first["sha"] },
      "each event lists its commits newest first: the first chunk's newest (its 24th commit), then the read's newest"
    assert_equal [ "a" * 40, "SRC-0901", true ], events.last.particulars.values_at("to", "more").then { [ _1[0], events.last.source, _1[1] ] }
    froms, tos = events.pluck("from"), events.pluck("to")
    assert_equal tos.first(8), froms.last(8), "each chunk's cursor starts where the chunk before it ended"
    assert_equal "a" * 40, repository.reload.last_commit_seen

    assert_no_difference -> { Event.count } do
      acting_as(:unattended) { repository.record_fetch(commit: "a" * 40, branch: "origin/main", snapshot: "SRC-0901", full: false, commits:) }
    end
    acting_as(:unattended) { repository.record_fetch(commit: "b" * 40, branch: "origin/main", snapshot: "SRC-0902", full: true, commits:) }
    assert_equal [ [], false, "a" * 40 ], Event.where(action: "repository_fetched").last.particulars.values_at("commits", "more", "from")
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
