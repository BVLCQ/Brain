# Writes the Core's records from a Brain 2 instance (spec/09 §1), once, into a fresh database: people, areas, the plan
# from goals.md, the RAW files as originals in Active Storage, the artifacts, tasks, decisions, wins, proposals,
# questions, declared progress, plan changes, the profile, the shifts and the sources. It is the one-time importer
# that ADR-0001 §6 lets write rows outside the domain verbs: Brain 2's history is not replayed through them, it is
# kept whole as `v2_<type>` events (Brain2::History), and the rows are the state Brain 2's fold reached
# (Brain2::Fold). Codes are Brain 2's own (C-04); each sequence continues after the highest. Where Brain 3 holds a
# rule Brain 2 did not, the row follows Brain 3 and the writer notes it in `adjusted`, for the check report.
class Brain2::Writer
  CODE = /\b(?:GOAL-\d+|PROJ-\d+(?:\.\d+)?|G\d+|P\d+(?:\.\d+)?)\b/

  attr_reader :missing, :repeated

  # Called with each file's key before the file is written, by whoever has to find the files again after a crash
  # (Brain2::Import::Journal).
  thread_mattr_accessor :journal

  # `left` is what the importer read and found no place for, each `{ "record", "rule" }`: the first of what the report adjusted.
  def initialize(records, plan:, plan_log:, profile:, settings:, originals:, left: [])
    @fold = Brain2::Fold.new(records)
    @plan, @plan_log, @profile, @settings, @files = plan, plan_log, profile, settings, originals
    @left, @missing, @repeated = left + @fold.passed_over.map { { "record" => it, "rule" => "event_id_unread" } }, [], []
    @people, @originals, @artifacts, @tasks = {}, {}, {}, {}
  end

  def write
    self.class.forget
    adjusted.concat(@left)
    write_people
    write_areas
    write_plan
    write_originals
    write_artifacts
    write_tasks
    write_notes
    write_decisions
    write_wins
    write_proposals
    write_questions
    write_progress
    write_plan_changes
    write_settings
    summary
  end

  class << self
    # Doc links name processes and opportunities, so they are written after the extensions' records. Brain 2 kept one
    # source for a record's watched links of one kind (`playbook-proc-0003`), pointed at the newest of them, so that one is
    # tied to it; an older one is tied to its document's own source when Fontes has it, and is read by none otherwise, as
    # it was there.
    def write_doc_links(records)
      links = Brain2::Fold.new(records.select { it.type.to_s.start_with?("doc.") }).doc_links.values
      newest = links.select { it["watch"] }.index_by { watched_key_of(it) }

      links.each do |link|
        keys = [ (watched_key_of(link) if newest[watched_key_of(link)].equal?(link)), DocLink::Ref.drive_id(link["ref"]) ].compact if link["watch"]
        DocLink.create!(target_code: link["target"], kind: link["kind"], ref: link["ref"], title: link["title"].presence, watch: link["watch"],
          watched_source: keys&.filter_map { Source.find_by(kind: Source::WATCHED_KIND, key: it) }&.first, linked_on: link["date"] || Current.today)
      end
    end

    def watched_key_of(link)
      "#{link["kind"]}-#{link["target"].downcase}"
    end

    # Brain 2 names a source by its vault path, RAW or PROCESSED; Brain names it by the original's code (E-17).
    def source_of(value)
      sources[path_key(value)] || value.presence
    end

    # The lines of PLANNING/log.md that no plan.changed event records, as `[ day, text ]`.
    def only_in_log(plan_log, plan_changes)
      logged = plan_changes.filter_map { [ it["date"]&.iso8601, it["diff"].to_s ] if it["diff"].present? }
      plan_log.map { it.split(/\s*·\s*/, 2) }.reject { |day, text| logged.any? { |on, diff| on == day && text.to_s.include?(diff) } }
    end

    # What did not come as it was, each `{ "record", "rule" }`: this import's, an extension's importer's included.
    def adjusted
      ActiveSupport::IsolatedExecutionState[:brain2_adjusted] ||= []
    end

    def adjust(record, rule, **details)
      adjusted << { "record" => record.to_s, "rule" => rule, **details.transform_keys(&:to_s) }
      nil
    end

    # A value that does not read: nil, with its record and the field named.
    def unread(record, field, rule: "value_unread")
      field = I18n.t(field, scope: "imports.fields") if field.is_a?(Symbol)
      named = { "record" => "#{record}: #{field}", "rule" => rule }
      adjusted << named unless adjusted.include?(named)
      nil
    end

    # A path in one Unicode form: a Mac may have written "pão" in two characters on the disk and in one in the ledger.
    def path_key(path)
      path.is_a?(String) && path.valid_encoding? && path.encoding == Encoding::UTF_8 ? path.unicode_normalize(:nfc) : path
    end

    # The vault paths this import copied, RAW files and their artifacts, each with its original's code.
    def sources
      ActiveSupport::IsolatedExecutionState[:brain2_sources] ||= {}
    end

    # The files this import copied, so a failed import can take them back out of Active Storage.
    def uploaded
      ActiveSupport::IsolatedExecutionState[:brain2_uploaded] ||= []
    end

    def forget
      sources.clear
      uploaded.clear
      adjusted.clear
    end
  end

  private
    def summary
      { "people" => Person.count, "originals" => Original.count, "artifacts" => Artifact.count, "tasks" => Task.count, "adjusted" => adjusted,
        "missing" => missing, "repeated" => repeated }
    end

    delegate :adjusted, :adjust, :unread, to: :class

    # `value` as the block reads it, or blank and named.
    def read(record, field, value)
      yield(value) || unread(record, field) if value.present?
    end

    # What a record cites, found; one Brain 2 does not have either is named and left out.
    def cited(record, values)
      Array.wrap(values).compact_blank.uniq.filter_map { |value| yield(value) || adjust("#{record} → #{value}", "refs_unknown") }
    end

    # The owner (config [owner].id) is a person even when the ledger never added him.
    def write_people
      owner = @settings.dig("owner", "id")
      @fold.people[owner] ||= { "id" => owner, "name" => @settings.dig("owner", "name"), "aliases" => [] } if owner.present?

      @fold.people.each_value do |person|
        @people[person["id"]] = Person.create!(slug: person["id"], name: person["name"], role: person["role"].presence,
          relation: person["relation"].presence, email: person["email"].presence, owner: person["id"] == owner)
        Array(person["aliases"]).compact_blank.uniq { Folding.fold(it) }.each { @people[person["id"]].aliases.create!(name: it) }
      end
      write_merged_people
    end

    # A merged person keeps a row that answers for the survivor (Person#survivor), so its old slug still resolves.
    def write_merged_people
      pending = @fold.merged.values
      while (person = pending.find { @people.key?(it["into"]) })
        pending.delete(person)
        @people[person["id"]] = Person.create!(slug: person["id"], name: person["name"], role: person["role"].presence,
          relation: person["relation"].presence, email: person["email"].presence, merged_into: @people.fetch(person["into"]))
        adjust("#{person["id"]} → #{person["into"]}", "person_merged") if person["said"]
      end
    end

    def person(slug)
      @people[slug]&.survivor
    end

    def write_areas
      @fold.areas.each_value do |area|
        unread(area["id"], :name) if area["name"].blank?
        Area.create!(slug: area["id"], name: area["name"].presence || area["id"], aliases: Area.clean_aliases(area["aliases"]),
          note: area["note"].presence)
      end
    end

    def write_plan
      Array(@plan["goals"]).each do |goal|
        next [ goal, *goal["projects"].flat_map { [ it, *it["deliverables"] ] } ].each { adjust(it["code"], "plan_duplicate") } if Goal.exists?(code: goal["code"])

        record = Goal.create!(code: goal["code"], title: goal["title"], status: goal["status"], horizon_on: goal["horizon_on"], why: goal["why"].presence)
        goal["projects"].each { write_project(record, it) }
      end
      Array(@plan["retired"]).each { IdSequence.claim(it) if Codes.split(it) }
    end

    def write_project(goal, project)
      return [ project, *project["deliverables"] ].each { adjust(it["code"], "plan_duplicate") } if Project.exists?(code: project["code"])

      record = goal.projects.create!(code: project["code"], title: project["title"], status: project["status"], owner: project_owner(project))
      project["deliverables"].each do |deliverable|
        if Codes.split(deliverable["code"])&.first != record.code || Deliverable.exists?(code: deliverable["code"])
          next adjust(deliverable["code"], "deliverable_outside_project", project: record.code)
        end

        record.deliverables.create!(code: deliverable["code"], title: deliverable["title"], due_on: deliverable["due_on"], weight: deliverable["weight"],
          state: deliverable["state"], done_on: (deliverable["done_on"] if deliverable["state"] == "feito"))
      end
    end

    # goals.md names the owner as he was typed: a slug, or any name the person answers to.
    def project_owner(project)
      person(project["owner"]) || (Person.resolve(project["owner"]) if project["owner"].present?)
    rescue Brain::Error::NotFound, Brain::Error::Ambiguous
      adjust(project["code"], "owner_unknown", owner: project["owner"])
      nil
    end

    # Each RAW file, copied into Active Storage as it is (ADR-0006): the type folder names the kind when Brain knows
    # it, the path the capture date, and an artifact written from it makes it processed. A file whose bytes another
    # already brought is the same original.
    def write_originals
      @read_by_brain2 = @fold.artifacts.each_value.to_set { key(it["raw"]) }

      @files.each do |file|
        sha256 = Digest::SHA256.file(file["file"]).hexdigest
        same = Original.find_by(sha256:)
        @repeated << file["path"] if same
        name_guessed(file) unless same
        @originals[key(file["path"])] = same || capture(file, sha256)
        self.class.sources[key(file["path"])] = @originals[key(file["path"])].code
      end
    end

    def key(path) = self.class.path_key(path)

    # What its place in RAW does not say in a way Brain reads.
    def name_guessed(file)
      adjust(file["path"], "original_day") unless file["captured_on"]
      adjust(file["path"], "original_kind") if file["type"] && !Original::Classifiable::KINDS.include?(file["type"])
    end

    # Filed as Brain 2 kept it (P-05): the RAW path's year, month and type folder make the key `<AAAA>/<MM>/<kind>/<name>`.
    def capture(file, sha256)
      kind = file["type"] if Original::Classifiable::KINDS.include?(file["type"])
      kind ||= Original.classify(file["filename"])
      captured_at = captured_at(file)
      stored_as = Original.browsable_key(filename: file["filename"], kind:, captured_at:, sha256:)
      # A file that is there already is somebody else's copy: undoing the import leaves it.
      unless File.exist?(ActiveStorage::Blob.service.path_for(stored_as))
        journal&.call(stored_as)
        self.class.uploaded << stored_as
      end

      blob = File.open(file["file"], "rb") do |io|
        ActiveStorage::Blob.create_and_upload!(io:, key: stored_as, filename: file["filename"], metadata: { "identified" => true, "analyzed" => true })
      end

      status = @read_by_brain2.include?(key(file["path"])) ? "processed" : "inbox"

      Original.create!(kind:, status:, captured_at:, sha256:, file: blob).tap do |original|
        original.track_event :captured, prov: "doc", source: file["path"], particulars: original.state
      end
    end

    # The capture day, from the RAW path or else the file's time, at noon in the machine's zone (B-14). It is stored in
    # UTC, so a day is read back from it in that zone too, never as the UTC date: at UTC+14 noon of the 1st is the 31st.
    def captured_at(file)
      day = file["captured_on"] ? Date.iso8601(file["captured_on"]) : File.mtime(file["file"]).in_time_zone(Current.zone).to_date
      day.in_time_zone(Current.zone) + 12.hours
    end

    def write_artifacts
      @fold.artifacts.each_value do |artifact|
        original = @originals[key(artifact["raw"])]
        next @missing << { "artifact" => artifact["id"], "raw" => artifact["raw"] } unless original
        next adjust(artifact["id"], "artifact_shares_original", original: original.code) if original.artifact

        adjust(artifact["id"], "artifact_link") if artifact["link"].present?
        @artifacts[artifact["id"]] = write_artifact(artifact, original)
        self.class.sources[key(artifact["id"])] = original.code
      end
    end

    # One that does not fit is refused by its path: a title is his.
    def write_artifact(artifact, original)
      deliverable = cited(artifact["id"], artifact["deliverable"]) { it if Deliverable.exists?(code: it) }.first
      projects = cited(artifact["id"], artifact["projects"]) { |project| (Codes.parse(project) || project).then { it if Project.exists?(code: it) } }
      projects |= [ deliverable && Codes.split(deliverable).first ].compact

      record = Artifact.create!(original:, kind: Artifact::KIND_SPELLINGS.fetch(artifact["kind"].to_s, artifact["kind"].to_s), title: artifact["title"],
        summary: artifact["summary"].presence, occurred_on: artifact["date"] || original.captured_at.in_time_zone(Current.zone).to_date, project_codes: projects,
        deliverable_code: deliverable, prov: artifact["prov"].presence, source: original.code)
      cited(artifact["id"], artifact["people"]) { person(it) }.uniq.each { record.artifact_people.create!(person: it) }
      record
    rescue ActiveRecord::RecordInvalid => invalid
      name = Brain2::Import.unfit_field(invalid.record)
      raise Brain::Extensions::Refused.new(:import_value_unknown, field: "ledger", record: artifact["id"], name:) if name
      raise Brain::Extensions::Refused.new(:import_record_unfit, field: "ledger", record: artifact["id"])
    end

    def source_of(value)
      self.class.source_of(value.to_s)
    end

    def write_tasks
      @fold.actions.values.sort_by { Codes.split(it["id"]).last }.each { @tasks[it["id"]] = write_task(it) }
      @fold.actions.each_value { link_task(@tasks.fetch(it["id"]), it) }
    end

    def write_task(action)
      owner = person(action["owner"]) || Person.owner.tap { adjust(action["id"], "owner_unknown", owner: action["owner"]) }
      list = action["list"]
      list = "waiting".tap { adjust(action["id"], "mine_is_the_owner", owner: owner.slug) } if list == "mine" && !owner.owner?
      unread(action["id"], :due) if @fold.due_unread.include?(action["id"])
      suggested = action["due_suggested"] && action["due"].present? && action["due_reason"].present?
      adjust(action["id"], "suggested_due_without_reason") if action["due_suggested"] && action["due"].present? && !suggested
      deliverable = cited(action["id"], action["deliverable"]) { Deliverable.find_by(code: it) }.first
      project = cited(action["id"], action["project"]) { Project.find_by(code: it) }.first
      adjust("#{action["id"]} → #{project.code}", "task_project") if deliverable && project && project != deliverable.project
      project = deliverable.project if deliverable

      task = Task.create!(code: action["id"], title: action["title"], owner:, list:, status: action["status"], priority: action["priority"],
        due_on: action["due"], due_suggested: suggested, due_reason: (action["due_reason"] if suggested),
        effort_minutes: read(action["id"], :effort, action["effort_min"]) { Brain2::Value.minutes(it) }, parked: action["parked"],
        drop_reason: (action["how"] if action["status"] == "descartada"), link: action["link"].presence, origin: action["origin"].presence,
        prov: action["prov"].presence, source: source_of(action["source"]), opened_on: action["opened"] || Current.today, project:, deliverable:)
      task.create_closure!(how: action["how"].presence || I18n.t("tasks.closure.default_how"), outcome: action["outcome"].presence,
        closed_on: action["closed"] || task.opened_on) if task.closed?
      cited(action["id"], action["people"]) { person(it) }.uniq.each { task.involvements.create!(person: it) }
      task
    end

    # The day and the provenance of each stay with its event; the note has the time it was written, which is its place among the others.
    def write_notes
      @fold.notes.each do |note|
        at = Brain2::Value.moment(note["date"], note["ts"])
        @tasks.fetch(note["task"]).notes.create!(body: note["body"], author: note["author"], created_at: at, updated_at: at)
      end
    end

    # Brain 2 keeps `blocked_by` and `unblocks` as two lists; Brain keeps the one relation both read.
    def link_task(task, action)
      cites = ->(field) { cited(action["id"], action[field]) { @tasks[it] } }
      adjust(task.code, "refs_itself") if action.values_at("duplicate_of", "blocked_by", "unblocks", "not_dup").flatten.include?(task.code)
      cites["duplicate_of"].excluding(task).each { task.update!(duplicate_of: it) }
      cites["blocked_by"].each { block(blocker: it, blocked: task) }
      cites["unblocks"].each { block(blocker: task, blocked: it) }
      cites["not_dup"].uniq.excluding(task).each do |other|
        task.duplicate_pairs.create!(other:, reason: I18n.t("tasks.duplicates.judged_on_open"))
      end
    end

    def block(blocker:, blocked:)
      TaskBlock.find_or_create_by!(blocker:, blocked:) unless blocker == blocked
    end

    def write_decisions
      decisions = @fold.decisions.values.sort_by { Codes.split(it["id"]).last }.to_h do |decision|
        record = Decision.create!(code: decision["id"], title: decision["title"], decided_on: decision["date"] || Current.today,
          context: decision["context"].presence, rationale: decision["rationale"].presence, project: cited(decision["id"], decision["project"]) { plan_project(it) }.first,
          prov: decision["prov"].presence, source: source_of(decision["source"]))
        cited(decision["id"], decision["decided_by"]) { person(it) }.uniq.each { record.deciders.create!(person: it) }
        [ decision["id"], record ]
      end

      @fold.decisions.each_value do |decision|
        cited(decision["id"], decision["supersedes"]) { decisions[it] }
        next unless decision["superseded"]

        by = cited(decision["id"], decision["superseded_by"]) { decisions[it] }.first
        decisions.fetch(decision["id"]).update!(superseded_by: by, superseded_on: decision["superseded_on"] || Current.today,
          supersede_reason: decision["supersede_reason"].presence)
      end
    end

    def plan_project(code)
      Project.find_by(code: Codes.parse(code.to_s)) || Deliverable.find_by(code: Codes.parse(code.to_s))&.project
    end

    def write_wins
      @fold.deliveries.each_value do |win|
        ref = ref_of(win["ref"])
        adjust(win["id"], "win_ref_unknown", ref: win["ref"]) if win["ref"].present? && !ref
        Win.create!(code: win["id"], title: win["title"], delivered_on: win["date"] || Current.today, ref:,
          result: win["result"].presence, evidence: win["evidence"].presence, impact: win["impact"].presence, prov: win["prov"].presence,
          source: source_of(win["source"]))
      end
    end

    def ref_of(code)
      case Codes.split(code.to_s)&.first
      when "TASK" then @tasks[Codes.parse(code)]
      when "PROJ" then Project.find_by(code: Codes.parse(code))
      when Codes::DELIVERABLE_SEQUENCE then Deliverable.find_by(code: Codes.parse(code))
      end
    end

    def write_proposals
      @fold.proposals.each_value do |proposal|
        target = @tasks[proposal["target"]]
        Proposal.create!(code: proposal["id"], kind: proposal["kind"], summary: proposal["summary"], target:,
          target_code: (proposal["target"].presence unless target), into: cited(proposal["id"], proposal["into"]) { @tasks[it] }.first, evidence: proposal["evidence"].presence,
          status: proposal["status"], reason: proposal["quote"].presence, issue_title: proposal["issue_title"].presence,
          issue_body: proposal["issue_body"].presence, proposed_on: proposal["date"] || Current.today, closed_on: proposal["closed"],
          prov: proposal["prov"].presence, source: source_of(proposal["source"]))
      end
    end

    def write_questions
      @fold.questions.each_value do |question|
        context = question["context"].map { Codes.parse(it.to_s) || it.to_s.strip }.compact_blank
        dedupe_key = Question.dedupe_key_for(question["text"], context)
        refuse_repeated(question, dedupe_key) if question["status"] == "aberta"
        Question.create!(code: question["id"], text: question["text"], kind: question["kind"], options: question["options"], context:,
          run: question["run"].presence, status: question["status"], answer: question["answer"].presence, free: question["free"],
          how: question["how"].presence, drop_reason: question["reason"].presence, dedupe_key:,
          asked_on: question["asked"] || Current.today, answered_on: question["answered"], prov: question["prov"].presence,
          source: source_of(question["source"]))
      end
    end

    # Brain keeps one open question of each: his answer to one would leave the other waiting.
    def refuse_repeated(question, dedupe_key)
      twin = Question.pending.find_by(dedupe_key:) or return

      raise Brain::Extensions::Refused.new(:import_question_repeated, field: "ledger", record: question["id"], other: twin.code)
    end

    def write_progress
      @fold.progress.each do |declared|
        node = Goal.find_by(code: declared["node"]) || Project.find_by(code: declared["node"])
        next adjust(declared["node"], "progress_node_unknown") unless node

        pct = Brain2::Value.percent(declared["pct"])
        next adjust(declared["node"], "progress_unread") unless pct

        node.progress_declarations.create!(pct:, note: declared["note"].presence,
          declared_on: declared["date"] || Current.today)
      end
    end

    # plan.changed events, then the lines of PLANNING/log.md no event records. A change names its node by the first
    # plan code in its text; one that names none stays in history only.
    def write_plan_changes
      @fold.plan_changes.each do |change|
        named = change["diff"].to_s.truncate(60)
        adjust(named, "plan_change_approval") if change["by"] == "agent" && change["approval"].blank?
        unread(named, :reason) if change["reason"].blank?
        plan_change(change["diff"].to_s, reason: change["reason"], evidence: change["evidence"], on: change["date"],
          relayed: change["by"] == "agent", quote: change["approval"])
      end

      self.class.only_in_log(@plan_log, @fold.plan_changes).each do |day, text|
        next adjust([ day, text ].compact.join(" · "), "plan_log_line") unless text.to_s.match?(CODE)

        on = Brain2::Value.date(day) || unread("#{day} · #{text}".truncate(60), :date, rule: "date_unread")
        plan_change(text, reason: text, on:, relayed: false, quote: nil)
      end
    end

    def plan_change(diff, reason:, on:, relayed:, quote:, evidence: nil)
      node = diff[CODE]
      return adjust(diff.truncate(60), "plan_change_without_node") unless node

      kind = diff.start_with?("+") ? "added" : (diff.start_with?("-") ? "removed" : "revised")
      PlanChange.create!(node_code: Codes.parse(node) || node, kind:, diff:, reason: reason.presence || diff, evidence: evidence.presence,
        approval_presence: relayed && quote.present? ? "agent" : "owner", approval_quote: quote.presence, changed_on: on || Current.today)
    end

    def write_settings
      owner = Person.find_by(owner: true)
      Profile.create!(name: owner&.name || @settings.dig("owner", "name"), role: owner&.role, email: owner&.email, about: @profile.presence)
      Array(@settings["shifts"]).each { Shift.create!(it.slice("weekday", "start_time", "end_time")) }
      turn_on_readers
      Array(@settings["sources"]).each { write_source(it) }
      Array(@settings["skipped_sources"]).each { adjust(it["key"], "source_incomplete") }
      write_routine
      write_backup
      write_opportunity_folder
    end

    # The hour of Brain 2's daily run is a time of Auto-sync's, which stays off until he turns it on (P9-02). What he chose here before
    # stays, of this and of the next two: what was saved, even when it is what a new Brain has.
    def write_routine
      time, mine = @settings.dig("routine", "time"), AutoSync::Settings.current
      return unless time
      return Preference.current.add_auto_sync_time(time) if Preference.current.auto_sync.empty?

      adjusted.reject! { it["rule"] == "auto_sync_off" }
      adjust("brain.toml: runner.schedule", "config_kept") unless mine.times == [ time ]
    end

    # The day and the number of the copies, where Backup offers them. The backup's door is his to open.
    def write_backup
      read, mine = @settings["backup"].to_h, Backup::Settings.current
      offered = read.select { |key, value| mine.state.merge(key => value).then { Backup::Settings.valid?(it) } }
      (read.keys - offered.keys).each { adjust("brain.toml: backup.#{it}", "config_left") }

      if Preference.current.export_defaults.key?(Backup::Settings::KEY)
        offered.each { |key, value| adjust("brain.toml: backup.#{key}", "config_kept") unless mine.state[key] == value }
      else Preference.current.arrange_backup(mine.state.merge(offered))
      end
    end

    # The folder of the opportunities in Drive waits in its door, which stays closed (P6-06 asks him to open it).
    def write_opportunity_folder
      folder = @settings["opportunity_folder"] or return
      door = DoorSetting.of(%w[ opportunity_drive ]).sole

      if door.persisted? then adjust("brain.toml: oppdrive.root", "config_kept") unless door.destinations == [ folder ]
      else door.update!(destinations: [ folder ])
      end
    end

    # The extensions that read what he had in Brain 2 come on with it (N-09, spec/09).
    def turn_on_readers
      Array(@settings["sources"]).filter_map { Source::Kind.find(it["kind"])&.extension }.uniq.each { Extension.turn_on(it, prov: "sistema") }
    end

    def write_source(source)
      return adjust(source["key"], "source_kind_unknown", kind: source["kind"]) unless Source.kinds.include?(source["kind"])

      record = Source.new(source.slice("kind", "key", "window", "enabled"))
      unless record.read_on_change? || readable_window?(record.window)
        adjust(source["key"], "source_window", window: source["window"])
        record.window = "1d"
      end
      record.window = nil if record.read_on_change?
      words = Brain2::SourceWords.new(source["fields"])
      record.target = words.line
      adjust(source["key"], "source_fields_left", fields: words.left) if words.left.any?
      # An agent would read more of it than he wanted.
      if words.narrowing_lost.any? && record.enabled
        adjust(source["key"], "source_switched_off", fields: words.narrowing_lost)
        record.enabled = false
      end
      record.save!
    end

    # Brain 2 takes any positive window; Brain reads one it understands, up to Source::LONGEST_WINDOW.
    def readable_window?(window)
      (match = Source::WINDOW.match(window.to_s)) && match[:count].to_i * Source::WINDOW_UNITS[match[:unit]] <= Source::LONGEST_WINDOW
    end
end
