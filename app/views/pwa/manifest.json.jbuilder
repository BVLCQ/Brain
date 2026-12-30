# The installable app's manifest (Q-12, spec/08 §3): named Brain 3 until the switch and Brain after it (B-10, Brain::AppName),
# with Brain 2's icon (public/icon.png, also the apple-touch-icon Safari reads), a window of its own and the root as its
# start. No colours: the window follows the theme the pages carry. It names itself among its related apps, by its whole
# address: so a page may ask Chrome and Edge whether it is installed. The browser knows an installed app by its `id`: that,
# the start and the scope never change, or he would have a second one.
json.id "/"
json.name app_name
json.short_name app_name
json.description t(request.env.key?(PhonePortGuard::VISIT) ? "pwa.phone_description" : "pwa.description")
json.lang "pt-BR"
json.icons [ { src: "/icon.png", type: "image/png", sizes: "512x512" } ]
json.start_url "/"
json.scope "/"
json.display "standalone"
json.related_applications [ { platform: "webapp", url: pwa_manifest_url(format: :json), id: root_url } ]
