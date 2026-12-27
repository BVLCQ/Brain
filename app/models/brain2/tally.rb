# What a Brain 2 instance comes to beside what is here once it was imported, kind by kind (spec/09 §3): the check report's own
# count, worked out again from the ledger, the plan and the config, so an importer that lost something is told and never
# believed. `[ read, here ]` for each. A kind an import writes and this does not count fails test/import/tally_test.rb.
class Brain2::Tally
  MODELS = -> { { "goals" => Goal, "projects" => Project, "deliverables" => Deliverable, "people" => Person, "areas" => Area, "tasks" => Task, "decisions" => Decision,
    "wins" => Win, "proposals" => Proposal, "questions" => Question, "artifacts" => Artifact, "progress" => ProgressDeclaration, "plan_changes" => PlanChange,
    "doc_links" => DocLink, "sources" => Source, "shifts" => Shift, "profile" => Profile } }
  # Counted with the files, each of them told apart (Brain2::Import::Report).
  FILES = -> { [ Original ] }

  class << self
    def kinds = MODELS.call.keys + Links::MODELS.call.keys + importers.map(&:extension)

    def tables = [ *MODELS.call.values, *Links::MODELS.call.values.flatten, *FILES.call, *importers.flat_map { models_of(it) } ].map(&:table_name)

    def importers = Brain::Extensions.registry.entries(:import_entry)

    def models_of(importer)
      Brain::Extensions.registry.entries(:record_type).select { it.extension == importer.extension }.map { it.attributes[:model].constantize }
    end
  end

  def initialize(records, plan:, plan_log:, settings:, left:)
    @records, @plan, @plan_log, @settings, @left = records, plan, plan_log, settings, left
    @fold = Brain2::Fold.new(records)
  end

  def to_h = { "records" => records, "open" => open }

  private
    def records
      MODELS.call.to_h { |kind, model| [ kind, beside(read[kind], model) ] }.merge(Links.new(@fold).to_h, of_extensions)
    end

    # By their codes where they have one, so another record in its place is not taken for it.
    def beside(read, model)
      read.is_a?(Array) ? [ read.size, (read.uniq & model.pluck(model.column_names.include?("code") ? :code : :slug)).size ] : [ read, model.count ]
    end

    def read
      @read ||= begin
        goals = Array(@plan["goals"])
        projects = goals.flat_map { it["projects"] }

        { "goals" => goals.pluck("code"), "projects" => projects.pluck("code") + aside("project_outside_goal"),
          "deliverables" => projects.flat_map { it["deliverables"].pluck("code") } + aside("deliverable_without_project"),
          "people" => @fold.people.keys | @fold.merged.keys | [ @settings.dig("owner", "id") ].compact_blank, "areas" => @fold.areas.keys, "tasks" => @fold.actions.keys,
          "decisions" => @fold.decisions.keys, "wins" => @fold.deliveries.keys, "proposals" => @fold.proposals.keys, "questions" => @fold.questions.keys,
          "artifacts" => @fold.artifacts.size, "progress" => @fold.progress.size,
          "plan_changes" => @fold.plan_changes.size + Brain2::Writer.only_in_log(@plan_log, @fold.plan_changes).size, "doc_links" => @fold.doc_links.size,
          "sources" => Array(@settings["sources"]).size + Array(@settings["skipped_sources"]).size, "shifts" => Array(@settings["shifts"]).size, "profile" => 1 }
      end
    end

    # What the plan has outside its place: read, and not here.
    def aside(rule) = @left.select { it["rule"] == rule }.pluck("record")

    # Every record an extension's importer was handed, by the code its events name.
    def of_extensions
      self.class.importers.to_h do |importer|
        codes = @records.select { importer.attributes[:types].include?(it.type) }.map { Brain2::Fold.code(it.id) }.uniq
        here = self.class.models_of(importer).flat_map { it.where(code: codes).pluck(:code) }

        [ importer.extension, [ codes.size, here.size ] ]
      end.reject { |_, (read, _)| read.zero? }
    end

    def open
      read = @fold.actions.values.select { it["status"].in?(Task::OPEN_STATUSES) }.map { it["list"] }.tally
      here = Task.active.group(:list).count

      (read.keys | here.keys).sort.to_h { [ it, [ read[it].to_i, here[it].to_i ] ] }
        .merge("proposals" => [ @fold.proposals.values.count { it["status"] == "aberta" }, Proposal.pending.count ],
          "questions" => [ @fold.questions.values.count { it["status"] == "aberta" }, Question.pending.count ])
    end
end
