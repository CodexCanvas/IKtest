extends DebugPage
## One line per ability, built from what each ability reports about itself.


func build_rows(player: Player) -> Array:
	if not is_instance_valid(player):
		return [[DebugText.item("Player", "not found")]]

	var rows: Array = []
	for ability in player.get_abilities():
		var info := ability.debug_info()
		if info.is_empty():
			continue
		var hints := ability.debug_hints()
		var row: Array = []
		for label: String in info:
			# The first item of a row also carries the ability's name.
			var shown := "%s  -  %s" % [ability.name, label] if row.is_empty() else label
			var value: Variant = info[label]
			if value is bool:
				value = "T" if value else "F"   # short, to save room
			row.append(DebugText.item(shown, value, hints.get(label, "")))
		rows.append(row)
	return rows
