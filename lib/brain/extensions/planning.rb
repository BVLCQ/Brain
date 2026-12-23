module Brain
  module Extensions
    # The planning tree as an extension reaches it (spec/11 §5.1, `reads: [planning.read]`): a node by any form of its
    # code, as a frozen Node, or many at once, and the one way an extension grows the tree, behind the Core's structural
    # gate (D-04, ADR-0003 class 3). Every level writes its PlanChange, a deliverable's too, so the owner's approval is
    # on record wherever an opportunity is promoted (Brain 2's `opportunity promote`).
    module Planning
      LEVELS = %w[ goal project deliverable ].freeze
      # What a node of each level reads beyond its own row: the codes of the goal and the project it sits in.
      PARENTS = { "Goal" => [], "Project" => :goal, "Deliverable" => { project: :goal } }.freeze

      # A node of the plan: its code, its level, its title, its status (a deliverable's is its state), and the codes of the
      # goal and the project it sits in.
      Node = Data.define(:code, :level, :title, :status, :goal, :project)

      extend self

      def node(code)
        if (code = ::Codes.parse(code)) && (record = record_of(code))
          node_of(record)
        end
      end

      # The nodes of many codes, each under the code as it was asked for (any form), in one query per level, however
      # many codes: what a page that names the goal of every row reads. A code no node holds is left out.
      def nodes(codes)
        asked = Array(codes).compact_blank.uniq.index_with { ::Codes.parse(it) }.compact
        found = asked.values.uniq.group_by { model_of(it) }.except(nil)
          .flat_map { |model, level_codes| model.eager_load(PARENTS.fetch(model.name)).where(code: level_codes).to_a }
          .to_h { [ it.code, node_of(it) ] }

        asked.transform_values { found[it] }.compact
      end

      # Adds a node at `level` under its parent (nothing for a goal, a goal for a project, a project for a deliverable),
      # in the caller's transaction. `why` is a new goal's; `owner`, a new project's.
      #
      # Inside a served command the Core's structural gate is asked, and keeps, the caller's voice and words, as the
      # command's own gate admitted them (P3-11b): `PlanChange.gate` refuses an agent alone and an unattended run as it
      # would a Core write, and the `PlanChange` keeps the owner's approval. The nodes' own events still name the
      # extension as their actor (R7), with the caller's presence and provenance; outside a served command nothing is
      # lent.
      def add(level, title:, under: nil, why: nil, owner: nil, reason: nil, evidence: nil)
        caller = ::Brain::Extensions.command_caller
        grown = -> do
          node_of(
            case level.to_s
            when "goal" then ::Goal.add(title:, why:, reason:, evidence:)
            when "project" then ::Goal.find_node(under).add_project(title:, owner:, reason:, evidence:)
            when "deliverable" then ::Project.find_node(under).plan_deliverable(title:, reason:, evidence:)
            else raise ArgumentError, "unknown plan level: #{level.inspect}"
            end
          )
        end

        caller ? ::Current.set(lent_voice: caller.fetch(:voice), quote: caller.fetch(:quote), &grown) : grown.call
      end

      private
        def record_of(code)
          model_of(code)&.find_by(code:)
        end

        def model_of(code)
          case ::Codes.split(code).first
          when "GOAL" then ::Goal
          when "PROJ" then ::Project
          when ::Codes::DELIVERABLE_SEQUENCE then ::Deliverable
          end
        end

        def node_of(record)
          case record
          when ::Goal then Node.new(code: record.code, level: "goal", title: record.title, status: record.status, goal: record.code, project: nil)
          when ::Project then Node.new(code: record.code, level: "project", title: record.title, status: record.status, goal: record.goal.code, project: record.code)
          when ::Deliverable
            Node.new(code: record.code, level: "deliverable", title: record.title, status: record.state, goal: record.project.goal.code,
              project: record.project.code)
          end
        end
    end
  end
end
