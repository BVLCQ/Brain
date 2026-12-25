require "test_helper"
require "open3"
require "tmpdir"
require "zlib"

load Rails.root.join("script/data-gate").to_s

class DataGateTest < ActiveSupport::TestCase
  SYNTHETIC_TERMS = <<~TERMS
    # Synthetic terms for testing only
    canary: synthetic-canary-9f3a2c1b
    QuasarCorp
    person: Zephira
    person: Tov
    regex: ACC-[0-9]{6}
  TERMS

  def setup
    @terms = DataGate.parse_terms(SYNTHETIC_TERMS)
  end

  test "refuses plain term as raw substring including -demo suffix" do
    assert_includes scan("deploy QuasarCorp_prod"), DataGate::PRIVATE_RULE
    assert_includes scan("connect QuasarCorpVPN"), DataGate::PRIVATE_RULE
    assert_includes scan("tenant QuasarCorp-demo"), DataGate::PRIVATE_RULE
    assert_empty scan("Forno & Farinha padaria")
  end

  test "refuses person term as whole word and rejects non-cast -demo suffix" do
    assert_includes scan("reunião com Zephira amanhã"), DataGate::PRIVATE_RULE
    assert_includes scan("Zephira-demo não esconde nome real"), DataGate::PRIVATE_RULE
    assert_empty scan("zephiramente não casa palavra inteira")
  end

  test "exempts only declared fictional cast for person terms" do
    cast_firsts = %w[marina-demo heitor-demo sonia-demo caio-demo].map { |slug| slug.split("-").first.capitalize }
    cast_terms = DataGate.parse_terms(cast_firsts.map { |name| "person: #{name}" }.join("\n") + "\n")

    assert_empty DataGate.scan_line("marina-demo e heitor-demo e sonia-demo e caio-demo", cast_terms, home: "")
    assert_includes DataGate.scan_line("#{cast_firsts.first} sem sufixo", cast_terms, home: ""), DataGate::PRIVATE_RULE
  end

  test "matches 3+ char curated person name parts" do
    assert_includes scan("conversa com Tov na terça"), DataGate::PRIVATE_RULE
    assert_empty scan("tovamento técnico")
  end

  test "normalizes NFKC, casefold, invisible Cf chars, and Cyrillic confusables" do
    assert_includes scan("Qua\u200bsarCorp"), DataGate::PRIVATE_RULE
    assert_includes scan("Zeph\u00adira"), DataGate::PRIVATE_RULE
    assert_includes scan("\u200eQUASARCORP"), DataGate::PRIVATE_RULE
    assert_includes scan("\uff31\uff55\uff41\uff53\uff41\uff52Corp"), DataGate::PRIVATE_RULE

    m_terms = DataGate.parse_terms("person: Morvath\n")
    assert_includes DataGate.scan_line("\u041corvath", m_terms, home: ""), DataGate::PRIVATE_RULE
  end

  test "matches regex and canary lines" do
    assert_includes scan("account ACC-123456"), DataGate::PRIVATE_RULE
    assert_includes scan("synthetic-canary-9f3a2c1b"), DataGate::PRIVATE_RULE
  end

  test "refuses non-reserved emails and allows reserved domains" do
    bad_email = [ "pessoa", "empresa.com.br" ].join("@")
    assert_includes scan("fale com #{bad_email}"), "email address"
    assert_empty scan("contato@example.com e teste@demo.test e 123+bot@users.noreply.github.com")
  end

  test "refuses personal home paths and allows placeholders and declared cast" do
    bad_path = [ "", "Users", "fulano", "projetos" ].join("/")
    assert_includes scan(bad_path), "machine home path"
    assert_empty scan("/Users/marina-demo/projetos /Users/you/projetos")
  end

  test "refuses secrets and non-placeholder Slack workspaces" do
    slack_tok = [ "xoxb", "12345" + "67890", "abcdef12345" ].join("-")
    gh_tok = [ "ghp", "12345" + "67890abcdefghij123456" ].join("_")
    aws_key = "AKIA" + "12345" + "67890ABCDEF"
    slack_ws = "https://" + "padaria-real" + ".slack.com/archives/C123"

    assert_includes scan(slack_tok), "Slack token"
    assert_includes scan(gh_tok), "GitHub token"
    assert_includes scan(aws_key), "AWS key"
    assert_includes scan(slack_ws), "Slack workspace"
    assert_empty scan("https://example.slack.com/archives/C123")
  end

  test "refuses a hard-coded password assignment on the platform's pattern, eight characters or more" do
    eight = "a" * 8
    %w[password passwd secret api_key api-key apikey token].each do |keyword|
      assert_includes scan(assignment(keyword, quoted(eight))), DataGate::PASSWORD_RULE, keyword
    end
    assert_includes scan(assignment("PASSWORD", quoted(eight), " = ")), DataGate::PASSWORD_RULE
    assert_includes scan(assignment("token", quoted(eight, "'"), "=")), DataGate::PASSWORD_RULE
  end

  test "reads no password assignment below eight characters, behind the platform's prefix, in a bare name or on a marked line" do
    assert_empty scan(assignment("secret", quoted("a" * 7)))
    assert_empty scan(assignment("token", quoted([ "app-builder.", "x" * 8 ].join)))
    assert_empty scan(assignment("secret", "the_pasted_key"))
    assert_empty scan(marked(assignment("secret", quoted("a" * 8))))
  end

  test "refuses a password assignment across Python's Unicode whitespace: NBSP, U+2028, U+2029, U+0085 and U+001C separate, and end the literal" do
    [ "\u00a0", "\u2028", "\u2029", "\u0085", "\u001c" ].each do |space|
      assert_includes scan(assignment("token", quoted("a" * 8), "#{space}= ")), DataGate::PASSWORD_RULE, "U+%04X" % space.ord
      assert_includes scan(assignment("secret", quoted("a" * 8, "'"), "#{space}#{space}:")), DataGate::PASSWORD_RULE, "U+%04X" % space.ord
      assert_empty scan(assignment("secret", quoted("abcd#{space}efgh1234"))), "inside the literal, U+%04X" % space.ord
    end
  end

  test "lets the marker skip the secret rules as a block, and nothing else" do
    slack_tok = [ "xoxb", "12345" + "67890", "abcdef12345" ].join("-")
    bad_email = [ "pessoa", "empresa.com.br" ].join("@")

    assert_empty scan(marked(slack_tok))
    assert_includes scan(marked("reunião com Zephira amanhã")), DataGate::PRIVATE_RULE
    assert_includes scan(marked("fale com #{bad_email}")), "email address"
  end

  test "reads the marker only at a line's end, after any trailing whitespace" do
    marked_probe = marked(assignment("secret", quoted("a" * 8)))
    [ "", " ", "\t", "\r", "\n" ].each do |tail|
      assert_empty scan(marked_probe + tail), "trailing #{tail.inspect}"
    end
    assert_includes scan(marked_probe + " and then more text"), DataGate::PASSWORD_RULE
    assert_includes scan("# secret-scan: allow " + assignment("secret", quoted("a" * 8))), DataGate::PASSWORD_RULE
  end

  # An `allow:` line of a term list, built in code. `main`'s gate reads such a line of the owner's real list as a
  # plain term, so a test file that carries one verbatim is refused by the gate a pull request is judged by; built
  # here, this file holds none, whatever the list allows.
  ALLOW_PREFIX = "allow" ": "

  def allow_line(literal)
    ALLOW_PREFIX + literal + "\n"
  end

  test "blanks a literal the term list allows from the term view and the secret rules, and from nothing else" do
    allowed = DataGate.parse_terms(SYNTHETIC_TERMS + allow_line("zephirina-probe-7") + allow_line("Zephira-demo"))
    bad_path = [ "", "Users", "fulano", "projetos" ].join("/")
    path_terms = DataGate.parse_terms(SYNTHETIC_TERMS + allow_line(bad_path))

    assert_empty DataGate.scan_line(assignment("secret", quoted("ZEPHIRINA-PROBE-7")), allowed, home: "")
    assert_includes DataGate.scan_line(assignment("secret", quoted("zephirina-probe-8")), allowed, home: ""), DataGate::PASSWORD_RULE
    assert_empty DataGate.scan_line("Zephira-demo", allowed, home: "")
    assert_includes DataGate.scan_line("Zephira sem sufixo", allowed, home: ""), DataGate::PRIVATE_RULE
    assert_includes DataGate.scan_line(bad_path, path_terms, home: ""), "machine home path"
  end

  test "keeps reading an allow: line as the plain term it always was, and adds the platform's allowance on top" do
    entries = DataGate.parse_terms("person: Zephira\n" + allow_line("Zephira-demo"))
    kept = entries.find { |entry| entry.raw == allow_line("Zephira-demo").chomp }

    assert_equal :plain, kept.kind
    assert_includes DataGate.scan_line(allow_line("Zephira-demo").upcase.chomp, [ kept ], home: ""), DataGate::PRIVATE_RULE
    assert_empty DataGate.scan_line(allow_line("Zephira-demo").chomp, entries, home: ""), "with the allowance, as on the platform"
  end

  test "fails closed on an allow literal shorter than a term" do
    assert_raises(DataGate::GateError) { DataGate.parse_terms("person: Zephira\n" + allow_line("ab")) }
  end

  test "parses an allow: literal of four characters, the floor" do
    entries = DataGate.parse_terms(SYNTHETIC_TERMS + allow_line("abcd"))

    assert_equal :allow, entries.find { |entry| entry.raw == "abcd" }.kind
  end

  test "refuses a committed hard-coded password in a range by file, line and rule, and passes the marked line" do
    with_temp_repo do |repo, terms_file, base_sha|
      probes = [ assignment("token", quoted("nunca-emitido")), marked(assignment("secret", quoted("a" * 8))) ]
      File.write(File.join(repo, "probe.rb"), probes.join("\n") + "\n")
      git(repo, "add", "probe.rb")
      git(repo, "commit", "-m", "Add probe")

      out, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, status.exitstatus
      assert_match(/\A✗ data gate: findings in [^\n]+\n  ✗ probe\.rb \(commit [0-9a-f]{9}\):1 \[password assignment\]\n\z/, out)
    end
  end

  test "refuses phone, CPF, CNPJ, and non-loopback IP shapes without false positives" do
    phone_fmt = "(11) " + "98765" + "-" + "4321"
    phone_compact = "11" + "98765" + "4321"
    cpf = [ "123", "456", "789" ].join(".") + "-01"
    cnpj = [ "12", "345", "678" ].join(".") + "/0001-95"
    ip = [ "192", "168", "10", "25" ].join(".")

    assert_includes scan("telefone #{phone_fmt}"), "phone number"
    assert_includes scan("celular #{phone_compact}"), "phone number"
    assert_empty scan("cli.py:1823-1826 e anos 2024-2026")

    assert_includes scan("CPF #{cpf}"), "CPF/CNPJ"
    assert_includes scan("CNPJ #{cnpj}"), "CPF/CNPJ"

    assert_includes scan("servidor #{ip}"), "IP address"
    assert_empty scan("http://127.0.0.1:8790 e Rails 8.1.4.1 e v1.2.3.4")
  end

  test "allows owner name only on LICENSE line 3 copyright notice" do
    assert_empty DataGate.scan_line("Copyright (c) 2026 Zephira", @terms, home: "", file_path: "LICENSE", line_number: 3)
    assert_includes DataGate.scan_line("Copyright (c) 2026 Zephira", @terms, home: "", file_path: "LICENSE", line_number: 4), DataGate::PRIVATE_RULE
    assert_includes DataGate.scan_line("Copyright (c) 2026 Zephira", @terms, home: "", file_path: "README.md", line_number: 3), DataGate::PRIVATE_RULE
  end

  test "fails closed on invalid private terms lists" do
    assert_raises(DataGate::GateError) { DataGate.load_terms("/nonexistent/path/private-terms") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("# only comments\n   \n") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("abc\n") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("canary: ab\n") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("person: Jo\n") }
    assert_raises(DataGate::GateError) { DataGate.parse_terms("regex: [unclosed\n") }
  end

  test "prints file and line locally and only rule in CI mode, never printing the term" do
    with_temp_repo do |repo, terms_file, base_sha|
      File.write(File.join(repo, "notes.txt"), "linha limpa\nreferência QuasarCorp aqui\n")
      git(repo, "add", "notes.txt")
      git(repo, "commit", "-m", "Add note")

      local_out, _, local_status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, local_status.exitstatus
      assert_includes local_out, "notes.txt"
      assert_includes local_out, ":2"
      assert_includes local_out, DataGate::PRIVATE_RULE
      refute_includes local_out, "QuasarCorp"

      ci_out, _, ci_status = run_gate("--ci", "--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, ci_status.exitstatus
      assert_includes ci_out, DataGate::PRIVATE_RULE
      refute_includes ci_out, "notes.txt"
      refute_includes ci_out, ":2"
      refute_includes ci_out, "QuasarCorp"
    end
  end

  test "detects opaque attachments including deleted blobs, zlib streams, and disallowed images" do
    with_temp_repo do |repo, terms_file, base_sha|
      File.binwrite(File.join(repo, "secret.pdf"), "%PDF-1.7\nbody")
      git(repo, "add", "secret.pdf")
      git(repo, "commit", "-m", "Add pdf")
      git(repo, "rm", "secret.pdf")
      git(repo, "commit", "-m", "Remove pdf")

      out, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, status.exitstatus
      assert_includes out, DataGate::OPAQUE_RULE

      head2 = git(repo, "rev-parse", "HEAD").strip
      File.binwrite(File.join(repo, "disguised.txt"), Zlib::Deflate.deflate("hidden payload" * 20))
      git(repo, "add", "disguised.txt")
      git(repo, "commit", "-m", "Add zlib")

      out2, _, status2 = run_gate("--root", repo, "--base", head2, "--terms", terms_file)
      assert_equal DataGate::FOUND, status2.exitstatus
      assert_includes out2, DataGate::OPAQUE_RULE

      head3 = git(repo, "rev-parse", "HEAD").strip
      File.binwrite(File.join(repo, "stray.png"), "\x89PNG\r\n\x1a\n".b)
      git(repo, "add", "stray.png")
      git(repo, "commit", "-m", "Add stray image")

      out3, _, status3 = run_gate("--root", repo, "--base", head3, "--terms", terms_file)
      assert_equal DataGate::FOUND, status3.exitstatus
      assert_includes out3, DataGate::MEDIA_RULE
    end
  end

  test "scans UTF-16LE binary text and new commit identities" do
    with_temp_repo do |repo, terms_file, base_sha|
      utf16 = "\ufeffQuasarCorp note\n".encode(Encoding::UTF_16LE)
      File.binwrite(File.join(repo, "wide.dat"), utf16)
      git(repo, "add", "wide.dat")
      git(repo, "commit", "-m", "Add wide file")

      out, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, status.exitstatus
      assert_includes out, DataGate::PRIVATE_RULE
      refute_includes out, "QuasarCorp"

      head2 = git(repo, "rev-parse", "HEAD").strip
      File.write(File.join(repo, "ok.txt"), "clean text\n")
      git(repo, "add", "ok.txt")
      env = { "GIT_AUTHOR_NAME" => "Zephira", "GIT_AUTHOR_EMAIL" => "z@example.com" }
      git(repo, "commit", "-m", "Clean commit", env: env)

      out2, _, status2 = run_gate("--root", repo, "--base", head2, "--terms", terms_file)
      assert_equal DataGate::FOUND, status2.exitstatus
      assert_includes out2, "commit identity"
      refute_includes out2, "Zephira"
    end
  end

  test "refuses a commit e-mail outside the allow-list without printing it" do
    with_temp_repo do |repo, terms_file, base_sha|
      File.write(File.join(repo, "ok.txt"), "clean text\n")
      git(repo, "add", "ok.txt")
      git(repo, "commit", "-m", "Clean commit", env: { "GIT_COMMITTER_EMAIL" => [ "build", "corp-internal.net" ].join("@") })

      out, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file, "--ci")
      assert_equal DataGate::FOUND, status.exitstatus
      assert_includes out, DataGate::IDENTITY_RULE
      refute_includes out, "corp-internal"
    end
  end

  test "refuses an outside e-mail even when a remote-tracking ref already has it" do
    with_temp_repo do |repo, terms_file, base_sha|
      File.write(File.join(repo, "ok.txt"), "clean text\n")
      git(repo, "add", "ok.txt")
      git(repo, "commit", "-m", "Clean commit", env: { "GIT_AUTHOR_EMAIL" => [ "merger", "noreply.corp-internal.net" ].join("@") })
      git(repo, "update-ref", "refs/remotes/origin/main", "HEAD")

      out, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::FOUND, status.exitstatus
      assert_includes out, DataGate::IDENTITY_RULE
    end
  end

  test "allows the owner's GitHub no-reply and fictional domains, not another GitHub user's no-reply" do
    with_temp_repo do |repo, terms_file, base_sha|
      owner = DataGate::OWNER_COMMIT_MAILS.first
      { "a.txt" => owner.upcase, "b.txt" => "demo@example.org", "c.txt" => "bot@ci.invalid" }.each do |file, mail|
        File.write(File.join(repo, file), "clean text\n")
        git(repo, "add", file)
        git(repo, "commit", "-m", "Clean commit", env: { "GIT_AUTHOR_EMAIL" => mail, "GIT_COMMITTER_EMAIL" => mail })
      end

      _, _, status = run_gate("--root", repo, "--base", base_sha, "--terms", terms_file)
      assert_equal DataGate::CLEAN, status.exitstatus

      head = git(repo, "rev-parse", "HEAD").strip
      File.write(File.join(repo, "d.txt"), "clean text\n")
      git(repo, "add", "d.txt")
      git(repo, "commit", "-m", "Clean commit", env: { "GIT_AUTHOR_EMAIL" => "1+someone-demo@users.noreply.github.com" })

      out, _, status2 = run_gate("--root", repo, "--base", head, "--terms", terms_file)
      assert_equal DataGate::FOUND, status2.exitstatus
      assert_includes out, DataGate::IDENTITY_RULE
    end
  end

  test "refuses a fictional-domain commit e-mail that carries a private term, in its domain or its local part" do
    with_temp_repo do |repo, terms_file, base_sha|
      term = File.read(terms_file).lines.map(&:strip).reject { |l| l.empty? || l.start_with?("#") }.first
      [ [ "merge", "#{term}.invalid" ], [ term, "example.com" ] ].each_with_index do |(local, domain), i|
        File.write(File.join(repo, "t#{i}.txt"), "clean text\n")
        git(repo, "add", "t#{i}.txt")
        git(repo, "commit", "-m", "Clean commit", env: { "GIT_AUTHOR_EMAIL" => [ local, domain ].join("@") })
        head = git(repo, "rev-parse", "HEAD~1").strip

        out, _, status = run_gate("--root", repo, "--base", head, "--terms", terms_file, "--ci")
        assert_equal DataGate::FOUND, status.exitstatus, "#{local}@#{domain}"
        assert_includes out, DataGate::PRIVATE_RULE
        refute_includes out, term
      end
    end
  end

  test "refuses a commit e-mail without an @ or a local part" do
    with_temp_repo do |repo, terms_file, base_sha|
      [ "ci.test", "@example.com", "a@b@example.com" ].each_with_index do |mail, i|
        File.write(File.join(repo, "m#{i}.txt"), "clean text\n")
        git(repo, "add", "m#{i}.txt")
        git(repo, "commit", "-m", "Clean commit", env: { "GIT_AUTHOR_EMAIL" => mail })
        head = git(repo, "rev-parse", "HEAD~1").strip

        out, _, status = run_gate("--root", repo, "--base", head, "--terms", terms_file)
        assert_equal DataGate::FOUND, status.exitstatus, mail
        assert_includes out, DataGate::IDENTITY_RULE
      end
    end
  end

  test "git hooks fail closed when required binaries are missing" do
    hook = Rails.root.join("script/hooks/pre-commit").to_s
    _, err, status = Open3.capture3({ "PATH" => "/nonexistent" }, "/usr/bin/env", "bash", hook)
    assert_equal 127, status.exitstatus, "Expected exit 127, got #{status.exitstatus}: #{err}"
  end

  private
    def scan(line)
      DataGate.scan_line(line, @terms, home: "")
    end

    # A line as the platform's rule reads it: the keyword, `:` or `=`, then a quoted literal.
    def assignment(keyword, value, glue = ": ")
      [ keyword, glue, value ].join
    end

    def quoted(value, mark = "\"")
      [ mark, value, mark ].join
    end

    def marked(line)
      "#{line}  # secret-scan: allow"
    end

    def run_gate(*args)
      Open3.capture3(Rails.root.join("script/data-gate").to_s, *args)
    end

    def git(repo, *args, env: {})
      full_env = {
        "GIT_AUTHOR_NAME" => "Demo",
        "GIT_AUTHOR_EMAIL" => "demo@example.com",
        "GIT_COMMITTER_NAME" => "Demo",
        "GIT_COMMITTER_EMAIL" => "demo@example.com"
      }.merge(env)
      out, err, status = Open3.capture3(full_env, "git", "-C", repo, *args)
      raise "git #{args.join(' ')} failed: #{err}" unless status.success?

      out
    end

    def with_temp_repo
      Dir.mktmpdir do |dir|
        repo = File.join(dir, "repo")
        FileUtils.mkdir_p(repo)
        terms_file = File.join(dir, "private-terms")
        File.write(terms_file, SYNTHETIC_TERMS)

        git(repo, "init", "-q", "-b", "main")
        File.write(File.join(repo, "README.md"), "Forno & Farinha\n")
        git(repo, "add", "README.md")
        git(repo, "commit", "-m", "Initial commit")
        base_sha = git(repo, "rev-parse", "HEAD").strip

        yield repo, terms_file, base_sha
      end
    end
end
