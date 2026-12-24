module Brain
  module Extensions
    # The repositories the owner follows on Repositórios, as the `git_repos` extension reads and fetches them (G-04,
    # spec/07 §7, P4-07). The Core keeps them until the model moves into the extension (spec/02 §7); until then the
    # extension reaches them only here: it lists them, asks whether a folder git names is one Brain never reads, and
    # records what a fetch brought, through the Core's own method and only inside its own command (R5).
    module Repositories
      # The extension whose repositories they are (spec/02 §7).
      OWNER = "git_repos"

      # A repository as the extension reads it: its id, its folder's name (what a screen shows, L-07), its folder and the
      # last commit Brain saw on its branch.
      Repository = Data.define(:id, :name, :path, :last_commit_seen)

      class << self
        # Every repository followed, by its folder. Only git_repos lists them.
        def all
          refuse_unless_owner
          ::Repository.order(:path).map { Repository.new(id: it.id, name: it.name, path: it.path, last_commit_seen: it.last_commit_seen) }
        end

        # Why Brain never reads a repository whose work tree or git folder is `path` (the home, the disk's root, Brain's
        # own folders, the machine's own or the home's hidden ones), in plain words that never name the folder; nil when
        # it may. The folder is read through its links first, so a link never hides where it leads. Only git_repos asks.
        def forbidden(path)
          refuse_unless_owner
          folder = Pathname(path.to_s).expand_path
          ::Repository.forbidden_why(folder.exist? ? folder.realpath : folder)
        end

        # Records a fetch's news on repository `id` (Repository#record_fetch): the branch's new tip, the snapshot's code,
        # and the new commits when the read started at the last commit seen. Only the owner's extension does, inside a
        # command of its own. After them, the watcher reads the commits the default branch brought and acts on the codes
        # they cite (G-07, P4-09 part B): one repository's refused change fails it alone, never the fetch.
        def fetched(id, commit:, branch:, snapshot:, full:, commits: [], more: false, default: false)
          command = ::Current.command.to_s
          unless ::Current.acting_extension == OWNER && command.start_with?("#{OWNER}.")
            raise Refused.new(:record_not_owned, field: "command", extension: ::Current.acting_extension.to_s.presence || I18n.t("extensions.core"),
              owner: OWNER, command:)
          end

          ::Repository.find(id).record_fetch(commit:, branch:, snapshot:, full:, commits:, more:, default:).tap do |event|
            ::Watchers::Commits.watch(event) if event
          end
          nil
        end

        private
          def refuse_unless_owner
            unless ::Current.acting_extension == OWNER
              raise Refused.new(:repositories_owner, field: "extension",
                extension: ::Current.acting_extension.to_s.presence || I18n.t("extensions.core"), owner: OWNER)
            end
          end
      end
    end
  end
end
