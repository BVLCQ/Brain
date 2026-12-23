# Every view with a control that acts, and what is done where a text somebody else wrote stands beside one (#72): he must be
# able to tell it from Brain's words before he presses. A new view goes into one of the two lists: `MARKED`, and
# OnePressTest puts a hostile text through it, or `PLAIN`, with the reason it needs no mark.
module OnePress
  MARKED = %w[
    configurations/access_tokens/_list configurations/agent_authorizations/new configurations/developer_modes/_native configurations/extensions/_switch
    configurations/extensions/activations/new configurations/extensions/deactivations/new configurations/profiles/show configurations/sources/show
    gates/_dialog opportunities/pages/_ice progress_declarations/_declared proposals/show questions/show reviews/_actions tasks/show
  ].freeze
  # Read in the browser or by a test of their own, not by OnePressTest's pages.
  ELSEWHERE = {
    "configurations/developer_modes/_native" => "an extension of his own folder: its title and its error, DeveloperModePageTest",
    "configurations/extensions/_switch" => "beside the card, which marks what an extension that is not Brain's says of itself",
    "configurations/extensions/activations/new" => "ExtensionsSettingsTest", "configurations/extensions/deactivations/new" => "ExtensionsSettingsTest",
    "gates/_dialog" => "GatesTest, through every gate"
  }.freeze

  PLAIN = {
    "only Brain's words, his own, or a word of a list are beside it" => %w[
      command_probes/index configurations/access_tokens/_form configurations/agents/_detail configurations/agents/_other configurations/appearance/show
      configurations/backup/_settings_form configurations/backup/show configurations/connections/show configurations/developer_modes/show
      configurations/extensions/_fix configurations/health/_native_actions configurations/health/_support_bundle_button configurations/health/show
      configurations/memory/show configurations/number_keys/index configurations/repositories/show configurations/routines/_auto_sync
      configurations/routines/show configurations/uninstalls/_gate configurations/update/show conversations/_panel documents/_drop_zone
      extension_pages/off layouts/shell/_jump layouts/shell/_sidebar styleguides/sections/_job
    ],
    "it opens the gate's dialog, which marks everything, or a form he sends himself" => %w[
      configurations/doors/show forms/_dialog goals/_actions planning/_project_actions processes/pages/_process reviews/_row_action reviews/index tasks/_board
    ],
    "a title alone where a title goes, and the act takes nothing from it: he does it, and Desfazer takes it back" => %w[
      conversations/_sessions conversations/_thread documents/_drop_report documents/_inbox documents/_reveal documents/show planning/_deliverable_actions processes/pages/_fields tasks/_card
    ],
    "Brain's sentence, each value of it on one line, squished and cut short; Desfazer has an undo itself" => %w[
      activities/_entry activities/done_alone/show layouts/shell/_toast_items
    ],
    "Brain's sentence about its own job, and the act runs the same job again" => %w[ runs/_run ]
  }.freeze
end
