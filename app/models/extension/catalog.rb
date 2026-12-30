# The public catalog of extensions, as Brain reads it (N-04, R15, spec/11 §9, ADR-0030 items 41 to 44): the list of those the
# catalog removed, which turns them off here, and the index of those it has, which the store shows (P7-06).
#
# It is read once a day and only while an extension that is not Brain's, nor native, is switched on, or while one he has is off
# because the list names it, which only the next list can lift. With neither there is nothing to ask, and nothing leaves (R4).
#
# What the catalog answers is data from outside. A list read whole and well formed takes the place of the last one; anything else
# changes nothing, and Saúde says so. The last good list goes on ruling: it is kept beside the update's state, out of the databases,
# so a restore does not take it back.
module Extension::Catalog
  PURPOSE = "extensions.catalog"
  # Whose word the switch's event has.
  SAID_BY = "catálogo de extensões"

  EVERY = 1.day
  # After a look that failed.
  AGAIN = 3.hours
  # How old the last good list may be before a catalog that does not answer is a warning: a computer spends days with no network.
  OLD = 3.days

  # What the catalog may take, in bytes and in seconds.
  MAX_LIST_BYTES = 512.kilobytes
  MAX_INDEX_BYTES = 5.megabytes

  # An answer that is not what the catalog's files are.
  class Unreadable < StandardError; end

  FAILURES = [ Outbound::Refused, Outbound::TooLarge, Outbound::Overdue, Unreadable, *Outbound::NETWORK_ERRORS ].freeze

  class << self
    def wanted? = !Rails.configuration.x.demo && (distributed.exists? || (packages.pluck(:name) & removals.keys).any?)

    # What the schedule does every few minutes (Extension::CatalogJob), and Auto-sync's round: Brain's own step, whoever started it.
    # The last list is held first, with no network: whatever put a removed extension back on, it goes off again. Answers the names
    # that went off.
    def tick
      Current.set(presence: "system") { turn_off_removed + (wanted? && due? ? look : []) }
    end

    # The store's press (P7-06): both files now, whatever the day, by him alone. What the list turns off goes off as at any look, by the
    # catalog's word. Answers the names that went off; `error` says what was not read.
    def read_now
      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.install_owner") unless Current.voice == "owner"

      Demo.refuse_inside
      look
    end

    # What the catalog has of a name this moment, for his press that is about to bring it in: with either file unread, or the name removed or not there,
    # nothing comes. The block has the names that went off with the reading, whatever comes of it.
    def entry_now(name)
      read_now.then { |off| yield off if block_given? }
      raise Brain::Extensions::Refused.new(:install_unread, field: "name", extension: name) if error

      refuse_listed(name)
      entry(name) || raise(Brain::Extensions::Refused.new(:install_unlisted, field: "name", extension: name))
    end

    # Of these extensions, those the last good list removed, each with the catalog's reason, or nil when it gave none that can be
    # shown. Never an official, which leaves by a release of Brain's, nor a native, which nobody distributes.
    def removed_among(names)
      listed = removals.slice(*names)
      listed.any? ? listed.slice(*(Brain::Extensions.registry.packages.keys | packages.pluck(:name)) - Extension.native.pluck(:name)) : {}
    end

    # One that is listed goes on for nobody, by whatever way: his switch, a chain, an undo (N-05: no setting relaxes R15).
    def refuse_removed(chain)
      name, reason = removed_among(chain).first
      raise Brain::Extensions::Refused.new(:catalog_removed, field: "name", extension: name, words: words(reason)) if name
    end

    # Of these events, each of an extension that went off, those whose undo would bring back a listed one: it, or what it needs
    # today, whatever turned it off then.
    def holding_off(events)
      names = Brain::Extensions.registry.manifests.map(&:name)
      resolver = Extension.resolver if (listed = removed_among(names).keys).any?
      held = listed.flat_map { resolver.leaving_with(it, on: names) }
      events.select { it.particulars["extension"].in?(held) }
    end

    # `on` is one that is on all the same: turning it off failed, and is tried again at the next tick.
    def words(reason, on: false)
      return I18n.t(on ? "removed_on_silent" : "removed_silent", scope: "extensions.catalog") unless reason

      I18n.t(on ? "removed_on" : "removed", scope: "extensions.catalog", why: reason)
    end

    # When the last good list was read, and the key of why the last look failed, if it did (health.checks.catalog).
    def read_at = time(state.read["checked_at"])
    def error = state.read["error"]

    # What the index has, as it was last read (Index), but for what the list has removed since.
    def entries = removals.then { |removed| Array(index.read["entries"]).reject { removed.key?(it["name"]) } }
    def entry(name) = entries.find { it["name"] == name }
    def index_read_at = time(index.read["read_at"])

    # A name on the list is installed by nobody, whether or not he had it.
    def refuse_listed(name)
      raise Brain::Extensions::Refused.new(:install_removed, field: "name", extension: name, words: words(removals[name])) if removals.key?(name)
    end

    private
      def packages = Extension.where(kind: "declarative")

      # By his switch, not by what is loaded: a package that this start left out would come back listed.
      def distributed = packages.switched_on

      def state = Update::State.new(Update.directory.join("extensions-removed.json"))
      def index = Update::State.new(Update.directory.join("extensions-catalog.json"))
      def removals = state.read["removed"].then { it.is_a?(Hash) ? it : {} }

      # A day after both files were read, or some hours after one of them was not.
      def due?
        key, wait = error ? [ "attempted_at", AGAIN ] : [ "checked_at", EVERY ]
        !time(state.read[key])&.between?(wait.ago, Time.current)
      end

      # The list first, by itself: nothing about the index keeps an extension from going off.
      def look
        read_list ? Current.set(presence: "system") { turn_off_removed }.tap { read_index } : []
      end

      def read_list
        removed = RemovedList.parse(Source.fetch("main/removed.yaml", limit: MAX_LIST_BYTES))
        state.write("checked_at" => now, "removed" => removed)
        true
      rescue *FAILURES => error
        failed(error)
        false
      end

      def read_index
        index.write("read_at" => now, "entries" => Index.parse(Source.fetch("index/index.json", limit: MAX_INDEX_BYTES)))
      rescue *FAILURES => error
        Rails.logger.info("extensions catalog: the index was not read: #{error.class}")
        state.write(state.read.merge("attempted_at" => now, "error" => "index"))
      end

      def failed(error)
        Rails.logger.info("extensions catalog: the list was not read: #{error.class}")
        state.write(state.read.merge("attempted_at" => now, "error" => key_of(error)))
      end

      def key_of(error)
        case error
        when Outbound::Refused then "refused"
        when *Outbound::NETWORK_ERRORS then "offline"
        else "unreadable"
        end
      end

      # Each by itself: one that fails keeps no other on, and is tried again at the next tick.
      def turn_off_removed
        removed = removals
        (distributed.pluck(:name) & removed.keys).select do |name|
          distributed.find_by(name:)&.turn_off(source: SAID_BY, removed: { by: removed[name] ? "catalog" : "catalog_silent", why: removed[name] }.compact)
        rescue StandardError => error
          Rails.error.report(error, handled: true, context: { extension: name })
          Rails.logger.error("extensions catalog: #{name} was removed and did not turn off: #{error.class}")
          false
        end
      end

      def now = Time.current.utc.iso8601

      def time(text)
        Time.iso8601(text) if text.is_a?(String)
      rescue ArgumentError
        nil
      end
  end
end
