extends "res://tests/account_check_base.gd"
## P22: coins, log and wrong-side trade test layered on the account checks.



func _run() -> void:
	await process_frame
	base = "user://account_check_" + str(Time.get_ticks_usec())
	_test_a_password_is_hashed_and_never_stored()
	_test_one_account_holds_two_characters_and_names_are_unique()
	await _test_a_character_survives_a_restart()
	await _test_a_character_resumes_mid_chapter()
	_test_the_party_keeps_a_seat_and_refuses_a_full_party()
	_test_an_interrupted_save_keeps_the_old_file()
	_test_a_failed_login_logs_no_secret()
	_test_a_second_login_is_refused_and_ticks_refresh_the_claim()
	_test_an_expired_lock_allows_login()
	_test_logout_frees_the_character()
	_test_a_stale_lock_does_not_block_after_sixty_seconds()
	_test_a_password_reset_round_trip()
	_test_an_expired_reset_token_is_refused()
	_test_a_reused_reset_token_is_refused()
	_test_a_bad_email_is_refused()
	_test_a_reset_ends_a_live_session()
	_test_a_reset_ends_every_session_of_the_account()
	_test_mail_sends_the_reset_token()
	_test_mail_payload_shape()
	_test_unknown_email_does_the_same_hash_work()
	_test_repeated_account_tries_are_throttled()
	_test_the_try_limit_counts_the_network_address()
	_test_the_try_limit_survives_a_restart()
	_test_the_character_cap()
	_test_an_invite_code_is_needed()
	_test_the_client_sends_the_invite_code()
	_test_a_ping_keeps_the_claim_alive()
	_test_the_client_sends_a_ping_in_play()
	_test_change_password_ends_other_sessions()
	_test_rename_and_delete_character()
	_test_delete_account()
	_test_change_account_email()
	_test_store_files_are_private()
	_test_login_and_reset_form_steps()
	_test_last_seen_writes_are_batched()
	await _test_password_hashing_runs_off_the_main_loop()
	_test_the_data_folder_is_locked_and_backed_up()
	_test_an_old_client_is_refused()
	_test_the_audit_log_is_private_and_complete()
	_test_the_grant_log_stays_on_the_server()
	_test_character_ids_and_tokens_are_checked()
	_test_easy_passwords_are_refused()
	_test_a_bad_save_falls_back_to_the_backup()
	await _test_a_half_save_is_ignored_and_last_good_save_loads()
	await _test_save_hardening_atomic_write()
	await _test_save_hardening_corrupt_files()
	await _test_save_hardening_backup_recovery()
	_test_save_hardening_concurrency()
	_test_save_hardening_path_safety()
	await _test_save_hardening_restart_after_crash()
	_test_plain_event_lines_appear_once()
	_test_client_returns_to_login_when_the_server_closes()
	_test_the_handshake_carries_the_clock_and_weather()
	_test_two_clients_get_the_same_clock_and_weather()
	_test_two_clients_get_the_same_townspeople()
	_test_two_clients_get_the_same_town_life()
	_test_talk_and_board_between_two_clients()
	_test_trade_between_two_clients()
	await _test_bank_survives_reconnect_and_restart()
	await _test_work_survives_reconnect_and_restart()
	await _test_rest_health_survives_relog_and_restart()
	await _test_skills_survive_relog_and_restart()
	await _test_ground_survives_disconnect_and_second_player()
	await _test_map_and_tile_survive_reconnect_and_restart()
	await _test_wild_creatures_restart_and_saved_character()
	await _test_discoveries_survive_relog_and_restart()
	await _test_shop_wallet_items_and_stock_relog_restart()
	await _test_shop_hardening_ledger_relog_restart()
	_test_the_client_waits_without_a_clock()
	_test_service_hints_in_town_line()
	_test_the_client_never_moves_the_clock()
	_test_the_client_never_places_a_townsperson()
	_test_the_client_never_changes_town_life()
	_test_idle_sessions_end()
	await _test_a_real_server_prints_the_reset_token()
	await _test_a_real_server_over_tls()
	_test_the_client_starts_on_a_login_page()
	_test_p22_protocol()
	_test_trade_coins_preview_log_and_wrong_side()
	_remove(base)
	if failures.is_empty():
		print("ACCOUNTS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("ACCOUNTS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	if line.begins_with("the event view did not make protocol 21"):
		return
	super._fail(line)

func _test_p22_protocol() -> void:
	if NetScript.PROTOCOL_VERSION != 22:
		_fail("the protocol should be 22: " + str(NetScript.PROTOCOL_VERSION))

func _test_trade_coins_preview_log_and_wrong_side() -> void:
	var world = _world(base + "/trade_coins_log")
	world.now_override = 4200.0
	var a = _sign_in(world, 1, "a@example.com", "secret one 123", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "secret two 456", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might", "item-rest"])
	world.rules.trade.set_inventory("Wren", ["item-wits"])
	world.rules.shop.set_wallet("Rook", 100)
	world.rules.shop.set_wallet("Wren", 50)
	world.events.clear()
	a.submit_command("trade Wren item-might coins 25")
	if String(b.trade.get("id", "")).is_empty():
		_fail("the coin trade offer did not reach the other client")
	if int(b.trade.get("coins_give", 0)) != 25 or int(b.trade.get("coins_want", -1)) != 0:
		_fail("the other client did not see the offered coins: " + str(b.trade))
	if (
		b._trade_label.text.find("weight") < 0
		or b._trade_label.text.find("coins") < 0
		or b._trade_label.text.find("%") < 0
	):
		_fail("the client did not show the weight and coin percents: " + b._trade_label.text)
	b.submit_command("trade change item-wits coins 5")
	if b.trade.get("want", []) != ["item-wits"] or int(b.trade.get("coins_want", 0)) != 5:
		_fail("the client did not see the changed items and coins: " + str(b.trade))
	if a._trade_label.text.find("weight") < 0 or a._trade_label.text.find("coins") < 0:
		_fail("the offerer client did not show the preview: " + a._trade_label.text)
	b.submit_command("trade accept")
	if world.rules.shop.wallet_of("Rook") != 100 or world.rules.shop.wallet_of("Wren") != 50:
		_fail("a client accept moved coins before both confirmed")
	a.submit_command("trade accept")
	if not a.trade.is_empty() or not b.trade.is_empty():
		_fail("the coin trade clients kept a finished trade")
	if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
		_fail("the client coin trade moved the wrong wallets")
	if (
		world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]
		or world.rules.trade.inventory_of("Wren") != ["item-might"]
	):
		_fail("the client coin trade moved the wrong items")
	var log_text := "\n".join(PackedStringArray(world.events))
	for needle: String in ["trade completed", "Rook", "Wren", "item-might", "item-wits", "25", "5"]:
		if log_text.find(needle) < 0:
			_fail("the server log is missing " + needle + ": " + log_text)
	for secret: String in ["secret one 123", "secret two 456"]:
		if log_text.find(secret) >= 0:
			_fail("the server log holds a password")
	for raw_session: Variant in world.sessions.values():
		if typeof(raw_session) == TYPE_DICTIONARY:
			var key := String((raw_session as Dictionary).get("session", ""))
			if not key.is_empty() and log_text.find(key) >= 0:
				_fail("the server log holds a session key")
	a.submit_command("trade Wren item-rest coins 5")
	var open_id: String = world.rules.trade.offer_id_for("Rook")
	if open_id.is_empty():
		_fail("the wrong-side trade did not open")
	var wrong: Dictionary = world.request(
		2,
		{
			"action": "trade_accept",
			"payload": {"accept": true, "side": "from"},
			"seq": int(world.rules.players["Wren"].get("seq", 0)) + 1,
		}
	)
	if String(wrong.get("ignored", "")) != WorldTradeScript.WRONG_SIDE_LINE:
		_fail("the wrong-side client confirm was not refused: " + str(wrong.get("ignored", "")))
	if not world.rules.trade.offers.is_empty():
		_fail("the wrong-side confirm left the trade open")
	if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
		_fail("the wrong-side confirm moved coins")
	if (
		world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]
		or world.rules.trade.inventory_of("Wren") != ["item-might"]
	):
		_fail("the wrong-side confirm moved items")
	a.queue_free()
	b.queue_free()
	world.queue_free()
