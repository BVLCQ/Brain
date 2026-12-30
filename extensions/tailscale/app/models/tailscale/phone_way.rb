module Tailscale
  # The way (spec/11 §3): one `https` address of this computer, in the owner's network, that leads to Brain's port for phones and to nothing
  # else of the computer's. It changes that address alone, by its own port, and after each change it reads what Tailscale has:
  # that is what counts, and not how the program ended.
  class PhoneWay
    DOWNLOAD = "https://tailscale.com/download".freeze
    MACHINES = "https://login.tailscale.com/admin/machines".freeze
    PRICES = "https://tailscale.com/pricing".freeze
    # Those that his Tailscale's own window settles, where it has one.
    IN_THE_WINDOW = %i[ signed_out closed ].freeze
    WITHOUT_ONE = { "linux" => "https://tailscale.com/kb/1031/install-linux" }.tap { it.default = "https://tailscale.com/kb/1065/macos-variants" }.freeze
    # Where each other problem leads. One that is not here has only the button that looks again.
    LEADS = {
      missing: DOWNLOAD, unusable: DOWNLOAD, unread: DOWNLOAD, unapproved: MACHINES,
      refused: "https://tailscale.com/kb/1080/cli", https: "https://login.tailscale.com/admin/dns",
      taken: "https://tailscale.com/kb/1242/tailscale-serve", funnel: "https://tailscale.com/kb/1311/tailscale-funnel"
    }.freeze
    # With these the Core closes the door by itself: the internet reaches it, or the address is no longer one he accepted.
    CLOSES = %i[ funnel renamed ].freeze
    # Those about the address, and not about Tailscale on this computer.
    OF_THE_ADDRESS = %i[ https taken refused renamed lost ].freeze

    class << self
      def title = I18n.t("tailscale.title")

      # The app's name on the phone.
      def phone_program = "Tailscale"

      # What Tailscale adds to a request that came from the open internet.
      def refuses = %w[ Tailscale-Funnel-Request ]

      def look(port:)
        now = Standing.new(kept, port:)
        return { problem: problem(now.problem) } if now.problem

        { said: I18n.t("tailscale.said"), accept: accept(now.name), notices: notices(now) }
      end

      def open_program = Program.find.show

      # Answers the address. Asked again, for one that Brain keeps, it is that one or none.
      def turn_on(port:)
        now = Standing.new(kept, port:, within: nil)
        refuse(now.problem) if now.problem

        address = now.kept || Address.free(now.served, now.name, port)
        unless now.served.leads?(*address.to_a, port)
          refuse(:taken) if now.served.taken?(address.port)
          Program.find.call("serve", "--bg", "--yes", "--https=#{address.port}", "http://127.0.0.1:#{port}", seconds: Program.patience[:write])
          refuse(:unread) unless Served.read(Program.find).leads?(*address.to_a, port)
        end
        address.url
      rescue Program::Failed => failed
        refuse(failed.why)
      end

      # Takes back the address Brain keeps, or, when a cut came before it was known, each of Brain's ports that leads to its door.
      def turn_off
        return unless (door = kept.sent_to)

        program = Program.find
        served = Served.read(program)
        ours = kept.address ? [ Address.of(kept.address).to_a ] & served.leading_to(door) : served.leading_to(door).select { |_, port| Address.ports(door).include?(port) }
        return if ours.empty?

        computer = Computer.read(program)
        ours.each { |name, port| take_back(program, name, port, door) unless answers_nobody?(computer, name) }
      end

      private
        def kept = Brain::Extensions.phone_way("tailscale")

        # `off` names the port, and the one path that is Brain's when he put another beside it.
        def take_back(program, name, port, door)
          only = "--set-path=/" if Served.read(program).shared?(name, port)
          failure = nil
          begin
            program.call("serve", "--https=#{port}", *only, "off", seconds: Program.patience[:write])
          rescue Program::Failed => failed
            failure = failed
          end
          raise failure || Program::Failed.new(:unread) if Served.read(program).leads?(name, port, door)
        end

        # Under a name the computer no longer has, the address leads nowhere, and Tailscale's program takes back only those of the name it has now.
        def answers_nobody?(computer, name) = computer.state == :running && computer.name.present? && computer.name != name

        def refuse(why)
          raise Brain::Extensions::PhoneWayRefused.new(problem(why)), cause: nil
        end

        def problem(why)
          why = :unread unless I18n.exists?("tailscale.problems.#{why}")
          words = I18n.t(why, scope: "tailscale.problems")
          { step: OF_THE_ADDRESS.include?(why) ? "address" : "way", closes: CLOSES.include?(why), **words.slice(:title, :text, :hint, :again), open: leads(why, words[:open]) }.compact
        end

        def leads(why, label)
          if IN_THE_WINDOW.include?(why)
            window? ? { label: I18n.t("tailscale.open_window"), program: true } : { label:, url: WITHOUT_ONE[Brain::Extensions.platform] }
          elsif label && LEADS.key?(why)
            { label:, url: LEADS.fetch(why) }
          end
        end

        def window?
          Program.find.window?
        rescue Program::Failed
          false
        end

        def accept(name) = { title: I18n.t("tailscale.accept.title"), text: I18n.t("tailscale.accept.text"), what: name, label: I18n.t("tailscale.accept.label") }

        # Before it is on, what he should know of Tailscale, once; while it is on, what may surprise him.
        def notices(now)
          about = now.kept ? [ { text: I18n.t("tailscale.notices.first_time") } ] : [ { text: I18n.t("tailscale.notices.one_vpn") }, { text: I18n.t("tailscale.notices.plan"), open: { label: I18n.t("tailscale.notices.prices"), url: PRICES } } ]
          about << { text: I18n.t("tailscale.notices.ends", day: now.ends_on), open: { label: I18n.t("tailscale.notices.sign_in"), url: MACHINES } } if now.ends_on
          about
        end
    end
  end
end
