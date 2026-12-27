# The folder of this computer one goal's exports go to (C-09, P6-04; ADR-0029 items 26 to 28), or none, for the general one
# (Preference#change_export_folder). His choice in person, as that one is: no command takes a folder, and no agent names one.
# Nothing moves with a change: what was exported stays where it is, with its undo.
module Goal::Exportable
  extend ActiveSupport::Concern

  included do
    # Beside the goal's other changes: neither side stands in the way of undoing the other.
    acts :export_folder_changed, as: :owner_act, beside: true,
      undo: ->(event, prov: nil, source: nil, **) { arrange_export_folder(event.particulars["folder_before"], prov:, source:) }
  end

  class_methods do
    # The goal whose own folder is this one, however its address is written.
    def with_export_folder(folder)
      where.not(export_folder: nil).find { Export::Folder.at(it.export_folder).same?(Export::Folder.at(folder)) }
    end
  end

  # The folder as he typed it, judged on the disk; nothing typed, or the general one's address, is the general one again.
  def change_export_folder(text, prov: nil, source: nil)
    refuse_unless_in_person
    arrange_export_folder(own_folder(Export::Folder.choose(text), text), prov:, source:)
  end

  private
    def own_folder(folder, text)
      return if text.blank? || Export::Folder.at(Export::Defaults.current.folder).same?(folder)

      folder.stored || raise(Export::Refused.new(:folder_brains))
    end

    # A folder already judged; an undo puts back the one before even when it is gone now, and the next export says so.
    def arrange_export_folder(folder, prov:, source:)
      refuse_unless_in_person

      transaction do
        refuse_taken(folder) if folder
        if folder != export_folder
          before = export_folder
          update!(export_folder: folder)
          track_event :export_folder_changed, prov:, source:, particulars: { folder_before: before, folder_after: folder }
        end
      end
    end

    # Both goals' files would have the same names there (brain-goal.md).
    def refuse_taken(folder)
      other = Goal.where.not(id:).with_export_folder(folder)
      raise Export::Refused.new(:folder_taken, code: other.code) if other
    end

    def refuse_unless_in_person
      return if Current.voice == "owner"

      raise Brain::Error::ForbiddenPresence, I18n.t("preferences.refusals.export_folder_in_person", action: "goal_export_folder_changed")
    end
end
