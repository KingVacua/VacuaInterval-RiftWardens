extends "res://server/world_base.gd"

func _receive_checked(name: String, message: Dictionary) -> Dictionary:
	rules.now_time = clock_now()
	_touch_lock(name)
	var answer := rules.handle(
		name,
		String(message.get("action", "")),
		message.get("payload", {}),
		int(message.get("seq", 0))
	)
	var trade_log := String(answer.get("trade_log", ""))
	if not trade_log.is_empty():
		_note_event(trade_log)
	elif String(answer.get("view", {}).get("trade_line", "")) == WorldTrade.COMPLETE_LINE:
		_note_event("trade completed")
	var ignored := String(answer.get("ignored", ""))
	if not ignored.is_empty() and ignored != "repeat" and ignored != "stale":
		_note_event("line refused")
	var deliver: Variant = answer.get("deliver", {})
	if typeof(deliver) == TYPE_DICTIONARY and not (deliver as Dictionary).is_empty():
		var sent: Array = []
		for target: Variant in deliver:
			var who := String(target)
			if rules.players.has(who):
				_send_to(who, _view_with(who, deliver[target]))
				sent.append(who)
		if bool(answer.get("changed", false)):
			_broadcast_except(sent)
		_flush_trade_pending()
		return answer
	if bool(answer.get("changed", false)):
		_broadcast()
	else:
		var out: Dictionary = answer.get("view", {})
		var refused := String(answer.get("ignored", ""))
		if not refused.is_empty() and not out.is_empty():
			out = out.duplicate()
			out["refused"] = refused
		_send_to(name, out)
	_flush_trade_pending()
	return answer


# gdlint: disable=max-returns
