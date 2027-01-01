# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # A Credential's value is write-only (ADR-0004). Listed here, it is filtered before the model is ever loaded.
  "credential.value",
  # The usage record's token counts (P5-09b) are counts, not secrets: matched whole, so `token` alone stays
  # filtered and the ledger's rows read as they were written.
  /\Ainput_tokens\z/, /\Aoutput_tokens\z/,
  # brain_query's statement (P4-04a): the agent's SQL may quote the owner's words in a literal, and it is never a
  # fact Brain records — the log needs none of it. Matched whole, so only a parameter named sql goes.
  /\Asql\z/,
  # A key he pastes (`credential[secret]`), the group of it whole: one sent as `credential=` itself is in no `secret`.
  /(?:\A|\[|%5B)credential(?:\z|[\[\]]|%5[BD])/i,
  # The address, the key and the test's proof of a memory server that is not Brain's (P5-14), the group of them whole.
  /(?:\A|\[|%5B)memory_server(?:\z|[\[\]]|%5[BD])/i,
  # The launcher's one-time sign-in code (spec/01 §8), matched whole so other codes (TASK-0146) stay in the log.
  /\Acode\z/,
  # The digests of a phone's pairing code and of its session (P8-13), as an access token's is by `token`.
  /\A(?:code|session)_digest\z/,
  # An /ask conversation's text (P-14: a deleted conversation leaves no copy, the log included): the question in a
  # request, an MCP call's nested params and an SQL bind, the answer and the titles, and ⌘K's typed text (`q`), which
  # Perguntar ao Brain carries; a GET's query is filtered in its "Started" line too. Matched whole, so `question_id`
  # stays; a task's `title` and any search's `q` are filtered too, which costs the log nothing it needs (ADR-0015).
  # A relay's `quote` is the owner's question in his own words, on /mcp and on the request it dispatches, so it is
  # filtered whole as well (every relayed quote, whatever the command: the events keep the ones they need), not least
  # because an owner handing over a key nearly always says it (M-05).
  /\Aquestion\z/, /\Aanswer\z/, /\A(?:previous_)?title\z/, /\Aq\z/, /\Aquote\z/,
  # The Memória screen's recall test (P5-10a): the owner's question rides `pergunta` on its GET, the log's "Started"
  # line included, as `question` does for the command.
  /\Apergunta\z/,
  # A coding agent's prompt as its recall hook hands it (P5-06): the owner's words to the agent, with the folder it
  # ran in and the transcript it was reading, which are the machine's paths. Matched whole, like the rest.
  /\Aprompt\z/, /\Acwd\z/, /\Atranscript_path\z/,
  # Who the owner says he is, in the setup (P8-04a): his name, how he is called, role and e-mail, the group of them whole.
  /\Aintroduction\z/,
  # What he writes of his work there, and the documents he gives, by name (P8-04b).
  /\Aanswers\z/,
  # The goals, projects and deliverables he types there, the whole tree of them (P8-04h).
  /\Atree\z/,
  # What he describes there, or the file he gives, by name, for his agent to draft them from (P8-04i).
  /\Aplan_request\z/,
  # The short names he gives his sources there, and the folders of his repositories, which are the machine's paths (P8-04d).
  /\Asource_choices\z/,
  # The folder of his Brain 2, a path of this computer (P9-01b).
  /\Abrain2_folder\z/,
  # The folder his exports go to, the general one's (P6-08) and a goal's: a path of this computer.
  /(?:\A|\[|%5B)export_folder(?:\z|[\[\]]|%5[BD])/i,
  # The folder or the address he installs an extension from, a path of this computer (P7-06b).
  /\Aextension_source\z/,
  # What the agent reads in a source, in his words (P4-13d): a person's name, a search of his. Matched whole, so a command
  # whose `target` is a record's code loses it from the log too, which its events keep.
  /\Atarget\z/,
  # Who an agent asks for (`people.resolve`), the people a task, a project or a document is given, and who took a decision:
  # a name, or an e-mail, which `email` keeps out of the log everywhere else. An address typed by hand may name them
  # `who[]` or `person[who]`, which the "Started" line keeps as it was typed, even when the call is refused. The refusal
  # that quotes one is kept out by refusals_out_of_the_log.rb.
  /(?:\A|\[|%5B)(?:who|owner|people|decided_by)(?:\z|[\[\]]|%5[BD])/i,
  # The files and folders the owner drops (P3-12), by their paths on his machine. An address typed by hand has them under
  # the whole name, `document[paths][]`, which the "Started" line keeps as it was typed.
  /(?:\A|\[|%5B)paths(?:\z|[\[\]]|%5[BD])/i
]
