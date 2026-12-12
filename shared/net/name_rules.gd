class_name NameRules
extends RefCounted
## Character name rules (owner decision 2026-12-12). The database trigger
## private.characters_before_insert is the authority; this copy only gives the
## player instant feedback. 3–16 characters, Thai / English letters and digits,
## unique ignoring case (checked by the database), banned words (database list).

const MIN_LEN := 3
const MAX_LEN := 16
const SLOTS := 3

static var _re: RegEx


## "" when the name is acceptable locally, else an error code (same codes as the database).
static func check(name_: String) -> String:
	var n := name_.strip_edges()
	if n.length() < MIN_LEN or n.length() > MAX_LEN:
		return "name_length"
	if _re == null:
		_re = RegEx.create_from_string("^[A-Za-z0-9\\x{0E01}-\\x{0E59}]+$")
	if _re.search(n) == null:
		return "name_characters"
	return ""
