# What a source reads (P4-13a, G-03, spec/07 §7): the channel, folder, project, mailbox or search the agent reads, in one
# line of the owner's own words ("canal expansao-demo"). The picks draw it as one field: "O quê" on Fontes (`cfg-fontes` C)
# and "O que ler" in the wizard (`wz-conectores` D). `key` stays the short name a snapshot is kept under. Null is a source
# that never said, which every row is today. Nothing reads or writes the column until P4-13d, whose model holds its length
# and its characters.
class AddTargetToSources < ActiveRecord::Migration[8.1]
  def change
    add_column :sources, :target, :string
  end
end
