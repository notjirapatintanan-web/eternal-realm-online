extends TestCase
## Phase 03 account / character rules on the client side (the database is the
## authority; these give instant feedback and readable errors).


func test_name_rules_match_the_database_trigger() -> void:
	eq(NameRules.check("Aria"), "", "plain English")
	eq(NameRules.check("สมชาย"), "", "Thai")
	eq(NameRules.check("Knight99"), "", "letters + digits")
	eq(NameRules.check("ab"), "name_length", "too short")
	eq(NameRules.check("a".repeat(17)), "name_length", "too long")
	eq(NameRules.check("a".repeat(16)), "", "16 is fine")
	eq(NameRules.check("Bad Name"), "name_characters", "space")
	eq(NameRules.check("x_y_z"), "name_characters", "underscore")
	eq(NameRules.check("名前です"), "name_characters", "other scripts")
	eq(NameRules.check("😀abc"), "name_characters", "emoji")
	eq(NameRules.SLOTS, 3, "3 characters per account (owner decision)")


func test_error_codes_from_supabase_are_mapped() -> void:
	eq(SupabaseClient._error_code(400, {"code": "P0001", "message": "name_not_allowed"}), "name_not_allowed", "trigger rule")
	eq(SupabaseClient._error_code(400, {"code": "P0001", "message": "slot_limit"}), "slot_limit", "slot limit")
	eq(SupabaseClient._error_code(409, {"code": "23505", "message": "duplicate key value violates unique constraint \"characters_name_key_key\""}), "name_taken", "duplicate name")
	eq(SupabaseClient._error_code(409, {"code": "23505", "message": "duplicate key value violates unique constraint \"characters_account_slot_key\""}), "slot_taken", "duplicate slot")
	eq(SupabaseClient._error_code(400, {"error_code": "invalid_credentials", "msg": "Invalid login credentials"}), "invalid_credentials", "auth error")
	eq(SupabaseClient._error_code(500, null), "http_500", "unknown")


func test_every_lobby_error_has_en_and_th_text() -> void:
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	var keys := {}
	f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 3 and not row[0].is_empty():
			keys[row[0]] = row
			check(not str(row[1]).is_empty() and not str(row[2]).is_empty(), "EN and TH text for " + row[0])
	for code in ["name_length", "name_characters", "name_not_allowed", "name_taken", "slot_limit", "slot_taken", "invalid_credentials",
			"bad_token", "not_owner", "already_online", "logged_in_elsewhere", "server_full", "connect_failed", "network", "rate_limited", "lease_lost"]:
		check(keys.has("ONL_ERR_" + code), "message for " + code)
