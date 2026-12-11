class_name SketchLang
extends RefCounted
## SS-F10b (owner #26): languages. English is the source text; every other language is a table
## (m5/lang_<code>.gd, STRINGS: English -> translation) registered with the TranslationServer.
## - Static UI text (labels, buttons, 3D labels) is translated by Godot itself (auto translate).
## - Text built at run time is translated where it is built: t("Stage %d · %s") % [...].
## - Text that travels over the network (loot lists, stroke notes) travels in English and is
##   translated where it is shown, so each player reads their own language.
## - Arabic: right-to-left layout and a Noto Sans Arabic fallback font (OFL) under the default font.

const LANGS := {"en": "English", "ar": "العربية"}
const TABLES := {"ar": "res://m5/lang_ar.gd"}
const ARABIC_FONT := "res://assets/fonts/NotoSansArabic-SemiBold.woff2"

static var _registered := false

## Registers the tables and the fallback font once, then switches to `code` ("" = the player's
## platform or system language, English when it is not one we have).
static func apply(code: String) -> void:
	if not _registered:
		_registered = true
		for lang: String in TABLES:
			var script := load(TABLES[lang]) as GDScript
			var table: Dictionary = script.get_script_constant_map().get("STRINGS", {})
			var translation := Translation.new()
			translation.locale = lang
			for key: String in table:
				translation.add_message(key, table[key])
			TranslationServer.add_translation(translation)
		var arabic := load(ARABIC_FONT) as Font
		var base := ThemeDB.fallback_font
		if arabic != null and base != null and not base.fallbacks.has(arabic):
			var fallbacks := base.fallbacks
			fallbacks.append(arabic)
			base.fallbacks = fallbacks
	TranslationServer.set_locale(resolve(code))

## The language that will be used for `code`: a supported one, never empty.
static func resolve(code: String) -> String:
	var wanted := code
	if wanted.is_empty():
		wanted = detect()
	wanted = wanted.substr(0, 2).to_lower()
	return wanted if LANGS.has(wanted) else "en"

## The portal's language on the web (Playgama tells the game), else the system's.
static func detect() -> String:
	var bridge: Node = Engine.get_main_loop().root.get_node_or_null("Bridge") if Engine.get_main_loop() is SceneTree else null
	if bridge != null and OS.has_feature("web"):
		var platform: Variant = bridge.get("platform")
		if platform != null:
			var language := str(platform.get("language"))
			if not language.is_empty() and language != "<null>":
				return language
	return OS.get_locale_language()

static func current() -> String:
	return TranslationServer.get_locale().substr(0, 2)

static func is_rtl() -> bool:
	return current() == "ar"

## Translate one English text (static helpers have no tr()).
static func t(text: String) -> String:
	return TranslationServer.translate(text)

## "Sun Coin, River Jade" (built on the host, in English) -> each name in this player's language.
static func list(names: String) -> String:
	if names.is_empty():
		return names
	var parts := []
	for name in names.split(", "):
		parts.append(t(name))
	return t(", ").join(parts) if is_rtl() else ", ".join(parts)
