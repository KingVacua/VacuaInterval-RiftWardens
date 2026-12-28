extends RefCounted
## The player manual in plain words. The manual panel and docs/manual.md use
## these lines, and the headless manual check proves every input action appears
## here and every action named in the manual exists in the input map.

const TITLE := "Player manual"

const SECTIONS := [
	{
		"heading": "Getting around",
		"lines": [
			"Move with W, A, S and D on the keyboard, or with the left stick on a gamepad.",
			"You can also tap the arrow keys or the D-pad to move in menus.",
			"Look around the town by moving: the camera follows behind you. Use the mouse wheel or ] and [ to move the camera closer or farther.",
			"On a gamepad, move the right stick left and right to change the camera distance.",
			"The camera starts behind your character. If you cannot see a doorway, walk a step and the camera follows.",
		],
	},
	{
		"heading": "Picking things and using them",
		"lines": [
			"Pick / click (Space or left click, or Y on a gamepad) picks the tile or card you point at. Near a training target it makes a sweep.",
			"Walk close to a person, sign, door or the well and a prompt at the bottom of the screen names the action and the key. Press Use / interact (E or the middle mouse button, or A on a gamepad) to do it.",
			"Pick up items that lie on the ground with Pick / click. The server checks the pile and your bag.",
			"Open your bag with Inventory / bag (I, or LB on a gamepad). Your bag shows what you carry, and the drop command drops one item you name.",
			"Talk and chat with other players in the chat line. Press Chat (Enter, or R3 on a gamepad) to put the cursor in the line, type your words and press Enter to send.",
			"Open the chat line with Talk (T, or L3 on a gamepad) to start a message to nearby players.",
		],
	},
	{
		"heading": "Fighting in the training yard",
		"lines": [
			"The training yard sits beside the town square. It has a straw dummy and a sparring post. Neither one can hurt you.",
			"Walk within two tiles of a target. A prompt shows the attack key and the target's health.",
			"Light strike: press Attack quickly (F, or X on a gamepad). It is fast and safe. You can act again almost at once.",
			"Heavy strike: hold Attack down for about a third of a second, then let go. It does more harm, but you stay open longer before you can act again. Hold it when the target is not about to swing back.",
			"Sweep: press Pick aimed at the ground near the targets (Space or left click, or Y on a gamepad). It hits every target in reach for less harm each, and you stay open a little longer than after a light strike.",
			"Reach is how close you must stand. If a target is out of reach, step closer until the prompt appears again.",
			"Open windows are the short moments after your strike when you cannot act. Light has the shortest open window, sweep is longer, and heavy is the longest. Plan your next press after you can act again.",
			"Every hit, miss and point of harm comes from the server. A miss reads as a plain line such as \"You miss the straw dummy\".",
		],
	},
	{
		"heading": "Growing stronger",
		"lines": [
			"Melee rises each time you land a hit on a training target. A higher Melee level makes your strikes more likely to land.",
			"Toughness rises when the sparring post swings back at you in a spar. A higher Toughness level raises your full health. The post never lowers your health.",
			"Both skills start at level one, rise by use with no classes, and save with your character.",
			"Beating a target gives training experience. When enough builds up, a plain line says your training level rose.",
			"Once a day for each target, the first landed hit finds a small item: a straw wisp from the dummy or a splinter from the post. It goes into your bag. Use drop to let it go.",
		],
	},
	{
		"heading": "Skill tiers and proof",
		"lines": [
			"Every skill has five tiers: Basic Usage, Intermediate, Adept, Expert and Mastery. All tier names, lines and numbers are placeholder data for the designer to tune in game/rpg/skill_tiers.json.",
			"The gaps between tiers are large. Every small practice adds a small percentage toward the next tier, and repeated use inside one tier slowly raises fluidity, speed, accuracy, difficulty and uniqueness.",
			"Practice falls off when the action is easy for you. Stretching the skill moves the bar faster.",
			"A tier changes what you can do: new moves, better reads, new recipes and new spells. A tier rises only when the progress gap is full and the server has recorded proof in play.",
			"The Skills panel shows every skill with its tier by name and the percent toward the next tier. A full bar that still needs proof says proof needed.",
			"Low attacks start barely effective and become devastating even to a strong enemy at Mastery. Reads still matter: a wrong read costs, and Mastery narrows the margin of error but never removes it. A basic user can lose to a strong enemy, a Mastery user can win with good reads, and a careless Mastery user can still lose.",
			"Magic stays the hardest knowledge, with the longest gaps and the most proof.",
		],
	},
	{
		"heading": "Awareness, evade and block",
		"lines": [
			"The player never presses Block or Evade. There is no Block or Evade button, command, menu line or key binding.",
			"Your character reads each incoming blow from awareness: surroundings, cover, walls and open ground; weather, rain, wind and dark; footing; balance at that moment; distance; timing inside the exchange; chance; combat knowledge; the defending skill that fits the attack; and the attacker's skill in the attack.",
			"The server decides whether the character slips the blow, catches it, half-catches it or takes it. A high-awareness fighter in good footing and clear weather reads a weak attacker cleanly. A low-awareness fighter on mud in the dark misses the read and takes the hit.",
			"Awareness stacks with the hidden-intent fight rules: press beats hold, hold beats ground, ground beats press. Intent is still your read. The body's answer is awareness.",
			"The fight log tells you in plain words why the read went your way or did not, such as \"you step aside\" or \"you take it on the arm\", so you learn what raised or lowered it.",
			"Skills that shape awareness rise by use like every other skill, with the same five tiers and proof in play.",
			"All awareness numbers, words and lines are placeholder data for the designer to tune in game/fight/awareness.json.",
		],
	},
	{
		"heading": "Health, the well and the waterskin",
		"lines": [
			"Your health drops in real fights and comes back when you rest at the rest spot or drink at the well on the square.",
			"Drink at the well with Use / interact when the prompt appears. It restores a little health and fills your waterskin by one charge, up to three charges. The well needs a short moment before it can be used again.",
			"Use your waterskin with the chat command use waterskin, or the use waterskin action. It restores the same small amount of health as the well and uses one charge.",
			"A full health bar or an empty waterskin refuses the use with a plain line. Fill the waterskin again at the well.",
		],
	},
	{
		"heading": "Pets outside town",
		"lines": [
			"Pets live in a pet house outside town on the wild map. The house has a pen and a door. Walk to it and press Use / interact to open the pet panel.",
			"Time spent with a pet raises its loyalty and bond to its owner. The pet panel shows both in plain words, such as wary or loyal and distant or close.",
			"A pet that strays too far from home can be caught and captured by another player. Its stray timer grows while its owner is away, and it first wanders near the house and then strays far.",
			"Tame, capture and catch are separate actions, not one button. Tame a creature with the right approach for that creature. Capturing a wild creature needs it worn down or calm. Catching a stray needs you to be close and quiet, its owner away, and the pet strayed.",
			"Taming has four approaches: Slow approach, Bait and wait, Track and follow, and Lure with a familiar creature or food. Each one has its own difficulty and its own risk.",
			"Normal creatures tame with Slow approach. Monsters need Bait and wait or Slow approach. Cryptids and Fabled creatures need Track and follow or Lure with a familiar creature or food, and refuse the wrong approach in plain words and say why. Ancient beasts and Created hybrids need Lure with a familiar creature or food, and also need high awareness or high taming skill.",
			"A failed taming step lowers the creature's trust and makes it wait before you can try again. A wrong approach refuses and changes nothing. A bonded familiar pet kept at home adds a bond chance bonus to the roll. Higher bond and higher taming skill raise your chance. Time spent together still raises loyalty and bond as before.",
			"Creatures split by intelligence: normal creatures, monsters, cryptids, fabled creatures, ancient beasts and created hybrid animals. Higher intelligence means harder taming, longer loyalty to build and richer behaviour.",
			"Every pet roll, timer and record comes from the server. A capture that cannot work answers with a plain refusal line in the panel, such as too far from the stray.",
			"Call a strayed pet back from the pet panel to bring it home. Catching another player's stray changes its owner and tells the old owner in the journal.",
			"Time with your pet raises its loyalty and bond slowly. This works while you and the pet are on the same map and near each other, and while the pet is home or wandering. A pet that strays or is captured gains nothing. The server keeps an hourly cap for each pet, so sitting still cannot max it out.",
			"At the pet house, the pet panel shows the pet name, trust, loyalty and bond with clear labels. Press Feed this pet to call the server feed action. The panel shows the server line and the trust, loyalty and bond change, and the feed button stays disabled while the call runs.",
			"The Trust loss (discipline) button lowers a pet's loyalty and bond. The panel asks you to confirm first, so one stray tap cannot punish a pet. Press Cancel to stop without a server call.",
			"If the pet is not home, out wandering, captured by another player, or the server does not answer, the panel shows a short message and keeps the old values. The pet action numbers stay placeholder data in game/world/pets.json.",
		],
	},
	{
		"heading": "Pairing pets and hybrids",
		"lines": [
			"At the pet house, open the Pair Pets tab in the pet panel. Pick two pets you own and keep at home, then press Pair these pets. A created hybrid can be picked too, with a base pet or another created hybrid. The server decides whether the pair is allowed and what the hybrid is. The client only asks and shows the answer.",
			"The server refuses with a plain reason in each case: a pet is not yours, a pet is not kept at the pet house, a parent and its own child are too closely related, the same pet is named twice, a pet is already in another pairing, a pet is a captive or strayed pet, a parent's owner is not the requester, the pairing would pass the bloodline depth limit, a parent is missing or unknown, a pet was paired inside the pairing cooldown, a hybrid was already made from this pair inside the pair cooldown, or the pairing cost is not met.",
			"A base pet has bloodline depth 0. A child is one deeper than its deepest parent. A pairing that would pass bloodline_limit is refused with a plain line that names the limit and the depth. Hybrids are made by craft from two other pets, never bought.",
			"Every created hybrid is server-owned: the server decides the child, its traits, the rolled new trait and its depth. Client supplied traits or depth are ignored.",
			"The pet panel has one lineage row for a created hybrid: its depth, its two parent names and the bloodline limit. There is no new tab.",
			"The pairing cost comes from your wallet and is paid only when a hybrid is made. If the cost is not met, nothing changes.",
			"The hybrid name is built from its two parent species names. Every line of the hybrid data lists its parent, or names the new trait as coming from neither parent.",
			"Inherited traits follow a stated rule: the higher parent value is taken where a higher value helps, such as speed and strength, and the lower parent value is taken where a lower value helps, such as upkeep and appetite. One new trait that neither parent has is added.",
			"Each inherited trait changes real play on the server. Speed: time together counts a step in fewer seconds. Strength: another player's chance to catch the stray hybrid is lower. Upkeep: calling it back costs less loyalty. Appetite: a smaller appetite gives more loyalty and bond from each feed. Hardiness: a blow costs less loyalty and bond. Focus: the hybrid reads a threat with the same awareness rule as fights. A high focus notices a threat sooner and fights, a middle focus flees early, and a low focus ignores it while its owner is away.",
			"A new trait adds one small effect of its own. Maker's ear makes calling the hybrid back free for its maker. Stitched coat gives one extra bond each feed. Night eyes raises its focus for threats in dusk or dark.",
			"The pet panel shows the parent lines, each trait with its effect in plain words and the exact server numbers, and the new trait's effect. There is no hidden math.",
			"With the current placeholder trait count of 4, a hybrid inherits speed, strength, upkeep and appetite. Hardiness and focus are also wired into play and join the inherited list when the trait count is raised in game/world/hybrids.json. All trait effects and numbers in the play block are untuned placeholder data for Jermont to tune in game/world/hybrids.json.",
			"A created hybrid is in the created hybrid animal intelligence rank. It trusts its maker first: taming it uses the maker's method, and it is easier for the maker with a higher chance and fewer steps. Anyone else tames it by the normal created hybrid path.",
			"Every pairing number, cooldown, cost, trait weight, trait count, bloodline limit and hybrid trait is placeholder data for Jermont to tune in game/world/hybrids.json.",
		],
	},
	{
		"heading": "Creatures and their intelligence",
		"lines": [
			"Every wild creature belongs to one of six intelligence tiers, in this order: normal creatures, monsters, cryptids, fabled creatures, ancient beasts and created hybrid animals. The same six ranks drive pet taming.",
			"Creatures live on the existing wild, wood, shore and town edge habitats. Some can be seen in daylight, and some only come out at dusk or in the dark.",
			"The server decides what you notice and what a creature does, using the same awareness rule as fights in game/fight/awareness.json. You never pick a reaction from a menu. At low awareness a creature ignores, hides from or tests you. At middle awareness it watches and answers your approach. At high awareness it reads your stance and leaves a clearer sign, mark or warning.",
			"Higher tiers are harder to notice, harder to fight and worth far more progress. Each creature also knows something it can teach only at high skill. Some creatures can be fought, some can be caught as a pet, and some cannot be caught at all.",
			"Which creature appears is a server chance roll, not a choice. Rare tiers stay rare. An ancient beast is met at most once per character and cannot be farmed. A meeting is written to your saved record and survives relog and a server restart.",
			"Each tier has its own awareness range, choice to flee or fight, group behaviour and taming difficulty. A normal animal grazes and bolts when it sees you. A monster hunts you on sight. A cryptid watches from cover, circles you and tests you. A fabled creature thinks ahead, uses the ground and waits for your mistake. An ancient beast is slow and huge and does not care until you hit it. A created hybrid copies one habit of another creature and does something that reads wrong.",
			"Taming needs the approach for that tier. Normal creatures tame with patience alone, monsters need bait and a steady approach, cryptids and fabled creatures need tracking or the right lure, and ancient beasts and created hybrids need the strongest approach plus high awareness or taming skill. Wrong approaches refuse in plain words and say why. See docs/TAMING.md and the taming_approaches block in game/world/pets.json.",
			"Pets live outside town at the pet house. Feed a pet at the pet house or spend time with it to raise its loyalty and bond. Loyalty and bond drop if the pet is left alone or hit. A pet that strays can be caught again by you or by another player, and it keeps its name.",
			"Every creature name, field, reaction, teaching line and number is placeholder data for Jermont to tune in game/world/creatures.json. Pet feeding, loyalty loss and taming numbers are placeholders in game/world/pets.json.",
		],
	},
	{
		"heading": "Making, enhancing and hardening weapons",
		"lines": [
			"Weapons are made from seven parts: head, shaft or haft, guard, grip, pommel or counterweight, binding, and treatment. Every part carries a material, a mass, a hardness, a flexibility, a length, a balance point and a finish.",
			"The same parts always make the same weapon with the same stable id and the same stats. Swap any one part and you get a different weapon. Every weapon step works without magic, and guns are not made or improved here.",
			"Here is what each stat means. Reach is how far the weapon strikes. Weight is how heavy it is. Balance is where the weight sits: a positive number is head-heavy and a negative number is pommel-heavy. Damage by type shows cutting, bashing and piercing damage. Armour piercing is how well it gets through armour. Durability is how much hard use it takes. Swing speed is how fast it swings. Recovery is how fast it is ready again. Control difficulty is how hard it is to control: a higher number is harder.",
			"Hardness is how stiff the blade is and flexibility is how much it can give. Chip risk and bend risk show the danger from being too hard or too soft. A too-hard blade can chip and a too-soft blade can bend. Both still stay usable, and the result line tells you when it happens.",
			"Enhancing is a second step that adds one trait to an existing weapon: sharper edge, heavier head, longer reach, better grip or hardened spine. Each attempt can fail and can cost some part quality, so a weapon keeps a history of its tries and results. A failed try never removes the base weapon; it stays usable.",
			"Hardening is a heat and quench step. You pick a heat and a quench, and the pair raises hardness while lowering flexibility, or lowers hardness while raising flexibility. That is a real trade-off. A weapon can take up to four hardening steps. Each step costs one point of head quality, and after four steps the weapon cannot be hardened again. At 78 hardness the blade chips, and at 78 flexibility it bends; below 78 it holds its shape. The weapon stats show the hardness, flexibility, chip risk and bend risk, and the result line tells you the outcome.",
			"The numbers in this system are placeholder values and will be tuned. All weapon part names, materials, finishes, messages and balance numbers are PLACEHOLDER: data in game/world/weapon_parts.json.",
		],
	},
	{
		"heading": "Magic",
		"lines": [
			"Magic is the hardest knowledge in the game. No starting character knows any magic, there is no trainer in town and no magic menu.",
			"Ways in are few and hidden: a discovery in a hard-to-reach place, a teacher who agrees to take a student, or an old text. Walk near one and a prompt names it. Press Use / interact to open the magic panel.",
			"A way in needs a fitting hour and sometimes a price such as a favour or an item. Each opened way is a place of learning.",
			"Every spell is learned in four parts. The four parts are theory, form, word and feel. Form is the gesture and stance. Feel is what the spell should do to the air and to the caster's own body. Each spell sets its own knowledge value for each part.",
			"Learning needs all four parts at their own level before the spell can be cast. With three parts you cast nothing. The server refuses in plain words, names the missing part and says where to practice or earn it.",
			"Magic knowledge is slow to gain. Study at an open way, a teacher, a book at an old text, and practice of a part without casting each give only a small gain. Seeing the spell cast correctly by someone nearby also gives a small gain, and that is one way to earn feel.",
			"The feel part is rare. It comes only from a teacher or from a real cast of the spell. Study, a book and practice alone never give feel, so it cannot be ground alone.",
			"A failed cast gives a little knowledge of a part, but it costs health, the spell price and a wait. There is also a daily limit on failed casts. That keeps failing on purpose from being a fast path to knowledge.",
			"Learning costs time, study and a price. Each old lesson makes a server roll: success raises progress, and a failed lesson burns effort, costs health and can take the price.",
			"Every small practice raises progress by a small percentage, like a skill piece. The Study tab shows progress, the proof gate, study time, the learning price and the limit.",
			"Each rank gate needs proof you understand, shown in play. The first spell is rare, the second comes much later, and an earlier spell used in play can be needed for the next proof.",
			"A spell bends a world rule for a moment: a lock opens and closes again, a light glows and fades, a wound closes once a day, a sound rings and fades. Every spell has a real price, a cooldown and a limit.",
			"The server owns every way, part value, gain, gate, roll, cooldown, cost, limit and effect. The Study tab shows the four parts, the missing part and its way to earn it. The magic panel and the magic view show only what the server says. See docs/MAGIC.md and the part_knowledge block in game/world/magic.json.",
			"Use the mouse wheel or ] and [ to change the third-person camera distance in 3D, the same as in the rest of the world.",
			"All magic names, lines, costs, hours and numbers are PLACEHOLDER: data for the designer to rename and tune in game/world/magic.json.",
		],
	},
	{
		"heading": "Settings and this manual",
		"lines": [
			"Open Settings (O, or the Start button on a gamepad) from the title screen or while you play.",
			"The Settings screen has four tabs: Controls, Display, Quality and Server. It also has a button to open this manual.",
			"Controls lists every action with its key and gamepad button. Press a row, then press the new key or gamepad button. If another action already uses it, the line names that action and refuses the change. Reset to defaults restores every shipped default.",
			"Display sets the UI scale from 75 to 150 percent, windowed or fullscreen, vertical sync, and render distance near, normal or far.",
			"Quality has three presets, Low, Normal and High. Each one sets shadows, anti-aliasing and render distance together. Turn shadows off alone with the advanced toggle.",
			"The Server tab is read only. It shows the server name and the protocol number, which the server owns.",
			"Open this manual with Open manual (F1, or the Share button on a gamepad), or from the Settings screen. Scroll with the mouse wheel, the arrow keys, Page Up and Page Down, or the D-pad and left stick on a gamepad.",
			"Close the manual with Escape, B on a gamepad, or the Close button.",
		],
	},
]


static func plain_text(controls = null) -> String:
	var lines := PackedStringArray([TITLE])
	for section: Dictionary in SECTIONS:
		lines.append("")
		lines.append(String(section.get("heading", "")))
		for line: Variant in section.get("lines", []):
			lines.append("- " + String(line))
	lines.append("")
	lines.append("All controls")
	for raw: Variant in action_lines(controls):
		var entry: Dictionary = raw
		lines.append(
			String(entry.get("name", ""))
			+ " - Key: "
			+ String(entry.get("key", ""))
			+ " | Gamepad: "
			+ String(entry.get("pad", ""))
		)
	return "\n".join(lines)


## One line per action with the current key and gamepad button. The manual
## panel and the manual check use this list so every input action shows up.
static func action_lines(controls = null) -> Array:
	var Controls := preload("res://controls/controls.gd")
	var out: Array = []
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		var name := String(action.get("name", action_id))
		var key := ""
		var pad := ""
		if controls != null:
			key = controls.binding_text(action_id, Controls.DEVICE_KEYBOARD)
			pad = controls.binding_text(action_id, Controls.DEVICE_CONTROLLER)
		else:
			for raw: Variant in action.get("keyboard", []):
				if not key.is_empty():
					key += " / "
				key += Controls.binding_label(raw)
			for raw: Variant in action.get("controller", []):
				if not pad.is_empty():
					pad += " / "
				pad += Controls.binding_label(raw)
		out.append({"id": action_id, "name": name, "key": key, "pad": pad})
	return out
