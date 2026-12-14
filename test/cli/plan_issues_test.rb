require "test_helper"
require "stringio"
require "tmpdir"

load Rails.root.join("script/plan-issues").to_s

# script/plan-issues opens one Forgejo issue per open plan task (A-14), once. No real network: WebMock stands in for
# Forgejo, and the phase files are small fixtures written to a temp tree.
class PlanIssuesTest < ActiveSupport::TestCase
  API = "http://forgejo.test/api/v1"
  ENV_VARS = { "FORGEJO_API_URL" => API, "FORGEJO_REPOSITORY" => "apps/brain", "FORGEJO_TOKEN" => "fj_secret" }.freeze

  PHASE_1 = <<~MD
    # Phase 1

    ### P1-01 History, presence and errors

    - **Goal:** the spine.
    - **Do:**
      - `Current`: presence.
      - The `Event` model.
    - **Done when:** the static tests are green.
    - **Rulings:** C-01, C-06 · **Depends on:** P0-01

    ### P1-02 Codes *(done — PR #3)*

    - **Goal:** shipped already.

    ### P1-03 No ruling here

    - **Goal:** a task that names no ruling.
  MD

  PHASE_2 = <<~MD
    # Phase 2

    | ID | Task | Do | Done when | Rulings | Depends |
    |---|---|---|---|---|---|
    | P2-01 | Design system | tokens \\| themes; the `b-*` layer | `/styleguide` renders | E-08, E-12 | P1-01 |
    | P2-02 | Sessions *(done)* | already shipped | — | A-01 | P2-01 |
    | P2-03 | Empty cells | something | — | — | P2-01 |
  MD

  # Written only by the tests that need it, so the counts above stay the base fixture's.
  PHASE_0 = <<~MD
    # Phase 0

    ### P0-01 Repository *(done — PR #1)*

    - **Goal:** shipped.

    ### P0-02 Evidence *(done)*

    - **Goal:** shipped.

    ### P0-09 The platform

    - **Rulings:** A-07 · **Depends on:** P0-01, P0-02, and the platform's acceptance

    ### P0-10 Phase report

    - **Goal:** the report.
    - **Depends on:** P0-01 … P0-09. The report also says where the move stands.
  MD

  PHASE_3 = <<~MD
    # Phase 3

    | ID | Task | Do | Done when | Rulings | Depends |
    |---|---|---|---|---|---|
    | P3-01 | A range | x | — | — | P2-01 ... P2-03, P3-01, P2-01 |
    | P3-02 | After a phase | x | — | — | Phase 9 |
  MD

  setup do
    @root = Dir.mktmpdir("plan")
    FileUtils.mkdir_p(File.join(@root, "docs/plan/phases"))
    File.write(File.join(@root, "docs/plan/phases/phase-1-domain.md"), PHASE_1)
    File.write(File.join(@root, "docs/plan/phases/phase-2-app-read.md"), PHASE_2)
    stub_request(:get, "#{API}/repos/apps/brain/labels").with(query: hash_including({})).to_return(json([ { "id" => 11, "name" => "phase-1" }, { "id" => 12, "name" => "phase-2" } ]))
  end

  teardown { FileUtils.remove_entry(@root) }

  test "reads the open tasks of both layouts, and skips the ones marked done" do
    found = PlanIssues.tasks(Dir[File.join(@root, "docs/plan/phases/*.md")].sort)

    assert_equal %w[P1-01 P1-03 P2-01 P2-03], found.map(&:id).sort
    assert_equal [ 1, 1, 2, 2 ], found.sort_by(&:id).map(&:phase)
  end

  test "keeps a table cell's escaped pipe, and drops the cells that say nothing" do
    task = PlanIssues.tasks([ File.join(@root, "docs/plan/phases/phase-2-app-read.md") ]).find { |t| t.id == "P2-01" }

    assert_includes task.sections.to_h.fetch("Do"), "tokens | themes"
    assert_equal [ "Do", "Done when", "Rulings", "Depends" ], task.sections.map(&:first)
    assert_equal [ "Do" ], PlanIssues.tasks([ File.join(@root, "docs/plan/phases/phase-2-app-read.md") ]).find { |t| t.id == "P2-03" }.sections.map(&:first).first(1)
  end

  test "opens one issue per open task, with its text, the ruling that decides, its marker and its phase label" do
    stub_existing([])
    create = stub_request(:post, "#{API}/repos/apps/brain/issues").to_return { |req| json({ "number" => rand(100), "body" => JSON.parse(req.body)["body"] }) }

    status, out, err = run_plan

    assert_equal 0, status, err
    assert_requested create, times: 4
    assert_match(/opened 4, already there 0/, out)
    assert_requested(:post, "#{API}/repos/apps/brain/issues") do |req|
      body = JSON.parse(req.body)
      body["title"] == "P1-01 History, presence and errors" && body["labels"] == [ 11 ] &&
        body["body"].include?("<!-- plan-task: P1-01 -->") && body["body"].include?("The `Event` model.") &&
        body["body"].include?("The ruling decides: C-01, C-06") && body["body"].include?("docs/plan/phases/phase-1-domain.md")
    end
    assert_requested(:post, "#{API}/repos/apps/brain/issues", times: 2) { |req| JSON.parse(req.body)["body"].include?("four options and a recommendation") }
    assert_requested(:post, "#{API}/repos/apps/brain/issues") { |req| JSON.parse(req.body)["body"].include?("**Depends on**\n\nP0-01") }
  end

  test "opens nothing twice: a task whose marker is on any issue, open or closed, is skipped" do
    stub_existing([ { "body" => "<!-- plan-task: P1-01 -->\nold" }, { "body" => "x\n<!-- plan-task: P2-01 -->" } ])
    create = stub_request(:post, "#{API}/repos/apps/brain/issues").to_return(json({ "number" => 1 }))

    _, out, = run_plan

    assert_requested create, times: 2
    assert_match(/opened 2, already there 2/, out)
  end

  test "reads every page of the existing issues" do
    page = Array.new(50) { |i| { "body" => "no marker #{i}" } }
    stub_request(:get, "#{API}/repos/apps/brain/issues").with(query: hash_including("page" => "1")).to_return(json(page))
    stub_request(:get, "#{API}/repos/apps/brain/issues").with(query: hash_including("page" => "2")).to_return(json([ { "body" => "<!-- plan-task: P1-03 -->" } ]))
    create = stub_request(:post, "#{API}/repos/apps/brain/issues").to_return(json({ "number" => 1 }))

    run_plan

    assert_requested create, times: 3
  end

  test "a dry run lists the tasks and sends nothing, not even a read" do
    status, out, = run_plan("--dry-run")

    assert_equal 0, status
    assert_match(/4 open task\(s\) \(dry run, nothing sent\)/, out)
    assert_not_requested :any, /forgejo\.test/
  end

  test "limits the run to the phases asked for" do
    stub_existing([])
    stub_request(:post, "#{API}/repos/apps/brain/issues").to_return(json({ "number" => 1 }))

    _, out, = run_plan("--phase", "2")

    assert_match(/opened 2/, out)
  end

  test "stops when a phase has no label yet, rather than opening an unlabelled issue" do
    stub_existing([])
    stub_request(:get, "#{API}/repos/apps/brain/labels").with(query: hash_including({})).to_return(json([ { "id" => 11, "name" => "phase-1" } ]))
    create = stub_request(:post, "#{API}/repos/apps/brain/issues").to_return(json({ "number" => 1 }))

    status, _, err = run_plan("--phase", "2")

    assert_equal 1, status
    assert_match(/label phase-2 does not exist/, err)
    assert_not_requested create
  end

  test "refuses a task listed twice, because the marker would then name two issues" do
    File.write(File.join(@root, "docs/plan/phases/phase-3.md"), "### P1-01 Duplicate\n\n- **Goal:** x\n")

    status, _, err = run_plan("--dry-run")

    assert_equal 1, status
    assert_match(/list a task twice: P1-01/, err)
  end

  test "keeps the token out of every message" do
    stub_request(:get, "#{API}/repos/apps/brain/labels").with(query: hash_including({})).to_return(status: 401, body: "bad token fj_secret")

    status, out, err = run_plan

    assert_equal 1, status
    assert_match(/Forgejo answered 401/, err)
    refute_includes out + err, "fj_secret"
  end

  test "an http origin on a port keeps its scheme and port, for the API and for git credential, which never prompts" do
    with_origin("http://127.0.0.1:3300/apps/brain.git") do |log|
      api, repo = PlanIssues.target({})

      assert_equal [ "http://127.0.0.1:3300/api/v1", "apps/brain" ], [ api, repo ]
      assert_equal "fj_from_git", PlanIssues.token({}, api)
      asked = File.read(log)
      assert_includes asked, "prompt=0\n"
      assert_includes asked, "protocol=http\n"
      assert_includes asked, "host=127.0.0.1:3300\n"
    end
  end

  test "reads the API and the repository from origin, https or ssh" do
    {
      "https://git.example.test/apps/brain.git" => [ "https://git.example.test", "apps/brain" ],
      "http://127.0.0.1:3300/apps/brain.git" => [ "http://127.0.0.1:3300", "apps/brain" ],
      "ssh://git@git.example.test:2222/apps/brain.git" => [ "https://git.example.test", "apps/brain" ],
      "git@git.example.test:apps/brain.git" => [ "https://git.example.test", "apps/brain" ]
    }.each { |url, expected| assert_equal expected, PlanIssues.parse_remote(url), url }
    assert_raises(PlanIssues::Error) { PlanIssues.parse_remote("not a url") }
  end

  test "writes what a task depends on from both layouts: ranges written out, done tasks, prose and itself left out" do
    write_more_phases
    found = PlanIssues.tasks(Dir[File.join(@root, "docs/plan/phases/*.md")].sort).to_h { |t| [ t.id, t.depends ] }

    assert_equal [], found.fetch("P0-09"), "done tasks and prose, from the · split of a heading task"
    assert_equal [ "P0-09" ], found.fetch("P0-10"), "a range on its own bullet: done members and IDs the plan lacks are out"
    assert_equal [], found.fetch("P1-01"), "P0-01 is done, so it has no issue to wait on"
    assert_equal [ "P1-01" ], found.fetch("P2-01"), "the Depends column of a table"
    assert_equal [ "P2-01", "P2-03" ], found.fetch("P3-01"), "a range with dots, P2-02 done, itself and a repeat out"
    assert_equal [], found.fetch("P3-02"), "a phase named in words is not an ID"
  end

  test "keeps a dependency that the phase files do not list, so the Factory waits instead of starting on a typo" do
    task = PlanIssues.tasks([ File.join(@root, "docs/plan/phases/phase-1-domain.md") ]).find { |t| t.id == "P1-01" }

    assert_equal [ "P0-01" ], task.depends
  end

  test "puts the plan-depends marker under the plan-task marker, and none when the task waits on nothing" do
    found = PlanIssues.tasks(Dir[File.join(@root, "docs/plan/phases/*.md")].sort).to_h { |t| [ t.id, t ] }

    assert_match(/\A<!-- plan-task: P2-01 -->\n<!-- plan-depends: P1-01 -->\n\*\*P2-01\*\*/, PlanIssues.body(found.fetch("P2-01"), @root))
    assert_match(/\A<!-- plan-task: P1-03 -->\n\*\*P1-03\*\*/, PlanIssues.body(found.fetch("P1-03"), @root))
    assert_includes PlanIssues.body(found.fetch("P2-01"), @root), "**Depends**\n\nP1-01"
  end

  test "leaves out a task marked done in a phase the run does not open" do
    write_more_phases
    stub_existing([])
    stub_request(:post, "#{API}/repos/apps/brain/issues").to_return(json({ "number" => 1 }))

    status, _, err = run_plan("--phase", "1")

    assert_equal 0, status, err
    assert_requested(:post, "#{API}/repos/apps/brain/issues") { |req| JSON.parse(req.body)["body"].start_with?("<!-- plan-task: P1-01 -->\n**P1-01**") }
    assert_not_requested(:post, "#{API}/repos/apps/brain/issues") { |req| JSON.parse(req.body)["body"].include?("plan-depends") }
  end

  test "a dry run of --update-markers prints each open issue's marker, names a wait that never ends, and changes nothing" do
    stub_existing(OPEN_ISSUES)
    patch = stub_request(:patch, %r{#{API}/repos/apps/brain/issues/\d+})

    status, out, err = run_plan("--update-markers", "--dry-run")

    assert_equal 0, status, err
    assert_not_requested patch
    assert_equal <<~OUT, out
      plan-issues: the plan-depends marker of each open plan issue (dry run, nothing sent)
        #10 P1-01: <!-- plan-depends: P0-01 -->  WAITS FOREVER: no issue carries P0-01
        #11 P2-01: <!-- plan-depends: P1-01 -->
        #12 P2-03: <!-- plan-depends: P2-01 -->
        #13 P1-03: no marker
        #14 P1-02: marked done in the phase files, left as is
      plan-issues: would change 3, already so 1
    OUT
  end

  test "--update-markers adds, refreshes and removes only the marker line, on the open issues that need it" do
    stub_existing(OPEN_ISSUES)
    patch = stub_request(:patch, %r{#{API}/repos/apps/brain/issues/\d+}).to_return(json({}))

    status, out, err = run_plan("--update-markers")

    assert_equal 0, status, err
    assert_match(/changed 3, already so 1/, out)
    assert_requested patch, times: 3
    {
      10 => "Owner's note.\n\n<!-- plan-task: P1-01 -->\n<!-- plan-depends: P0-01 -->\nold",
      11 => "<!-- plan-task: P2-01 -->\n<!-- plan-depends: P1-01 -->\nbody",
      13 => "<!-- plan-task: P1-03 -->\nx"
    }.each do |number, body|
      assert_requested(:patch, "#{API}/repos/apps/brain/issues/#{number}", body: { body: body })
    end
  end

  test "--update-markers keeps to the phases asked for" do
    stub_existing(OPEN_ISSUES)
    patch = stub_request(:patch, %r{#{API}/repos/apps/brain/issues/\d+}).to_return(json({}))

    _, out, = run_plan("--update-markers", "--phase", "2")

    assert_match(/changed 1, already so 1/, out)
    assert_requested patch, times: 1
    assert_requested :patch, "#{API}/repos/apps/brain/issues/11"
  end

  test "--update-markers keeps the issues a person named in an older marker, in the one marker line" do
    found = PlanIssues.tasks(Dir[File.join(@root, "docs/plan/phases/*.md")].sort).to_h { |t| [ t.id, t ] }

    assert_equal "<!-- plan-task: P2-01 -->\n<!-- plan-depends: P1-01 #12 -->\nold\nOwner: \nbody",
      PlanIssues.with_marker("<!-- plan-task: P2-01 -->\nold\nOwner: <!-- plan-depends: #12 -->\nbody", found.fetch("P2-01"))
    assert_equal "<!-- plan-task: P1-03 -->\n<!-- plan-depends: #7 -->\nx",
      PlanIssues.with_marker("<!-- plan-task: P1-03 -->\n<!-- plan-depends: P1-02 #7 #7 -->\nx", found.fetch("P1-03")),
      "a task that waits on no task keeps the issue it was given"
    stub_existing([ { "number" => 20, "state" => "open", "body" => "<!-- plan-task: P2-01 -->\n<!-- plan-depends: P1-01 #12 -->\nbody" } ])

    _, out, = run_plan("--update-markers", "--dry-run")

    assert_includes out, "#20 P2-01: <!-- plan-depends: P1-01 #12 -->"
    assert_match(/would change 0, already so 1/, out)
  end

  test "--update-markers keeps a CRLF body's line ending, and sends a body that is already right only once" do
    stub_existing([
      { "number" => 20, "state" => "open", "body" => "<!-- plan-task: P2-01 -->\r\n<!-- plan-depends: P1-01 -->\r\nbody" },
      { "number" => 21, "state" => "open", "body" => "<!-- plan-task: P2-03 -->\n<!-- plan-depends: P2-01 -->\r\nbody" },
      { "number" => 22, "state" => "open", "body" => "Note\r\n<!-- plan-task: P2-01 -->\r\nbody" }
    ])
    patch = stub_request(:patch, %r{#{API}/repos/apps/brain/issues/\d+}).to_return(json({}))

    _, out, = run_plan("--update-markers")

    assert_match(/changed 1, already so 2/, out)
    assert_requested patch, times: 1
    assert_requested(:patch, "#{API}/repos/apps/brain/issues/22", body: { body: "Note\r\n<!-- plan-task: P2-01 -->\r\n<!-- plan-depends: P1-01 -->\r\nbody" })
  end

  OPEN_ISSUES = [
    { "number" => 10, "state" => "open", "body" => "Owner's note.\n\n<!-- plan-task: P1-01 -->\n<!-- plan-depends: P0-07 -->\nold" },
    { "number" => 11, "state" => "open", "body" => "<!-- plan-task: P2-01 -->\nbody" },
    { "number" => 12, "state" => "open", "body" => "<!-- plan-task: P2-03 -->\n<!-- plan-depends: P2-01 -->\nbody" },
    { "number" => 13, "state" => "open", "body" => "<!-- plan-task: P1-03 -->\n<!-- plan-depends: P1-02 -->\nx" },
    { "number" => 14, "state" => "open", "body" => "<!-- plan-task: P1-02 -->" },
    { "number" => 15, "state" => "closed", "body" => "<!-- plan-task: P2-02 -->" },
    { "number" => 16, "state" => "open", "body" => "written by hand" }
  ].freeze

  private
    def write_more_phases
      File.write(File.join(@root, "docs/plan/phases/phase-0-foundations.md"), PHASE_0)
      File.write(File.join(@root, "docs/plan/phases/phase-3-app-write.md"), PHASE_3)
    end

    # A scratch repository whose origin is url, read through GIT_DIR, and a git whose only credential helper writes
    # what it was asked (and GIT_TERMINAL_PROMPT) to the log it yields, then answers with a token.
    def with_origin(url)
      Dir.mktmpdir("origin") do |dir|
        system("git", "init", "-q", dir, exception: true)
        system("git", "-C", dir, "remote", "add", "origin", url, exception: true)
        log = File.join(dir, "credential.log")
        helper = %(!f() { echo "prompt=$GIT_TERMINAL_PROMPT" > "#{log}"; cat >> "#{log}"; printf "username=brain\\npassword=fj_from_git\\n"; }; f)
        vars = { "GIT_DIR" => File.join(dir, ".git"), "GIT_CONFIG_NOSYSTEM" => "1", "GIT_CONFIG_GLOBAL" => File::NULL,
                 "GIT_CONFIG_COUNT" => "2", "GIT_CONFIG_KEY_0" => "credential.helper", "GIT_CONFIG_VALUE_0" => "",
                 "GIT_CONFIG_KEY_1" => "credential.helper", "GIT_CONFIG_VALUE_1" => helper, "GIT_TERMINAL_PROMPT" => nil }
        before = vars.keys.to_h { |key| [ key, ENV[key] ] }
        begin
          ENV.update(vars)
          yield log
        ensure
          ENV.update(before)
        end
      end
    end

    def run_plan(*args)
      out, err = StringIO.new, StringIO.new
      status = PlanIssues.main(args, ENV_VARS, out: out, err: err, root: @root)
      [ status, out.string, err.string ]
    end

    def json(body) = { status: 200, headers: { "Content-Type" => "application/json" }, body: JSON.generate(body) }

    def stub_existing(issues)
      stub_request(:get, "#{API}/repos/apps/brain/issues").with(query: hash_including({})).to_return(json(issues))
    end
end
