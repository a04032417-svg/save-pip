class_name SketchHeroes
extends RefCounted
## SS-F8a (owner #12): each adventurer has one small passive, applied by the host (bots too), shown on
## the hero buttons and in How to play. Order follows SketchSettings.HEROES / the avatar's visual slot.

const KNIGHT := 0
const MAGE := 1
const ROGUE := 2
const BARBARIAN := 3
const PASSIVES := [
	["Steady", "The first monster catch each raid is shrugged off."],
	["Quick chalk", "Chalk recharges 25% faster."],
	["Light feet", "12% faster when not carrying."],
	["Strong back", "Carrying treasure does not slow you."],
]
const CHALK_RECHARGE := 0.75 # Mage: cooldowns × 0.75
const LIGHT_FEET := 1.12 # Rogue: speed when empty-handed

static func passive_name(hero: int) -> String:
	return TranslationServer.translate(PASSIVES[clampi(hero, 0, 3)][0])

static func passive_text(hero: int) -> String:
	return TranslationServer.translate(PASSIVES[clampi(hero, 0, 3)][1])

## "Knight — Steady: The first monster catch …" for buttons and help.
static func describe(hero: int) -> String:
	return "%s — %s: %s" % [TranslationServer.translate(SketchSettings.HEROES[clampi(hero, 0, 3)]), passive_name(hero), passive_text(hero)]

## The hero of the character a peer (or bot) controls, -1 when there is none.
static func of_peer(players_root: Node, peer_id: int) -> int:
	if players_root == null:
		return -1
	var who := players_root.get_node_or_null("Player_%d" % peer_id)
	if who == null:
		who = players_root.get_node_or_null("Bot_%d" % peer_id)
	var slot: Variant = who.get("visual_slot") if who != null else null
	return int(slot) if slot != null else -1

## A chalk cooldown for this peer: the Mage's recharges faster.
static func cooldown(players_root: Node, peer_id: int, seconds: float) -> float:
	return seconds * (CHALK_RECHARGE if of_peer(players_root, peer_id) == MAGE else 1.0)
