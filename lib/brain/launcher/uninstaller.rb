# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require "securerandom"
require_relative "instance"
require_relative "icon"
require_relative "service"
require_relative "start_link"

module Brain
  module Launcher
    # Desinstalar (spec/08 §9; Configurações › Instância): takes off the machine what script/install put there, each item
    # only when the owner ticked it, and only what carries Brain 3's mark, so Brain 2's names and another program's stay:
    #
    # - `service`: the login service, unregistered and stopped, and before it the address by which the installed window starts
    #   Brain (StartLink): a press during the removal would bring it back;
    # - `icon`: Brain 3.app, the brain3.desktop entry, or the Windows shortcut;
    # - `command`: ~/.local/bin/brain3, and ~/.local/bin/brain when it is Brain 3's;
    # - `versions`: the app folder, with every version and `current`.
    #
    # Another data folder's Brain may be on this machine too, with the one icon and command, the one service from before each
    # folder had its own (Instance#label), or running from the same app folder: what is its own, or may be, stays (`staying`). While the service's file cannot be read nothing is removed at
    # all (`blocked?`): the system may start this Brain again over data that were deleted. Installing again writes that file.
    #
    # The data folder stays, unless the owner also asked to delete it and typed its name (`confirms?`). Removing the
    # versions or the data takes the service too: a service left behind would start a Brain with nothing to run.
    #
    # It starts only from the ticket Instância's page writes for the owner (Uninstall): there is no CLI verb or MCP tool
    # for it, so no agent starts one. Plain Ruby, no Rails: this file runs as its own program after the page answered,
    # detached from the Brain it stops.
    class Uninstaller
      Error = Class.new(StandardError)

      ITEMS = %w[ service icon command versions ].freeze

      # The Windows shortcut goes only when it is Brain 3's (its description is the mark Icon gave it).
      REMOVE_SHORTCUT = <<~PS1
        $ErrorActionPreference = 'Stop'
        $desktop = [Environment]::GetFolderPath('Desktop')
        $path = Join-Path $desktop ($env:BRAIN3_NAME + '.lnk')
        if (Test-Path -LiteralPath $path) {
          $shell = New-Object -ComObject WScript.Shell
          if ($shell.CreateShortcut($path).Description -eq $env:BRAIN3_MARK) { Remove-Item -LiteralPath $path }
        }
      PS1

      # Seconds given to a start already on its way: Brain answers by then, since its page asked for this.
      START_WAIT = 5

      # The owner's request, one-time, his alone (0600) and good for TICKET_TTL seconds.
      TICKET = "tmp/uninstall-ticket.json"
      TICKET_TTL = 120

      def self.ticket_path(instance) = instance.data_dir.join(TICKET)

      # Written by the page for the owner, read once by the detached run (take_ticket).
      def self.write_ticket(instance, items:, confirmation:, now: Time.now)
        path = ticket_path(instance)
        path.dirname.mkpath
        draft = path.sub_ext(".#{SecureRandom.hex(4)}.partial")
        File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(JSON.generate(items:, confirmation:, at: now.to_i)) }
        File.rename(draft, path)
      end

      # Whether `typed` names the data folder: its own name, exactly, with no more than spaces around it.
      def self.confirms?(typed, data_dir)
        name = Pathname(data_dir).basename.to_s
        !name.empty? && typed.to_s.strip == name
      end

      # The items that stay whatever is ticked, each with why: it is another data folder's (:other), or whose it is cannot be
      # read (:unreadable). The versions go only when the service and the command are this folder's or nobody's, and nothing
      # else says that another Brain runs from the app folder (Instance#app_shared?).
      def self.staying(instance)
        service, command = [ instance.login_service, instance.command_owner ].map { it if %i[ other unreadable ].include?(it) }
        { "service" => service, "icon" => command, "command" => command, "versions" => service || command || (:other if instance.app_shared?) }.compact
      end

      def self.blocked?(instance) = instance.login_service == :unreadable

      def initialize(instance, runner:)
        @instance = instance
        @runner = runner
      end

      # The detached run: the ticket, read and deleted, then the removal it asks for, once the page has answered.
      def call_from_ticket(wait: 2)
        ticket = take_ticket
        sleep wait
        call(**ticket)
      end

      # Reads the ticket and deletes it; raises when there is none, or it is not the owner's alone, or it is stale.
      def take_ticket(now: Time.now)
        path = self.class.ticket_path(@instance)
        raise Error, "nenhum pedido de desinstalação vindo da tela Instância" unless path.file? && !path.symlink?

        stat = path.stat
        ticket = begin
          JSON.parse(path.read)
        rescue JSON::ParserError
          {}
        ensure
          path.delete
        end
        unless stat.owned? && stat.mode.nobits?(0o077) && (now.to_i - ticket["at"].to_i).between?(0, TICKET_TTL)
          raise Error, "o pedido de desinstalação não vale mais: peça de novo na tela Instância"
        end

        { items: Array(ticket["items"]), confirmation: ticket["confirmation"] }
      end

      # Removes what was asked and answers what went, in the order it went. `confirmation` is what the owner typed to
      # delete the data folder; nil keeps it.
      def call(items:, confirmation: nil)
        items = ITEMS & items.map(&:to_s)
        delete_data = !confirmation.nil?
        check!(items, delete_data, confirmation)

        # Asked before anything goes: the service's file, which says whose it is, is the first to go.
        staying = self.class.staying(@instance)
        StartLink.new(@instance, runner: @runner).unregister if items.include?("service")
        service.alone(wait: START_WAIT) { remove(items, staying, delete_data) }
      end

      def check!(items, delete_data, confirmation)
        raise Error, "o arquivo do serviço de login não pode ser lido: instale o Brain de novo, que refaz esse arquivo, e tente outra vez" if self.class.blocked?(@instance) || service.untold?
        raise Error, "nada a remover" if items.empty? && !delete_data
        raise Error, "remover as versões ou apagar os dados também remove o serviço" if (items.include?("versions") || delete_data) && !items.include?("service")
        raise Error, "o nome digitado não é o da pasta de dados" if delete_data && !self.class.confirms?(confirmation, @instance.data_dir)
        raise Error, "a pasta de dados não é uma que o Brain apague" if delete_data && !deletable?(@instance.data_dir)
        raise Error, "a pasta de dados não tem o master.key e as credenciais do Brain: não é uma que ele apague" if delete_data && !brain_data?(@instance.data_dir)
        raise Error, "a pasta das versões não é uma que o Brain apague" if items.include?("versions") && !deletable?(@instance.app_dir)
      end

      private
        def remove(items, staying, delete_data)
          stop_detached if items.include?("service") && staying["service"]
          items -= staying.keys

          removed = []
          removed << "service" if items.include?("service") && remove_service
          removed << "icon" if items.include?("icon") && remove_icon
          removed << "command" if items.include?("command") && remove_commands
          removed << "data" if delete_data && remove_data
          removed << "versions" if items.include?("versions") && remove_versions
          removed
        end

        # Every file that names this folder, not only the one it goes by: one left would open Brain at login over data that are
        # gone. The files go first, so a stop that also ends this process leaves nothing to start Brain again.
        def remove_service
          labels = [ @instance.label, *@instance.held_labels ].uniq
          if @instance.macos?
            labels.each { FileUtils.rm_f(@instance.launchd_plist(it)) }
            labels.each { @runner.run("launchctl", "bootout", "gui/#{Process.uid}/#{it}", timeout: 30) }
          else
            labels.each do |label|
              @runner.run("systemctl", "--user", "disable", "#{label}.service", timeout: 30)
              FileUtils.rm_f(@instance.systemd_unit(label))
            end
            @runner.run("systemctl", "--user", "daemon-reload", timeout: 30)
            labels.each { @runner.run("systemctl", "--user", "stop", "#{it}.service", timeout: 30) }
          end
          stop_detached
          true
        end

        # A Brain started without a service manager (or by the icon there) is stopped through its pid file, as the
        # launcher's own stop does (#286): only Brain's Puma is signalled, and the files go only once it has stopped or
        # the bounded wait is over. The service file is gone by now, so nothing starts it again.
        def stop_detached = service.stop_recorded

        def service = Service.new(@instance, runner: @runner, up: -> { false })

        def remove_icon
          icon = Icon.new(@instance, runner: @runner)
          case @instance.os
          when :macos
            bundle = icon.app_bundle
            ours = @runner.run("plutil", "-extract", "CFBundleIdentifier", "raw", "-o", "-", bundle.join("Contents/Info.plist"), timeout: 3)
            return false unless bundle.exist? && ours.ok? && ours.out.strip == Icon::BUNDLE_ID

            FileUtils.rm_rf(bundle)
            true
          when :wsl
            @runner.run("powershell.exe", "-NoProfile", "-NonInteractive", "-Command", "-", stdin: REMOVE_SHORTCUT,
              env: { "BRAIN3_NAME" => Instance::NAME, "BRAIN3_MARK" => Icon::SHORTCUT_DESCRIPTION,
                "WSLENV" => [ @instance.env["WSLENV"], "BRAIN3_NAME", "BRAIN3_MARK" ].compact.reject(&:empty?).join(":") }, timeout: 60).ok?
          else
            entry = icon.desktop_entry
            return false unless entry.file? && entry.read.include?(Icon::DESKTOP_MARK)

            entry.delete
            true
          end
        end

        def remove_commands
          [ Instance::COMMAND, "brain" ].map { @instance.home.join(".local/bin", it) }.select { @instance.command_owner(it) == :ours }.each(&:delete).any?
        end

        def remove_data
          FileUtils.rm_rf(@instance.data_dir)
          true
        end

        def remove_versions
          app = @instance.app_dir
          return false unless app.join("versions").directory? || app.join("current").symlink?

          FileUtils.rm_rf(app)
          true
        end

        # A data folder holds the instance's own key and credentials (ADR-0004, Brain::InstanceCredentials): a BRAIN_DATA_DIR
        # that names some other folder, ~/Documents for one, has neither, and is never removed.
        def brain_data?(dir)
          %w[ master.key credentials.yml.enc ].all? { Pathname(dir).join(it).file? }
        end

        # Never the root, the home folder, a folder above it, or one right under the root.
        def deletable?(dir)
          dir = Pathname(dir).expand_path
          home = @instance.home.expand_path
          !dir.root? && dir != home && !home.to_s.start_with?("#{dir}/") && dir.each_filename.count >= 2
        end
    end
  end
end

# The detached run Uninstall starts: `ruby lib/brain/launcher/uninstaller.rb [seconds to wait]`, with the ticket.
if $PROGRAM_NAME == __FILE__
  require_relative "runner"

  begin
    uninstaller = Brain::Launcher::Uninstaller.new(Brain::Launcher::Instance.new, runner: Brain::Launcher::Runner.new)
    puts "removido: #{uninstaller.call_from_ticket(wait: Integer(ARGV.fetch(0, "2"), 10)).join(" ")}"
  rescue Brain::Launcher::Uninstaller::Error, SystemCallError, ArgumentError => error
    warn error.message
    exit 1
  end
end
