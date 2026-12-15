module Brain
  module Extensions
    # The planning tree as an extension reaches it (spec/11 §5.1, `reads: [planning.read]`): a node by any form of its
    # code, as a frozen Node, and the one way an extension grows the tree, behind the Core's structural gate (D-04,
    # ADR-0003 class 3). Every level writes its PlanChange, a deliverable's too, so the owner's approval is on record
    # wherever an opportunity is promoted (Brain 2's `opportunity promote`).
    module Planning
      LEVELS = %w[ goal project deliverable ].freeze

      # A node of the plan: its code, its level, its title, and the codes of the goal and the project it sits in.
      Node = Data.define(:code, :level, :title, :goal, :project)

      extend self

      def node(code)
        if (code = ::Codes.parse(code)) && (record = record_of(code))
          node_of(record)
        end
      end

      # Adds a node at `level` under its parent (nothing for a goal, a goal for a project, a project for a deliverable),
      # in the caller's transaction. `why` is a new goal's; `owner`, a new project's.
      def add(level, title:, under: nil, why: nil, owner: nil, reason: nil, evidence: nil)
        node_of(
          case level.to_s
          when "goal" then ::Goal.add(title:, why:, reason:, evidence:)
          when "project" then ::Goal.find_node(under).add_project(title:, owner:, reason:, evidence:)
          when "deliverable" then ::Project.find_node(under).plan_deliverable(title:, reason:, evidence:)
          else raise ArgumentError, "unknown plan level: #{level.inspect}"
          end
        )
      end

      private
        def record_of(code)
          case ::Codes.split(code).first
          when "GOAL" then ::Goal.find_by(code:)
          when "PROJ" then ::Project.find_by(code:)
          when ::Codes::DELIVERABLE_SEQUENCE then ::Deliverable.find_by(code:)
          end
        end

        def node_of(record)
          case record
          when ::Goal then Node.new(code: record.code, level: "goal", title: record.title, goal: record.code, project: nil)
          when ::Project then Node.new(code: record.code, level: "project", title: record.title, goal: record.goal.code, project: record.code)
          when ::Deliverable
            Node.new(code: record.code, level: "deliverable", title: record.title, goal: record.project.goal.code, project: record.project.code)
          end
        end
    end
  end
end
