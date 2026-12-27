extends Node
## Gives the bots their brains (Claude via the Anthropic API) and their voice (text-to-speech).
##
## The API key is NOT stored in the repo. The GitHub build writes it into
## res://secrets/anthropic_key.txt from a GitHub secret called ANTHROPIC_API_KEY.
## With no key (or no internet) the bots still answer, using built-in canned lines.

const ENDPOINT := "https://api.anthropic.com/v1/messages"
const MODEL := "claude-haiku-5-5"       # fast + cheap; change here if you want another model
const KEY_PATH := "res://secrets/anthropic_key.txt"

# Voice picking: prefer an English voice that looks male, never one that says "female".
const MALE_HINTS := ["daniel", "alex", "fred", "david", "mark", "james", "george", "thomas",
    "oliver", "arthur", "rishi", "guy", "male", "-x-iol", "-x-iom", "-x-tpd", "-x-gbb",
    "-x-gbd", "-x-rjs", "-x-aub"]

var api_key := ""
var _voice_id := ""
var _voice_checked := false

func _ready() -> void:
    if FileAccess.file_exists(KEY_PATH):
        var f := FileAccess.open(KEY_PATH, FileAccess.READ)
        if f != null:
            api_key = f.get_as_text().strip_edges()
    if api_key == "":
        print("Bot chat: no API key - using canned replies")
    else:
        print("Bot chat: AI online (", MODEL, ")")

# ---- voice --------------------------------------------------------------------------------
func _pick_voice() -> String:
    if _voice_checked:
        return _voice_id
    _voice_checked = true
    var voices: Array = DisplayServer.tts_get_voices()
    var english: Array = []
    for v in voices:
        if str(v.get("language", "")).to_lower().begins_with("en"):
            english.append(v)
    var pool: Array = english if not english.is_empty() else voices
    for v in pool:
        var label: String = (str(v.get("name", "")) + " " + str(v.get("id", ""))).to_lower()
        if label.contains("female"):
            continue
        for h in MALE_HINTS:
            if label.contains(h):
                _voice_id = str(v.get("id", ""))
                return _voice_id
    if not pool.is_empty():
        _voice_id = str(pool[0].get("id", ""))
    if _voice_id == "":
        print("Bot voice: this device has no text-to-speech voices - speech bubbles only")
    return _voice_id

## Speak with a low "simple male" voice (a low pitch is applied on top of whatever voice exists).
func speak(text: String, pitch: float) -> void:
    var id: String = _pick_voice()
    if id == "":
        return
    DisplayServer.tts_speak(text, id, 85, pitch, 1.0, 0, true)

# ---- brains -------------------------------------------------------------------------------
func ask(bot, user_text: String) -> void:
    if api_key == "":
        bot.receive_reply(_fallback(bot, user_text), false)
        return
    var http := HTTPRequest.new()
    http.timeout = 20.0
    add_child(http)
    var msgs: Array = bot.history.duplicate()
    msgs.append({"role": "user", "content": user_text})
    var body := {"model": MODEL, "max_tokens": 120, "system": bot.persona, "messages": msgs}
    var headers := PackedStringArray([
        "content-type: application/json",
        "x-api-key: " + api_key,
        "anthropic-version: 2023-06-01"])
    http.request_completed.connect(_on_done.bind(http, bot, user_text))
    var err: int = http.request(ENDPOINT, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
    if err != OK:
        http.queue_free()
        bot.receive_reply(_fallback(bot, user_text), false)

func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray,
        http: HTTPRequest, bot, user_text: String) -> void:
    http.queue_free()
    if not is_instance_valid(bot):
        return
    var text := ""
    if result == HTTPRequest.RESULT_SUCCESS and code == 200:
        var data = JSON.parse_string(body.get_string_from_utf8())
        if data is Dictionary and data.has("content") and data["content"] is Array \
                and not data["content"].is_empty():
            text = str(data["content"][0].get("text", "")).strip_edges()
    if text == "":
        push_warning("Bot AI request failed: result=%d code=%d %s"
            % [result, code, body.get_string_from_utf8().left(200)])
        bot.receive_reply(_fallback(bot, user_text), false)
    else:
        bot.receive_reply(text, true, user_text)

func _fallback(bot, user_text: String) -> String:
    var t: String = user_text.to_lower()
    var pick: Array
    if t.contains("joke"):
        pick = ["Why did the monkey cross the beach? To get to the other tide!",
            "What do monkeys drink? Ape-ple juice!",
            "I'd tell you a banana joke, but it might peel off."]
    elif t.contains("name"):
        pick = ["I'm %s! Nice to meet you." % bot.bot_name,
            "Name's %s. Best monkey on the beach." % bot.bot_name]
    elif t.contains("follow"):
        pick = ["Lead the way, I'm right behind you!", "Ooh ooh, following you!"]
    elif t.contains("bye"):
        pick = ["Later, monke!", "See you around the beach!"]
    else:
        pick = ["Pretty good! This beach is awesome.", "Just swinging around. You?",
            "Ooh ooh, nice day for it!", "Want to go for a swim?"]
    return pick[randi() % pick.size()]
