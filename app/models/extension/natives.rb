# Native local extensions, as the owner and the updater see them (N-06, spec/11 §8): what `<data>/extensions-dev/` holds,
# what is on, what failed and why, and the moves that change it. The code itself loads only at a start of Brain
# (Brain::NativeExtensions); here are the checks before a start, and the rows after one.
#
# Two records say whether a native extension is on: its row (what the owner sees, with its events) and the boot file,
# Brain::NativeExtensions::State (what the next start loads). The process decides: after each start `sync_now` brings the
# rows in line with what really loaded, and the file in line with the rows. A move that puts code in writes the row
# first and the file after it; a move that takes code out writes the file first and the row after it. Either way a
# crash between the two leaves a row on whose code will not load, which the next start turns off, saying why: never a
# file that loads code the rows say is off.
#
# Across an update (spec/11 §8 steps 1–6): `prepare_update` saves each one's state and pre-checks it on the new release
# in a throwaway process, then empties the boot file's `on`, so the new version comes up on the Core alone and its health
# and switch-back judge the Core only. Once that update has ended and the Core is sound, `restore_now` turns them back on
# one by one, one per job, each with its load check, its migrations (after the Core's, rolled back whole when one
# fails) and its smoke check; one that fails stays off by itself, with its state, its data and its error. The update's
# pre-check counts only on the version it checked: after a switch back, the old version checks each one itself. Then
# Brain starts again once, to load the ones that passed.
module Extension::Natives
  # A native extension as the Modo desenvolvedor screen shows it: `hosts` are those it asks Brain to reach, and `network` where his
  # yes to them stands: once its code is loaded, or while he has given something that is kept (Extension::Network).
  Native = Data.define(:name, :title, :version, :requires_brain, :on, :running, :problem, :error, :hosts, :network) do
    def refused? = problem.present?
  end

  # The check of one extension: `mode` and name, and the release to check it on. Tests replace it.
  mattr_accessor :checker, default: ->(mode, name, release: Rails.root) { Brain::NativeExtensions.check(mode, name, release:) }

  # How long `restore_now` waits, in all, for the update to end before it leaves the extensions for the next start.
  RESTORE_PATIENCE = 2.hours

  class << self
    def folder = Brain::NativeExtensions.folder

    def state = Brain::NativeExtensions.state

    # The extensions whose code runs in this process now: while any does, the guarantees are suspended.
    def running = Brain::NativeExtensions.running

    # Every native extension the folder holds or a row remembers, by name.
    def list
      found = folder.extensions.index_by(&:name)
      rows = Extension.native.index_by(&:name)
      failed = state.failed
      on = Extension.on.pluck(:name)

      (found.keys | rows.keys).sort.map do |name|
        manifest, problem = manifest_of(found[name])
        Native.new(name:, title: manifest&.title.presence || name, version: manifest&.version || rows[name]&.version,
          requires_brain: manifest&.requires_brain, on: rows.key?(name) && on.include?(name), running: running.include?(name),
          problem: found[name] ? problem : "missing", error: rows[name]&.last_error.presence || words(failed[name]),
          hosts: rows[name]&.network_hosts.presence || manifest&.egress.to_a.sort, network: rows[name]&.network_state)
      end
    end

    # An extension's name as its manifest says it, one whose code is not loaded too.
    def title_of(name)
      (Brain::Extensions.registry.manifest(name) || manifest_of(folder.find(name)).first)&.title.presence || name
    end

    # The manifest in the folder of one, whatever is wrong with the rest of it, on or off; nil when it cannot be read, or is another's.
    def needs_of(name) = manifest_of(folder.find(name)).first&.then { it if it.name == name }

    # The rows whose last check or start failed, for Saúde, while developer mode is on: with it off there is nothing the
    # owner could try again.
    def failures
      return [] unless Preference.current.developer_mode

      Extension.native.where.not(last_error: [ nil, "" ]).order(:name).to_a
    end

    # Turns one on, the owner's act, in person (the system's when it turns them back on after an update): its code runs inside
    # Brain with all it can do, so not even an agent relaying him does it. It takes developer mode on, the folder sound and
    # the check passed. Its row and its events first, the boot file after, then Brain starts again to load it. A check that
    # fails keeps it off and says why. One name is checked by one move at a time: another one already checking it refuses this
    # one, so its migrations never run twice at once.
    def turn_on(name, prov: nil, source: nil)
      refuse_unless_owner("extension_enabled")
      raise Brain::Extensions::Refused.new(:native_developer_mode, field: "name", extension: name.to_s) unless Preference.current.developer_mode

      manifest = sound_manifest(name.to_s)
      if Brain::Extensions.registry.manifest(manifest.name) && running.exclude?(manifest.name)
        raise Brain::Extensions::Refused.new(:name_taken, field: "name", extension: manifest.name)
      end

      row = Brain::NativeExtensions.exclusively(manifest.name) do
        Extension.native_row_for!(manifest).tap do |row|
          raise Brain::Extensions::Refused.new(:name_taken, field: "name", extension: manifest.name) unless row.native?

          result = checker.call("enable", manifest.name)
          unless result.ok?
            row.fail_native(words("reason" => result.reason, "detail" => result.detail))
            raise Brain::Extensions::Refused.new(:native_check_failed, field: "name", extension: manifest.name, why: words("reason" => result.reason, "detail" => result.detail))
          end

          load_now(row, manifest, prov:, source:)
        end
      end
      Brain::NativeExtensions.restart
      row.reload
    rescue Brain::NativeExtensions::Busy
      raise Brain::Extensions::Refused.new(:native_busy, field: "name", extension: name.to_s)
    end

    # Turns one off, open to every presence like any extension's switch (R15), with whatever native needs it. The boot file
    # first, then the rows; its pages and commands leave this process at once, and Brain starts again so its code leaves
    # memory too, once nothing would be cut when it was not him who pressed it (restart_waits?). The undo of turning it on is this too.
    def turn_off(name, prov: nil, source: nil)
      row = Extension.native.find_by!(name: name.to_s)
      going, awaited = going_off_with(row), leaving?
      write_file { it["on"] -= going }
      row.turn_off_native(prov:, source:)
      ActiveRecord.after_all_transactions_commit { unload(going, awaited:) }
      row.reload
    end

    # Developer mode went off: every native extension goes off with it, a pending restore is dropped, and nothing native
    # loads at the next start. The boot file first, then the rows.
    def turn_off_all(prov: nil, source: nil)
      names, awaited = state.read["on"] | running, leaving?
      write_file { it.merge!("developer_mode" => false, "on" => [], "restore" => nil) }
      Extension.native.switched_on.find_each { it.turn_off_native(prov:, source:) }
      ActiveRecord.after_all_transactions_commit { unload(names, awaited:) }
    end

    # Developer mode came on: the boot file may load native extensions again (none is on yet).
    def developer_mode_on
      ActiveRecord.after_all_transactions_commit { write_file { it["developer_mode"] = true } }
    end

    # After a start: the rows follow what loaded, and the boot file follows the rows. A row on whose code did not load
    # goes off with the reason the start recorded. A name the file loads whose row is off or gone leaves the file, and
    # when its code ran Brain starts again so it leaves memory; so does a start that left a half-defined engine behind
    # (NativeExtensions.stray), once. The extensions an update saved are left to `restore_now`.
    def sync_now
      as_system do
        # The boot file follows developer mode as the owner last set it, should a crash have come between the two.
        if state.read["developer_mode"] != Preference.current.developer_mode
          state.update { it["developer_mode"] = Preference.current.developer_mode }
        end
        current = state.read
        pending = current.dig("restore", "names").to_a + current.dig("restore", "passed").to_a

        Extension.native.switched_on.where.not(name: Brain::NativeExtensions.loaded + pending).find_each do |row|
          row.fail_native(words(current["failed"][row.name] || { "reason" => current["developer_mode"] ? "not_loaded" : "developer_mode_off" }))
        end
        current["failed"].each do |name, failure|
          Extension.native.off.find_by(name:)&.fail_native(words(failure))
        end
        dropped = drop_what_is_off
        state.update { it["failed"] = {} } if current["failed"].any?
        Brain::NativeExtensions.restart if (running & dropped).any? || current["failed"].values.any? { it["stray"] }
      end
    end

    # Step 1 and 2 of an update, in the app, once the new release is unpacked: each native extension's state saved in the
    # job (on or off, its settings, the API it asks for), each one that is on loaded by a throwaway process of the new
    # release with an empty data folder and Ruby's sockets closed, and the boot file emptied so the next start is the Core alone. Nothing here
    # stops the update: an extension that fails the pre-check is named on Atualização and stays off.
    # The boot file is emptied whether or not a row is on: whatever it lists, the new version comes up on the Core alone.
    def prepare_update(job, release)
      on = Extension.native.on.order(:name).to_a
      if on.any?
        saved = on.map { { "name" => it.name, "on" => true, "settings" => it.saved_state, "api" => manifest_of(folder.find(it.name)).first&.requires_brain } }
        precheck = on.to_h { |row| [ row.name, checker.call("load", row.name, release:).to_h ] }
        job.update { it["native"] = { "saved" => saved, "precheck" => precheck } }
      end
      core_alone(job, on)
    rescue StandardError => error
      Rails.logger.warn("native extensions: the update's pre-check could not run: #{error.class} #{Brain::Commands::Logged.place(error)}")
      core_alone(job, on.to_a)
    end

    # Once a restore is told (Backup::Restore::Beside): the boot file as the rows of the Brain that is live have it. The program that
    # switched left `on` empty, so none of their code has run; they come back as after an update, one by one, each with its
    # check and the migrations a copy of an older day lacks, and Brain starts again once, if there is any.
    def follow_rows(id)
      developer_mode = Preference.current.developer_mode
      names = developer_mode ? Extension.native.on.order(:name).pluck(:name) : []
      state.update { it.merge!("developer_mode" => developer_mode, "on" => [], "restore" => ({ "id" => id, "names" => names, "passed" => [] } if names.any?)) }
    end

    # Steps 3 to 6 after an update, once it has ended and the Core is sound: turns the saved extensions back on one by
    # one, one each call, so a job lasts one check. Answers :waiting while the update still runs, the Core is not
    # sound or the restart would cut something, :more while some are left to check, :done otherwise.
    def restore_now
      current = state.read
      return :done unless (restore = current["restore"])
      return drop_restore(restore["names"], "developer_mode_off") unless current["developer_mode"] && Preference.current.developer_mode
      return :waiting if Update.job.running? || Update.job.unsettled? || !Update.sound?

      if (name = restore["names"].first)
        passed = as_system { restore_one(name, prechecks_for(restore)) }
        written = state.update do |latest|
          if latest.dig("restore", "id") == restore["id"]
            latest["restore"]["names"] -= [ name ]
            latest["restore"]["passed"] |= [ name ] if passed
          end
        end
        restore = written["restore"]
        return :more if restore.nil? || restore["names"].any?
      end

      return :waiting if restore["passed"].any? && something_at_work?

      state.update { it.merge!("restore" => nil, "on" => (it["on"] | restore["passed"])) }
      if restore["passed"].any?
        Brain::NativeExtensions.restart
        Brain::NativeExtensions.leaving = true
      end
      :done
    end

    # What the restart that loads an extension would cut: a run some process has (a copy and an import are runs), a file of the
    # owner's on its way into Brain or back, or an update or a restore, whose first halves are jobs of this server and no runs.
    def something_at_work?
      Run.where(id: Run::Lock.ids).any? { Run::Lock.held?(it) } || Brain::Updater::Restore::Moves.new(Backup::Restore.data_dir).under_way? ||
        Update.job.running? || Update.job.unsettled? || Backup::Restore.under_way?
    end

    # Whether a restart asked for now waits (Extension::NativeUnloadJob): he may press it over his own job, and an agent or a
    # run with nobody present never cuts one.
    def restart_waits? = Current.voice != "owner" && something_at_work?

    # The code that went off while something was at work leaves memory: Brain starts again, or :waiting while that would still cut
    # something. One turned on again meanwhile stays.
    def leave_memory
      if !leaving? then :done
      elsif something_at_work? then :waiting
      else
        Brain::NativeExtensions.restart
        :done
      end
    end

    private
      # Between a restore's switch and its being told the file is still for the Brain it may go back to (follow_rows).
      def write_file(&) = (state.update(&) unless Backup::Restore.arrived?(Backup::Restore.job.read))

      def manifest_of(found)
        return [ nil, nil ] unless found

        [ Brain::Extensions::Manifest.load(found.dir.join(Brain::NativeExtensions::Folder::MANIFEST)), found.problem ]
      rescue Brain::Extensions::Refused, SystemCallError
        [ nil, found.problem || "manifest_invalid" ]
      end

      def sound_manifest(name)
        found = folder.find(name) || raise(Brain::Extensions::Refused.new(:native_missing, field: "name", extension: name))
        if found.problem
          raise Brain::Extensions::Refused.new(:native_refused, field: "name", extension: name, why: I18n.t(found.problem, scope: "native_extensions.problems"))
        end

        manifest = manifest_of(found).first || raise(Brain::Extensions::Refused.new(:native_refused, field: "name", extension: name,
          why: I18n.t("manifest_invalid", scope: "native_extensions.problems")))
        raise Brain::Extensions::Refused.new(:folder_mismatch, field: "name", extension: name) unless manifest.name == name

        manifest
      end

      # The row on, with its events, then the boot file.
      def load_now(row, manifest, prov:, source:)
        row.turn_on_native(manifest, prov:, source:)
        write_file do |current|
          current["on"] |= [ row.name ]
          current["failed"].delete(row.name)
        end
      end

      # The natives that go off with this one: whatever needs it, when its code is loaded (Extension::Native#turn_off_native).
      def going_off_with(row)
        names = row.manifest ? Extension.resolver.shutdown(row.name, on: Extension.on.pluck(:name)) : [ row.name ]
        Extension.native.where(name: names).pluck(:name) | [ row.name ]
      end

      # Whether code a start loaded is still in memory after going off.
      def leaving? = (Brain::NativeExtensions.required - state.read["on"]).any?

      # Once the file no longer lists them: their pages and commands leave this process, and Brain starts again when their
      # code ran in it. The look that comes later is one for all of them: `awaited` when another that went off left it.
      def unload(names, awaited:)
        names.each { Brain::Extensions.registry.forget(it) if Brain::Extensions.registry.manifest(it) }
        return if (running & names).none?

        if !restart_waits? then Brain::NativeExtensions.restart
        elsif !awaited then Extension::NativeUnloadJob.look_later
        end
      end

      # Takes out of the boot file every name whose row is off or gone, judged under the file's lock; answers them.
      def drop_what_is_off
        return [] if (state.read["on"] - Extension.native.on.pluck(:name)).none?

        dropped = []
        state.update do |current|
          dropped = current["on"] - Extension.native.on.pluck(:name)
          current["on"] -= dropped
        end
        dropped
      end

      def core_alone(job, on)
        state.update do |current|
          current["restore"] = { "id" => job.read&.dig("id").to_s, "names" => on.map(&:name), "passed" => [] } if on.any?
          current["on"] = []
        end
      end

      # The update's pre-check judges a native only on the version it checked, once that is the version running: after a
      # switch back, the old version checks each one itself.
      def prechecks_for(restore)
        job = Update.job.read
        return {} unless job && job["id"] == restore["id"] && job.dig("plan", "version") == Update.installed_version

        job.dig("native", "precheck").to_h
      end

      # Whether one saved extension passed, and comes back on at the next start.
      def restore_one(name, prechecked)
        row = Extension.native.find_by(name:) or return false

        failure = prechecked[name].then { it if it && it["ok"] == false } || check_failure(name)
        if failure
          row.fail_native(words(failure))
          false
        else
          row.update!(last_error: nil) if row.last_error
          true
        end
      end

      def check_failure(name)
        found = folder.find(name)
        return { "reason" => found ? found.problem : "missing" } unless found&.ok?

        result = Brain::NativeExtensions.exclusively(name, wait: true) { checker.call("enable", name) }
        result.to_h unless result.ok?
      end

      def drop_restore(names, reason)
        as_system { Extension.native.where(name: names).find_each { it.fail_native(words("reason" => reason)) } }
        state.update { it["restore"] = nil }
        :done
      end

      # A failure in the owner's words: why, in PT-BR, and the developer's own detail after it.
      def words(failure)
        return nil unless failure

        reason, detail = failure.values_at("reason", "detail").map(&:to_s)
        detail = Brain::NativeExtensions.retold(detail) if reason == Brain::NativeExtensions::REGISTER_FAILED
        reason, detail = detail, "" if reason == "refused" && I18n.exists?("native_extensions.problems.#{detail}")
        why = I18n.t(reason, scope: "native_extensions.reasons",
          default: I18n.t(reason, scope: "native_extensions.problems", default: I18n.t("native_extensions.reasons.unknown")))
        detail.present? ? I18n.t("native_extensions.reasons.with_detail", why:, detail:) : why
      end

      def refuse_unless_owner(action)
        case Current.voice
        when "owner", "system" then nil
        when "relay" then raise Brain::Error::ForbiddenPresence, I18n.t("native_extensions.refusals.relay", action:)
        when "unattended", nil then raise Brain::Error::ForbiddenPresence, I18n.t("native_extensions.refusals.unattended", action:)
        else raise Brain::Error::GateRequired, I18n.t("native_extensions.refusals.agent", action:)
        end
      end

      def as_system(&)
        Current.presence ? yield : Current.set(presence: "system", &)
      end
  end
end
