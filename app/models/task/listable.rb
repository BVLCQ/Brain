# The lists (G-10; Brain 2's core._action_owner, R01-50…R01-58): `mine` is always the owner's; a task for someone else
# goes to `waiting` unless told otherwise. The rule runs one way: the owner may wait on or watch his own task, which
# is accepted with a warning (L-21).
module Task::Listable
  extend ActiveSupport::Concern

  LISTS = %w[ mine waiting watching ].freeze

  included do
    validates :list, inclusion: { in: LISTS }
    validate :mine_is_the_owner

    scope :mine, -> { where(list: "mine") }
  end

  class_methods do
    def list_for(owner, list)
      if list.nil?
        owner.owner? ? "mine" : "waiting"
      elsif list == "mine" && !owner.owner?
        raise refusal(:opened, :mine_is_yours, field: :list, me: Person.owner.slug, person: owner.slug)
      else
        list
      end
    end
  end

  def list_warnings
    if list.in?(%w[ waiting watching ]) && owner&.owner?
      [ I18n.t("tasks.warnings.list_owned_by_owner", list:) ]
    else
      []
    end
  end

  private
    # Moving to mine takes the owner along; handing a mine task to someone else needs the list to change with it.
    def owner_and_list_after(new_owner, new_list)
      if new_list == "mine"
        refuse_to(:updated, :mine_is_yours, field: :list, me: Person.owner.slug, person: new_owner.slug) if new_owner && !new_owner.owner?
        [ Person.owner, "mine" ]
      elsif new_list.nil? && list == "mine" && new_owner && !new_owner.owner?
        refuse_to(:updated, :hand_off_needs_list, field: :list, person: new_owner.slug)
      else
        [ new_owner || owner, new_list || list ]
      end
    end

    def mine_is_the_owner
      errors.add(:list, :mine_is_the_owner) if list == "mine" && owner && !owner.owner?
    end
end
