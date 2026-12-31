require "test_helper"

# What he is told of a permission after a removal that was partly refused (#138): every part that may stay × every way to
# remove. In each cell the file is what is true, and the event, the toast, Agentes, the question's page and the next
# restricted run's list say the same.
class PartialRemovalTest < ActionDispatch::IntegrationTest
  include Restoring

  RULE = "mcp__github__get_issue"

  # What refuses to go, and what became of the permission before: held, taken by Tirar, or never given.
  STAYS = {
    "nothing" => [ [], :held ],
    "the rules, a link" => [ %i[ rules ], :held ],
    "the rules and the token, their folder read-only" => [ %i[ folder ], :held ],
    "the token, a link" => [ %i[ token ], :held ],
    "the token, a link, the permission taken before" => [ %i[ token ], :taken ],
    "the token, its folder read-only, no permission ever" => [ %i[ folder ], :never ],
    "the token and an empty rules file, their folder read-only" => [ %i[ folder ], :taken ],
    "the rules and the server" => [ %i[ rules server ], :held ],
    "the server" => [ %i[ server ], :held ],
    "the token and the server" => [ %i[ token server ], :held ],
    "nobody can look, as their folder is closed to Brain" => [ %i[ closed ], :held ],
    "nobody can look, as the folder above is closed to Brain" => [ %i[ closed_above ], :held ]
  }.freeze

  WAYS = {
    "Desconectar" => -> { delete settings_agent_connection_path("claude-code") },
    "Desfazer o Conectar" => -> { post undo_path(@connected) },
    "Desfazer together with another event" => -> { post undo_path(@other), params: { together: [ @connected.id ] } },
    "Tirar" => -> { delete settings_agent_rule_path("claude-code"), params: { rule: RULE } }
  }.freeze

  # What a restore set aside, in the file beside the rules': what refuses to go, and the active rules, which go all the same.
  ASIDE_STAYS = {
    "nothing" => [ [], [] ],
    "the file beside, locked" => [ %i[ aside_locked ], [] ],
    "the file beside, unreadable, a link" => [ %i[ aside ], [] ],
    "the file beside alone, with active rules that go" => [ %i[ aside_locked ], %w[ Grep ] ],
    "the file beside, their folder read-only" => [ %i[ folder ], [] ]
  }.freeze
  CONNECT = { "Conectar" => -> { post settings_agent_connection_path("claude-code"), params: { connection: { relay: "0", write: "0" } } } }.freeze

  CLOSED = %i[ closed closed_above ].freeze

  # An undo says "Desfeito" and not that the server or the token's file stayed, while no permission did. It is true of the
  # permission, which is this matrix's question; saying the rest is an issue of its own.
  UNDO_SAYS_ONLY = "Desfeito: "

  teardown { @closed&.each { File.chmod(0o700, it) if File.exist?(it) } }

  setup do
    @machine = @harness_machine.install("claude-code")
    @harness, @question = harnesses(:claude_code), questions(:github_issue)
    @harness.update!(mcp_registered: true, cli_installed: true, skill_installed: true, hook_installed: false)
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  WAYS.each do |way, act|
    STAYS.each do |what, (parts, permission)|
      test "#{way} tells the truth of the permission when what stays is: #{what}" do
        closed = parts.intersect?(CLOSED)
        skip "root reads a closed folder" if closed && Process.uid.zero?

        prepare(permission)
        hold_back(parts) do
          instance_exec(&act)
          @toast = flash.to_h.values.join(" ")
          @held = closed || (File.exist?(rules_path) && File.read(rules_path).include?(RULE))

          assert_equal expected_to_stay?(way, parts, permission), @held
          assert_equal permission == :taken || (permission == :held && !@held), withdrawn?, "the event"
          assert_toast way
          assert_pages(permission, readable: !closed && parts.exclude?(:rules))
        end

        put_right
        assert_includes File.read(rules_path), RULE if closed
        assert_pages(permission, readable: true)
      end
    end
  end

  WAYS.except("Tirar").merge(CONNECT).each do |way, act|
    ASIDE_STAYS.each do |what, (parts, active)|
      test "#{way}, with a rule a restore set aside, tells whether it may return when what stays is: #{what}" do
        prepare(:never)
        @harness.update!(mcp_registered: false, cli_installed: false, skill_installed: false) if way == "Conectar"
        restore_a_copy_from_before_he_granted_it
        assert_equal "#{RULE}\n", File.read(aside_path)
        File.write(rules_path, active.map { "#{it}\n" }.join)
        hold_back(parts) { instance_exec(&act) }
        toast = flash.to_h.values.join(" ")

        assert_equal parts.any?, toast.include?("só volta a valer se você voltar para o Brain em que a liberou"), toast
        assert_no_match(/sempre continua no arquivo/, toast)
        assert_empty File.exist?(rules_path) ? File.read(rules_path) : "", "nothing is allowed now"
        assert_equal [ ("aside" if parts.any?) ], @harness.events.where(action: "harness_disconnected").map { it.particulars["kept"] } unless way == "Conectar"

        put_right
        go_back_to_the_brain_that_granted_it
        get settings_agents_path(agente: "claude-code")
        assert_select "[data-agent-rule='#{RULE}'] [data-command=agent-rule-withdraw]", { count: parts.any? ? 1 : 0 }, "it returns, where he was told, only when he was told"
      end
    end
  end

  test "an agent that relays the undo is told so too" do
    prepare(:held)
    hold_back(%i[ folder ]) { post undo_path(@connected, format: :json) }

    assert_match(/liberou para Claude Code sempre continua no arquivo/, response.parsed_body["summary"])
  end

  private
    def grant = acting_as(:owner) { Question.find(@question.id).respond(answer: "liberar sempre") }
    def told(state) = [ Backup::Restore::Closing.settle(state), Backup::Restore::Beside.follow(state) ]
    def restore_a_copy_from_before_he_granted_it = told(switched_from(another_brain { grant }))

    def go_back_to_the_brain_that_granted_it
      restored = another_brain
      with_the_files_as_they_are { grant }
      told switched_from(restored, back: true)
    end

    def prepare(permission)
      @other = acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a lenha hoje") && tasks(:forno).events.order(:id).last }
      unless permission == :never
        acting_as(:owner) { @question.respond(answer: "liberar sempre") }
        acting_as(:agent) { @question.apply(how: "segui", prov: "observado", source: "SRC-0901") }
      end
      acting_as(:owner) { @harness.withdraw_rule(RULE) } if permission == :taken
      @connected = acting_as(:owner) { @harness.track_event(:connected, particulars: { agent: @harness.name, scopes: %w[ read ], folder: false }) }

      FileUtils.mkdir_p(File.dirname(token_path))
      # This Brain's own, or the files would be another's and stay whole.
      File.write(token_path, acting_as(:owner) { AccessToken.issue(scopes: %w[ read ], harness: @harness) }.token)
    end

    # A folder that refuses is Harness::Home's refusal, as CI's user may write in any.
    def hold_back(parts, &)
      @links = { rules: rules_path, token: token_path, aside: aside_path }.slice(*parts).values.select { File.exist?(it) }
      @links.each { File.rename(it, "#{it}.real"); File.symlink("#{it}.real", it) }
      File.write(File.join(@machine.root, ".claude.json"), "{ esquecido,") if parts.include?(:server)

      @closed = { closed: File.dirname(rules_path), closed_above: File.dirname(rules_path, 2) }.slice(*parts).values.each { File.chmod(0, it) }

      refused = { folder: File.dirname(rules_path), aside_locked: aside_path }.slice(*parts).values.first
      refused ? refusing_in(refused, &) : yield
    end

    def refusing_in(folder)
      real = %i[ write delete ].index_with { Harness::Home.instance_method(it) }
      real.each do |name, method|
        Harness::Home.define_method(name) do |path, *args, **options|
          raise Harness::Refused.new(:unwritable, path:) if path.start_with?(folder) && File.exist?(path)

          method.bind_call(self, path, *args, **options)
        end
      end
      yield
    ensure
      real.each { |name, method| Harness::Home.define_method(name, method) }
    end

    # He opens the folder, or takes the link away and puts the file it hid back.
    def put_right
      @closed.each { File.chmod(0o700, it) }
      @links.each { File.delete(it) if File.symlink?(it); File.rename("#{it}.real", it) if File.exist?("#{it}.real") }
    end

    def expected_to_stay?(way, parts, permission)
      permission == :held && parts.intersect?([ :rules, :folder, *CLOSED ])
    end

    def assert_toast(way)
      assert_equal @held && way != "Tirar", @toast.include?("sempre continua no arquivo"), @toast
      assert_no_match(/nada mais liberado|\ATirado/, @toast) if @held
      return assert(@toast.start_with?(UNDO_SAYS_ONLY), @toast) if way.start_with?("Desfazer")

      # Where it sends him is there.
      get settings_agents_path(agente: "claude-code")
      assert_select "[data-command=agent-disconnect]" if @toast.include?("desconecte de novo")
      assert_select "[data-agent-rules]" if @toast.include?("Liberado sempre")
    end

    def assert_pages(permission, readable:)
      get settings_agents_path(agente: "claude-code")
      assert_select "[data-agent-rule='#{RULE}'] a[href=?]", question_path(@question), count: (@held && readable ? 1 : 0)
      assert_select "[data-agent-rules-unread]", count: (@held && !readable ? 1 : 0)

      get question_path(@question)
      standing = %w[ in-force unread gone ].select { css_select("[data-rule-#{it}]").any? }
      expected = permission == :never ? [] : [ @held ? (readable ? "in-force" : "unread") : "gone" ]
      assert_equal expected, standing, "the question's page"

      assert_equal((@held && !readable ? :refuses : @held), next_run)
    end

    # The next restricted run's list has it, or that run refuses to start: connected again by then, as no other runs.
    def next_run
      Harness::Restriction.new(@harness.reload.tap { it.cli_installed = true }, prompt: "x", url: "http://127.0.0.1:3000", work_dir: @machine.root).allowed_tools.include?(RULE)
    rescue Harness::Refused
      :refuses
    end

    def withdrawn? = @harness.events.reload.where(action: "harness_rules_withdrawn").any?
    def rules_path = @harness.rules_file.path
    def aside_path = "#{rules_path}-aside"
    def token_path = Harness::TokenFile.new(slug: "claude-code", home: @machine.home).path
    def undo_path(event, **) = event_undo_path(event, **)
end
